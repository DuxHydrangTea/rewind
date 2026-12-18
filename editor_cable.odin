package main

ED_CABLE_RAILS :: CABLE_Rail_Count
ED_CABLE_GROUPS :: CABLE_Group_Count
ED_CABLE_MIN :: CABLE_MIN_TICKS
ED_CABLE_MAX :: CABLE_MAX_TICKS
ED_CABLE_DEFAULT :: 110
ED_CABLE_RAIL_FIELDS :: 5*ED_CABLE_RAILS
ED_CABLE_LINK_FIELDS :: 2*ED_CABLE_GROUPS

// Coordinates are stable grid cell+1, zero is absent. Branch group is an
// authored ID 1..4, converted to the compact runtime index after validation.
Editor_Cable_Rail :: struct {start,main,alt,group:u8,ticks:u16}
editor_cable_present :: proc(r:^Editor_Room) -> bool {
	return r.cable_rails!=([ED_CABLE_RAILS]Editor_Cable_Rail{}) ||
	       r.cable_switch!=([ED_CABLE_GROUPS]u8{}) || r.cable_echo!=([ED_CABLE_GROUPS]u8{})
}
editor_cable_coord :: proc(c:u8) -> bool { return c==0 || editor_cell_valid(int(c)-1) }
editor_cable_rail_shape :: proc(r:Editor_Cable_Rail) -> bool {
	if r==(Editor_Cable_Rail{}) { return true }
	return (r.start!=0 || r.main!=0 || r.alt!=0) &&
	       editor_cable_coord(r.start) && editor_cable_coord(r.main) && editor_cable_coord(r.alt) &&
	       r.group<=ED_CABLE_GROUPS && r.ticks>=ED_CABLE_MIN && r.ticks<=ED_CABLE_MAX &&
	       ((r.alt==0)==(r.group==0))
}
editor_cable_point :: proc(c:u8) -> Vec {
	at:=int(c)-1
	hero:=editor_actor_box(at)
	return {editor_x(at),hero.y}
}
editor_cable_player :: proc(c:u8) -> Rect { return editor_actor_box(int(c)-1) }
editor_cable_link_box :: proc(c:u8,holder:bool) -> Rect {
	box:=editor_cable_player(c)
	if holder { return {box.x-5,box.y+box.height-4,box.width+10,8} }
	return {box.x-4,box.y,box.width+8,box.height}
}
editor_cable_node_open :: proc(r:^Editor_Room,c:u8) -> bool {
	i:=int(c)-1
	if !editor_cell_valid(i) || r.spawn==i || r.exit==i || r.checkpoint==i || r.switch_cell==i || r.gate_cell==i { return false }
	return r.cells[i]==.Empty || r.cells[i]==.Wind
}
editor_cable_cycle :: proc(r:^Editor_Room) -> int {
	// A start exactly on another endpoint creates a reattach edge. Although
	// reattach is manual, cyclic courses are not part of the authored format.
	edges:[ED_CABLE_RAILS][ED_CABLE_RAILS]bool
	for a,i in r.cable_rails {
		if a.start==0 { continue }
		for b,j in r.cable_rails {
			edges[i][j]=b.start!=0 && (a.main==b.start || a.alt==b.start)
		}
	}
	for k in 0..<ED_CABLE_RAILS {
		for i in 0..<ED_CABLE_RAILS {
			for j in 0..<ED_CABLE_RAILS { edges[i][j]=edges[i][j] || (edges[i][k] && edges[k][j]) }
		}
	}
	for i in 0..<ED_CABLE_RAILS { if edges[i][i] { return i } }
	return -1
}

