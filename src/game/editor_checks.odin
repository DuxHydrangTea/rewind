package game

import workshop "../workshop"

ED_COLS :: workshop.COLS
ED_ROWS :: workshop.ROWS
ED_SIZE :: workshop.CELL_COUNT
ED_WORLD_CELL :: workshop.WORLD_CELL
ED_FERRY_TRAVEL :: workshop.FERRY_TRAVEL
ED_PROOF_CAP :: workshop.PROOF_CAP
ED_VERSION :: workshop.ROOM_VERSION
ED_CABLE_VERSION :: workshop.CABLE_VERSION
ED_RHYTHM_VERSION :: workshop.RHYTHM_VERSION
ED_TIDE_VERSION :: workshop.TIDE_VERSION
ED_DRY_VERSION :: workshop.DRY_VERSION
ED_GEOMETRY_VERSION :: workshop.GEOMETRY_VERSION
ED_PROOF_VERSION :: workshop.PROOF_VERSION
Editor_Cell :: workshop.Cell
Editor_Brush :: workshop.Brush
Editor_Room :: workshop.Room

Editor_Check :: struct {
	level: Level,
	devices: Device_Layout,
	water: Water_Layout,
	rhythm: Rhythm_Layout,
	cable: Cable_Layout,
	trace:Trace_Layout,
	trace_note:Editor_Trace_Note,
	marked:[ED_SIZE]bool,
	problem, caution: string,
	mixed_action_warning,mixed_restart_warning,mixed_trace_action_warning: bool,
}
Editor_Proof :: workshop.Input_Proof
editor_default :: workshop.Default_Room
editor_cell_valid :: workshop.Valid_Cell
editor_x :: workshop.Cell_X
editor_y :: workshop.Cell_Y

editor_actor_box :: proc(i:int) -> Rect {
	return {editor_x(i)-PW*0.5,editor_y(i)+ED_WORLD_CELL-PH,PW,PH}
}
editor_place :: workshop.Paint
editor_brush_line :: workshop.Paint_Line

editor_mark :: proc(report:^Editor_Check, indices:..int) {
	for i in indices { if editor_cell_valid(i) { report.marked[i]=true } }
}
editor_mark_box :: proc(report:^Editor_Check,b:Rect) {
	if b.width<=0 { return }
	for y in max(0,int(b.y)/ED_WORLD_CELL)..=min(ED_ROWS-1,int(b.y+max(1,b.height)-1)/ED_WORLD_CELL) {
		for x in max(0,int(b.x)/ED_WORLD_CELL)..=min(ED_COLS-1,int(b.x+b.width-1)/ED_WORLD_CELL) {
			editor_mark(report,y*ED_COLS+x)
		}
	}
}

editor_gate_box :: proc(i:int) -> Rect {
	return {editor_x(i)-ED_WORLD_CELL*0.5,editor_y(i)-ED_WORLD_CELL,ED_WORLD_CELL,2*ED_WORLD_CELL}
}

editor_tile_sweep :: proc(t:Tile) -> Rect {
	if t.travel<=0 { return t.box }
	return {t.base,t.box.y,t.box.width+t.travel,t.box.height}
}

editor_marker_clear :: proc(level:^Level, cell:int, ferry_sweep:=false) -> bool {
	b:=editor_actor_box(cell)
	if b.y+b.height>=H-12-SPIKE_H { return false }
	for tile in level.tiles[:level.count] {
		box:=tile.box
		if ferry_sweep { box=editor_tile_sweep(tile) }
		if overlap(b,box) || overlap(b,spike_rect(tile)) { return false }
	}
	return true
}

editor_check_markers :: proc(r:^Editor_Room) -> (report:Editor_Check) {
	report.level=Level{high_ferry=-1,width=W}
	checked:=workshop.Check_Markers(r,H,12)
	report.problem,report.marked=checked.problem,checked.marked
	if checked.gate_allowed {
		report.level.editor_gate=editor_gate_box(r.gate_cell)
		b:=editor_actor_box(r.switch_cell)
		report.level.editor_switch={b.x-4,b.y,b.width+8,b.height}
	}
	return
}

