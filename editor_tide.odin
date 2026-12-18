package main

ED_TIDE_CAP :: 8
ED_TIDE_LAYOUT_FIELDS :: 3*ED_TIDE_CAP
ED_TIDE_VALVE_FIELDS :: 2*ED_TIDE_CAP

// Slots are authored IDs, not a transient physics array index. Coordinates
// use cell+1 so an all-zero historical Room is still dry and hash-identical.
Editor_Tide_Box :: struct {first,last,tune:u8}
Editor_Tide_Valve :: struct {cell,depth:u8}
Editor_Tide_Depth :: enum u8 { Dry, Half, Full }
ED_TIDE_DEFAULT :: u8(0x25) // full, light, right

editor_tide_tune_valid :: proc(t:u8) -> bool {
	return t&0x80==0 && (t>>2)&3<=2 && (t>>4)&3<=2
}
editor_tide_present :: proc(r:^Editor_Room) -> bool { return r.tide!=([ED_TIDE_CAP]Editor_Tide_Box{}) || r.valves!=([ED_TIDE_CAP]Editor_Tide_Valve{}) }
editor_tide_paint :: proc(r:^Editor_Room,id,a,b:int,tune:u8) -> bool {
	if id<0 || id>=ED_TIDE_CAP || !editor_cell_valid(a) || !editor_cell_valid(b) || !editor_tide_tune_valid(tune) { return false }
	s:=editor_selection(a,b)
	r.tide[id]={u8(s.y*ED_COLS+s.x+1),u8((s.y+s.h-1)*ED_COLS+s.x+s.w),tune}
	return true
}
editor_tide_valve :: proc(r:^Editor_Room,id,cell:int,depth:u8) -> bool {
	if id<0 || id>=ED_TIDE_CAP || !editor_cell_valid(cell) || depth>2 { return false }
	r.valves[id]={u8(cell+1),depth}
	return true
}
editor_tide_box_valid :: proc(z:Editor_Tide_Box) -> bool {
	if z.first==0 || z.last==0 { return z==(Editor_Tide_Box{}) }
	a,b:=int(z.first)-1,int(z.last)-1
	return editor_cell_valid(a) && editor_cell_valid(b) && a/ED_COLS<=b/ED_COLS && a%ED_COLS<=b%ED_COLS && editor_tide_tune_valid(z.tune)
}
editor_tide_valve_valid :: proc(v:Editor_Tide_Valve) -> bool {
	if v.cell==0 { return v==(Editor_Tide_Valve{}) }
	return editor_cell_valid(int(v.cell)-1) && v.depth<=2
}
editor_tide_box :: proc(z:Editor_Tide_Box) -> Rect {
	a,b:=int(z.first)-1,int(z.last)-1
	return {f32((a%ED_COLS)*ED_WORLD_CELL),f32((a/ED_COLS)*ED_WORLD_CELL),
		f32((b%ED_COLS-a%ED_COLS+1)*ED_WORLD_CELL),f32((b/ED_COLS-a/ED_COLS+1)*ED_WORLD_CELL)}
}
editor_tide_contains :: proc(z:Editor_Tide_Box,cell:int) -> bool {
	if z.first==0 || !editor_cell_valid(cell) { return false }
	a,b:=int(z.first)-1,int(z.last)-1
	return a/ED_COLS<=cell/ED_COLS && cell/ED_COLS<=b/ED_COLS && a%ED_COLS<=cell%ED_COLS && cell%ED_COLS<=b%ED_COLS
}
editor_tide_flow :: proc(t:u8) -> Vec {
	strength:=(t>>2)&3
	x:=f32(0) if strength==0 else 70 if strength==1 else 145
	y:=f32(0) if strength==0 else 180 if strength==1 else 390
	switch t&3 {
	case 0: return {-x,0}
	case 1: return { x,0}
	case 2: return {0,-y}
	case: return {0,y}
	}
}
editor_tide_depth :: proc(preset:u8,b:Rect) -> f32 { return b.height*f32(preset)*0.5 }

editor_tide_check :: proc(r:^Editor_Room,report:^Editor_Check) -> bool {
	if !editor_tide_present(r) { return true }
	layout:=&report.water
	mapping:[ED_TIDE_CAP]int
	for z,i in r.tide {
		if !editor_tide_box_valid(z) {
			report.problem="Water zone is outside the grid or has an invalid setting."
			editor_mark(report,int(z.first)-1,int(z.last)-1)
			return false
		}
		if z.first==0 { mapping[i]=-1; continue }
		box:=editor_tide_box(z)
		for basin in layout.basins[:layout.basin_count] {
			if overlap(box,basin.box) {
				report.problem="Water basins cannot overlap. Give each basin its own rectangle."
				editor_mark_box(report,box)
				editor_mark_box(report,basin.box)
				return false
			}
		}
		mapping[i]=layout.basin_count
		layout.basins[layout.basin_count]={box,editor_tide_depth((z.tune>>4)&3,box),editor_tide_flow(z.tune),z.tune&64!=0}
		layout.basin_count+=1
	}
	for v,i in r.valves {
		cell:=int(v.cell)-1
		if !editor_tide_valve_valid(v) {
			report.problem="Valve location or target depth is invalid."
			editor_mark(report,cell)
			return false
		}
		if v.cell==0 { continue }
		target:=mapping[i]
		if target<0 {
			report.problem="A valve needs a water basin with the same ID."
			editor_mark(report,cell)
			return false
		}
		for prior in r.valves[:i] {
			if prior.cell==v.cell {
				report.problem="Two valves cannot share a cell; move one."
				editor_mark(report,cell)
				return false
			}
		}
		basin:=layout.basins[target]
		depth:=editor_tide_depth(v.depth,basin.box)
		if depth==basin.depth {
			report.problem="A valve needs a different depth than its basin's starting depth."
			editor_mark(report,cell)
			editor_mark_box(report,basin.box)
			return false
		}
		box:=editor_actor_box(cell)
		layout.valves[layout.valve_count]={box,target,depth}
		layout.valve_count+=1
	}
	if !water_check(&report.level,layout) {
		report.problem="This water layout does not fit the room."
		return false
	}
	return true
}

// Flooding is an advisory, including if only the alternative setting is
// wet. Existing terrain/void checks remain authoritative hard errors.
editor_tide_warn_restart :: proc(r:^Editor_Room,report:^Editor_Check) {
	for marker in ([2]int{r.spawn,r.checkpoint}) {
		if !editor_cell_valid(marker) { continue }
		actor:=editor_actor_box(marker)
		for z,i in r.tide {
			if z.first==0 { continue }
			box:=editor_tide_box(z)
			level:=(z.tune>>4)&3
			if r.valves[i].cell!=0 { level=max(level,r.valves[i].depth) }
			if level==0 { continue }
			h:=editor_tide_depth(level,box)
			wet:=Rect{box.x,box.y+box.height-h,box.width,h}
			if !overlap(actor,wet) { continue }
			report.caution="Water can flood a restart point. Playtest both valve states and air."
			editor_mark(report,marker,int(r.valves[i].cell)-1)
			editor_mark_box(report,wet)
			return
		}
	}
}
