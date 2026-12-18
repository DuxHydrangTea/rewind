package game

import workshop "../workshop"

ED_TIDE_CAP :: workshop.TIDE_CAP
ED_TIDE_LAYOUT_FIELDS :: workshop.TIDE_LAYOUT_FIELDS
ED_TIDE_VALVE_FIELDS :: workshop.TIDE_VALVE_FIELDS
Editor_Tide_Box :: workshop.Tide_Box
Editor_Tide_Valve :: workshop.Tide_Valve
Editor_Tide_Depth :: workshop.Tide_Depth
ED_TIDE_DEFAULT :: workshop.TIDE_DEFAULT
editor_tide_tune_valid :: workshop.Valid_Tide_Tune
editor_tide_present :: workshop.Has_Tide
editor_tide_paint :: workshop.Paint_Tide
editor_tide_valve :: workshop.Place_Tide_Valve
editor_tide_box_valid :: workshop.Valid_Tide_Box
editor_tide_valve_valid :: workshop.Valid_Tide_Valve

editor_tide_box :: proc(z:Editor_Tide_Box) -> Rect {
	a,b:=int(z.first)-1,int(z.last)-1
	return {f32((a%ED_COLS)*ED_WORLD_CELL),f32((a/ED_COLS)*ED_WORLD_CELL),
		f32((b%ED_COLS-a%ED_COLS+1)*ED_WORLD_CELL),f32((b/ED_COLS-a/ED_COLS+1)*ED_WORLD_CELL)}
}
editor_tide_contains :: workshop.Tide_Contains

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