// Drag feedback: preflight unique markers and only inspect touched rows.
editor_check_dirty :: proc(r:^Editor_Room,rows:u16) -> (report:Editor_Check) {
	report=editor_check_markers(r)
	if report.problem!="" { return }
	for y in 0..<ED_ROWS {
		if rows&(u16(1)<<u16(y))==0 { continue }
		for x in 0..<ED_COLS {
			i:=y*ED_COLS+x
			v:=r.cells[i]
			if v>.Belt || !editor_device_tune_valid(v,int(r.device_tune[i])) {
				report.problem="A device has an invalid setting."
			} else if v==.Ferry && x+3>ED_COLS || v==.Ferry_Left && x<2 {
				report.problem="Ferry needs two free cells on its starting travel side."
			}
			if report.problem!="" { editor_mark(&report,i); return }
		}
	}
	return
}

// Stationary cells form horizontal slabs; start/checkpoint anchors get a
// private split so there can be two independent beacons on a long platform.
editor_check :: proc(r:^Editor_Room) -> (report:Editor_Check) {
	report=editor_check_markers(r)
	if report.problem!="" { return }
	l:=&report.level
	has_gate:=r.gate_cell!=-1
	markers:=[5]int{r.spawn,r.exit,r.checkpoint,r.switch_cell,r.gate_cell}
	spawn_tile:=-1
	for y in 0..<ED_ROWS {
		for x:=0; x<ED_COLS; {
			i:=y*ED_COLS+x
			v,tune:=r.cells[i],r.device_tune[i]
			if v>.Belt || !editor_device_tune_valid(v,int(tune)) {
				report.problem="A device has an invalid setting."
				editor_mark(&report,i)
				return
			}
			if v==.Empty { x+=1; continue }
			if v!=.Wind && l.count>=MAX_TILES {
				report.problem="Too many blocks: join horizontal cells."
				editor_mark(&report,i)
				return
			}
			n:=1
			if v!=.Ferry && v!=.Ferry_Left {
				for x+n<ED_COLS && r.cells[i+n]==v && r.device_tune[i+n]==tune &&
					i+n!=r.spawn+ED_COLS && (r.checkpoint<0 || i+n!=r.checkpoint+ED_COLS) { n+=1 }
			}
			b:=Rect{f32(x*ED_WORLD_CELL),f32(y*ED_WORLD_CELL),f32(n*ED_WORLD_CELL),ED_WORLD_CELL}
			if !editor_add_gale_device(&report,v,i,b,tune) { return }
			if v==.Wind { x+=n; continue } // Aero zone is not collision geometry.
			t:=Tile{box=b,base=b.x}
			#partial switch v {
			case .Thorns:
				t.box.y+=ED_WORLD_CELL-10
				t.box.height=0
				t.spikes=t.box.width
			case .Ferry,.Ferry_Left:
				if v==.Ferry && x+3>ED_COLS || v==.Ferry_Left && x<2 {
					report.problem="Ferry needs two free cells on its starting travel side."
					editor_mark(&report,i)
					return
				}
				t.box.height=26
				t.travel=ED_FERRY_TRAVEL
				if v==.Ferry_Left {
					t.base-=t.travel
					t.spikes=-1 // Only Workshop ferries decode this as a reversed start phase.
				}
			}
			if v==.Solid && (i==r.spawn+ED_COLS || i==r.checkpoint+ED_COLS && r.checkpoint>=0) {
				t.flag=true
				t.base=-editor_x(i-ED_COLS)
				if i==r.spawn+ED_COLS { spawn_tile=l.count }
			}
			l.tiles[l.count]=t
			l.count+=1
			x+=n
		}
	}
	assert(spawn_tile>=0)
	l.tiles[0],l.tiles[spawn_tile]=l.tiles[spawn_tile],l.tiles[0]
	editor_remap_device_tiles(&report.devices,spawn_tile)
	if !device_check(l,&report.devices) {
		report.problem="Device geometry is invalid."
		for v,i in r.cells { if v>=.Wind { editor_mark(&report,i) } }
		return
	}
	l.portal={editor_x(r.exit),editor_y(r.exit)+ED_WORLD_CELL-38}
	if !editor_marker_clear(l,r.spawn,true) || (r.checkpoint>=0 && !editor_marker_clear(l,r.checkpoint,true)) {
		report.problem="A spawn or checkpoint is in a hazard."
		if !editor_marker_clear(l,r.spawn,true) { editor_mark(&report,r.spawn) }
		if r.checkpoint>=0 && !editor_marker_clear(l,r.checkpoint,true) { editor_mark(&report,r.checkpoint) }
		return
	}
	if has_gate {
		for marker in markers[:4] {
			if marker>=0 && overlap(editor_actor_box(marker),l.editor_gate) {
				report.problem="The closed gate overlaps a marker."
				editor_mark(&report,marker,r.gate_cell)
				editor_mark_box(&report,l.editor_gate)
				return
			}
		}
		if !editor_marker_clear(l,r.switch_cell) {
			report.problem="Switch overlaps a hazard or the void."
			editor_mark(&report,r.switch_cell)
			return
		}
		for tile in l.tiles[:l.count] {
			swept:=editor_tile_sweep(tile)
			if overlap(swept,l.editor_gate) || overlap(spike_rect(tile),l.editor_gate) {
				report.problem="Gate overlaps solid, thorns or a ferry track."
				editor_mark_box(&report,l.editor_gate)
				editor_mark_box(&report,tile.box)
				return
			}
		}
	}
	if !editor_marker_clear(l,r.exit) {
		report.problem="Exit overlaps a hazard or the bottom void."
		editor_mark(&report,r.exit)
		return
	}
	for t,i in l.tiles[:l.count] {
		if t.travel<=0 { continue }
		sweep:=editor_tile_sweep(t)
		for other,j in l.tiles[:l.count] {
			if i==j { continue }
			ob:=editor_tile_sweep(other)
			if overlap(sweep,ob) || overlap(sweep,spike_rect(other)) {
				report.problem="Ferry track sweeps through solid or thorns."
				editor_mark_box(&report,t.box)
				editor_mark_box(&report,other.box)
				return
			}
		}
	}
	if !editor_tide_check(r,&report) || !editor_beat_check(r,&report) || !editor_cable_check(r,&report) || !editor_trace_check(r,&report) { return }
	// Only flag obvious geometry. Echoes and ferry timing can make a route
	// possible that a conventional static jump simulation would reject.
	spawn,exit:=editor_actor_box(r.spawn),editor_actor_box(r.exit)
	if abs(spawn.x-exit.x)<PW && abs(spawn.y-exit.y)<PH {
		report.caution="Spawn and exit are very close."
		editor_mark(&report,r.spawn,r.exit)
	}
	if r.exit+ED_COLS>=ED_SIZE || (r.cells[r.exit+ED_COLS]!=.Solid && r.cells[r.exit+ED_COLS]!=.Belt && r.cells[r.exit+ED_COLS]!=.Crumble) {
		report.caution="Exit has no solid landing right beneath it."
		editor_mark(&report,r.exit,r.exit+ED_COLS)
	}
	if !editor_open_route(r,l,r.exit,false) {
		report.caution="Exit may be boxed in by solid terrain."
		editor_mark(&report,r.exit)
	}
	if has_gate && !editor_open_route(r,l,r.switch_cell,true) {
		report.caution="Switch may be unreachable while its gate is shut."
		editor_mark(&report,r.switch_cell,r.gate_cell)
	}
	editor_warning_gale_markers(r,&report)
	editor_tide_warn_restart(r,&report)
	editor_beat_warn_restart(r,&report)
	editor_cable_warn(r,&report)
	editor_trace_warn(r,&report)
	if r.mix { editor_mixed_check(r,&report) }
	return
}