editor_cable_check :: proc(r:^Editor_Room,report:^Editor_Check) -> bool {
	if !editor_cable_present(r) { return true }
	l:=&report.cable
	used:[ED_CABLE_GROUPS]bool
	starts:[ED_SIZE]bool
	for rail in r.cable_rails {
		if rail==(Editor_Cable_Rail{}) { continue }
		if !editor_cable_rail_shape(rail) || rail.start==0 || rail.main==0 ||
		   rail.start==rail.main || rail.alt==rail.start || rail.alt==rail.main {
			report.problem="Cable needs distinct start and landing cells, a valid branch and 24-480 ticks."
			editor_mark(report,int(rail.start)-1,int(rail.main)-1,int(rail.alt)-1)
			return false
		}
		for c in ([3]u8{rail.start,rail.main,rail.alt}) {
			if c>0 && !editor_cable_node_open(r,c) {
				report.problem="Cable nodes cannot be inside terrain or on another room marker."
				editor_mark(report,int(c)-1)
				return false
			}
		}
		at:=int(rail.start)-1
		if starts[at] {
			report.problem="Two cable rails cannot share a start."
			editor_mark(report,at)
			return false
		}
		start:=editor_cable_point(rail.start)
		if !cable_run_ok(start,editor_cable_point(rail.main),int(rail.ticks)) ||
		   (rail.alt!=0 && !cable_run_ok(start,editor_cable_point(rail.alt),int(rail.ticks))) {
			report.problem="Cable moves too far per tick. Increase ticks or bring landings closer."
			editor_mark(report,at,int(rail.main)-1,int(rail.alt)-1)
			return false
		}
		starts[at]=true
		if rail.group>0 { used[rail.group-1]=true }
	}
	if i:=editor_cable_cycle(r); i>=0 {
		report.problem="Cable graph has a cycle. Make node-to-node routes acyclic."
		editor_mark(report,int(r.cable_rails[i].start)-1)
		return false
	}
	group_index:[ED_CABLE_GROUPS]int
	link_cells:[ED_SIZE]bool
	for i in 0..<ED_CABLE_GROUPS {
		manual,hold:=r.cable_switch[i],r.cable_echo[i]
		if used[i]!=(manual!=0 || hold!=0) {
			report.problem="Cable branch needs a linked selector or echo holder; controls need that branch."
			editor_mark(report,int(manual)-1,int(hold)-1)
			for rail in r.cable_rails { if int(rail.group)==i+1 { editor_mark(report,int(rail.start)-1) } }
			return false
		}
		if !used[i] { continue }
		group_index[i]=l.group_count
		l.group_count+=1
		for c,j in ([2]u8{manual,hold}) {
			if c==0 { continue }
			at:=int(c)-1
			if !editor_cable_node_open(r,c) || starts[at] || link_cells[at] {
				report.problem="Cable controls need separate clear cells away from rail starts."
				editor_mark(report,at)
				return false
			}
			link_cells[at]=true
			if j==0 { l.switches[l.switch_count]={editor_cable_link_box(c,false),group_index[i]}; l.switch_count+=1 }
			else { l.selectors[l.selector_count]={editor_cable_link_box(c,true),group_index[i]}; l.selector_count+=1 }
		}
	}
	for rail in r.cable_rails {
		if rail.start==0 { continue }
		main:=editor_cable_point(rail.main)
		alt,group:=main,-1
		if rail.alt!=0 { alt,group=editor_cable_point(rail.alt),group_index[rail.group-1] }
		l.rails[l.rail_count]={editor_cable_point(rail.start),main,alt,int(rail.ticks),group}
		l.rail_count+=1
	}
	if !cable_layout_ok(l) {
		report.problem="Cable rail or control bounds are invalid."
		return false
	}
	return true
}

// A free node is structurally legal even when a moving device, a gate, the
// void, or a short release drift may block that route. Chosen phases/release
// velocities are simulated only by a real successful playtest.
editor_cable_release_risk :: proc(c:u8,report:^Editor_Check,landing:bool) -> bool {
	box:=editor_cable_player(c)
	safe_y:=f32(H-12-SPIKE_H)
	if box.y+box.height>=safe_y { return true }
	near:=box
	if landing { near.x-=12; near.width+=24 }
	trap:=near
	if landing { trap.height+=12 }
	for tile in report.level.tiles[:report.level.count] {
		if overlap(near,editor_tile_sweep(tile)) || overlap(trap,spike_rect(tile)) { return true }
	}
	if overlap(near,report.level.editor_gate) { return true }
	for t in report.rhythm.shutters[:report.rhythm.shutter_count] { if overlap(near,t.box) { return true } }
	for t in report.rhythm.platforms[:report.rhythm.platform_count] { if overlap(near,t.box) { return true } }
	return false
}
editor_cable_warn :: proc(r:^Editor_Room,report:^Editor_Check) {
	for rail in r.cable_rails {
		if rail.start==0 { continue }
		for c,i in ([3]u8{rail.start,rail.main,rail.alt}) {
			if c>0 && editor_cable_release_risk(c,report,i!=0) {
				report.caution="Cable endpoint or release may be blocked or hazardous. Playtest that branch."
				editor_mark(report,int(c)-1)
				return
			}
		}
	}
}