// This is not a jump solver: allow any direction and ignore moving platforms,
// thorns and gravity. Warn, rather than reject, if the coarse grid is closed.
ED_ROUTE_CELL :: 16
ED_ROUTE_ABOVE :: 128
Editor_Route_Context :: struct {level:^Level,gate_closed:bool,closed_trace:Rect}
editor_route_passable :: proc(x,y:int,user:rawptr) -> bool {
	env:=cast(^Editor_Route_Context)user
	probe:=Rect{f32(x*ED_ROUTE_CELL)-PW*0.5+1,f32(y*ED_ROUTE_CELL-ED_ROUTE_ABOVE)+1,PW-2,PH-2}
	if probe.x<0 || probe.x+probe.width>W || probe.y+probe.height>=H-12-SPIKE_H { return false }
	for tile in env.level.tiles[:env.level.count] {
		if tile.travel==0 && tile.spikes==0 && overlap(probe,tile.box) { return false }
	}
	return !overlap(probe,env.closed_trace) && (!env.gate_closed || !overlap(probe,env.level.editor_gate))
}
editor_open_route :: proc(r:^Editor_Room,l:^Level,target:int,gate_closed:bool,closed_trace:Rect={}) -> bool {
	start:=workshop.Route_Cell{int(editor_x(r.spawn))/ED_ROUTE_CELL,(int(editor_actor_box(r.spawn).y)+ED_ROUTE_ABOVE)/ED_ROUTE_CELL}
	goal:=workshop.Route_Cell{int(editor_x(target))/ED_ROUTE_CELL,(int(editor_actor_box(target).y)+ED_ROUTE_ABOVE)/ED_ROUTE_CELL}
	env:=Editor_Route_Context{l,gate_closed,closed_trace}
	return workshop.Cardinal_Route(W/ED_ROUTE_CELL,(H+ED_ROUTE_ABOVE)/ED_ROUTE_CELL,start,goal,editor_route_passable,&env)
}

editor_room_load :: proc(g:^Game,r:^Editor_Room) -> bool {
	result:=editor_check(r)
	if result.problem!="" { return false }
	g.level=result.level
	g.mixed={enabled=r.mix}
	g.pack_events={}
	g.devices={layout=result.devices}
	g.time=0 // Same ferry phase and first history sample in play and replay.
	g.water={layout=result.water}
	g.rhythm={layout=result.rhythm}
	spawn(g)
	if result.water.basin_count>0 { water_init(g) }
	if result.rhythm.group_count>0 { rhythm_init(g) }
	g.cable={}
	if result.cable.rail_count>0 { cable_init(g,result.cable) }
	g.trace={}
	if result.trace.zone_count>0 { trace_init(g,result.trace) }
	return true
}

editor_checksum :: workshop.Layout_Checksum

editor_encode :: proc(c:Controls) -> u8 {
	axis:=u8(1) if c.axis<0 else 2 if c.axis>0 else 0
	return axis | (u8(c.jump)<<2) | (u8(c.held)<<3) | (u8(c.push)<<4) | (u8(c.action)<<5)
}
editor_decode :: proc(b:u8) -> Controls {
	ax:=b&3
	return {axis=-1 if ax==1 else 1 if ax==2 else 0, jump=b&4!=0, held=b&8!=0, push=b&16!=0, action=b&32!=0}
}
editor_valid_word :: workshop.Valid_Input_Word

editor_verifying: bool

// Synchronous API for non-frame verification callers (tests/tooling).
// The live Workshop, shelf and import preview use the same sliced engine.
editor_replay :: proc(r:^Editor_Room,tape:[]u8,checksum:u64,rules:^Challenge_Rules=nil,outcome:^Challenge_Outcome=nil) -> bool {
	if outcome!=nil { outcome^={} }
	run:Editor_Replay_Run
	if !editor_replay_begin(&run,r,len(tape),checksum,rules) { return false }
	editor_replay_slice(&run,tape,ED_PROOF_CAP,0)
	if outcome!=nil && run.state==.Passed { outcome^=run.outcome }
	return run.state==.Passed
}

editor_challenge_snapshot :: proc() -> []byte {
	if !editor_ready || editor_check(&editor_draft).problem!="" { return nil }
	return editor_serialize(&editor_draft,nil)
}
editor_challenge_from_bytes :: proc(g:^Game,bytes:[]byte) -> (u64,bool) {
	r:Editor_Room
	p:Editor_Proof
	metadata:Editor_Metadata
	if !editor_deserialize(bytes,&r,&p,true,&metadata) || p.len!=0 ||
	   metadata!=editor_default_metadata() { return 0,false }
	g^=Game{practice=true,editor_room=1}
	if !editor_room_load(g,&r) { return 0,false }
	return editor_checksum(&r),true
}
