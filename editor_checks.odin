package main

ED_COLS :: 20
ED_ROWS :: 11
ED_SIZE :: ED_COLS*ED_ROWS
ED_WORLD_CELL :: 64
ED_FERRY_TRAVEL :: 2*ED_WORLD_CELL
ED_PROOF_CAP :: 120*90
ED_VERSION :: 8
ED_RHYTHM_VERSION :: 7
ED_TIDE_VERSION :: 6
ED_DRY_VERSION :: 5
ED_GEOMETRY_VERSION :: 1
ED_PROOF_VERSION :: 1

Editor_Cell :: enum u8 { Empty, Solid, Thorns, Ferry, Ferry_Left, Wind, Crumble, Belt }
Editor_Brush :: enum u8 { Erase, Solid, Thorns, Ferry, Spawn, Exit, Checkpoint, Switch, Gate, Ferry_Left, Wind, Crumble, Belt, Water, Valve, Shutter, Phase, Brake, Cable }
Editor_Room :: struct {
	cells: [ED_SIZE]Editor_Cell,
	device_tune: [ED_SIZE]u8,
	spawn, exit, checkpoint, switch_cell, gate_cell: int,
	tide:[ED_TIDE_CAP]Editor_Tide_Box,
	valves:[ED_TIDE_CAP]Editor_Tide_Valve,
	beat_groups:[ED_BEAT_GROUPS]Editor_Beat_Group,
	shutters,phases:[ED_BEAT_BLOCKS]Editor_Beat_Part,
	brakes:[ED_BEAT_BRAKES]Editor_Beat_Part,
	cable_rails:[ED_CABLE_RAILS]Editor_Cable_Rail,
	cable_switch,cable_echo:[ED_CABLE_GROUPS]u8,
}
Editor_Check :: struct {
	level: Level,
	devices: Device_Layout,
	water: Water_Layout,
	rhythm: Rhythm_Layout,
	cable: Cable_Layout,
	marked:[ED_SIZE]bool,
	problem, caution: string,
}
Editor_Proof :: struct {
	checksum,goal_checksum: u64,
	len: int,
	tape: [ED_PROOF_CAP]u8,
}

editor_default :: proc() -> Editor_Room {
	room:=Editor_Room{spawn=ED_COLS*8+2, exit=ED_COLS*8+17, checkpoint=ED_COLS*8+10, switch_cell=-1, gate_cell=-1}
	for x in 0..<ED_COLS { room.cells[ED_COLS*9+x]=.Solid }
	return room
}
editor_cell_valid :: proc(i:int) -> bool { return i>=0 && i<ED_SIZE }
editor_x :: proc(i:int) -> f32 { return f32((i%ED_COLS)*ED_WORLD_CELL+ED_WORLD_CELL/2) }
editor_y :: proc(i:int) -> f32 { return f32(i/ED_COLS*ED_WORLD_CELL) }
editor_actor_box :: proc(i:int) -> Rect {
	return {editor_x(i)-PW*0.5,editor_y(i)+ED_WORLD_CELL-PH,PW,PH}
}
editor_place :: proc(r:^Editor_Room, brush:Editor_Brush, i:int, tune:u8=0) {
	if !editor_cell_valid(i) || brush>.Belt { return }
	if r.spawn==i { r.spawn=-1 }
	if r.exit==i { r.exit=-1 }
	if r.checkpoint==i { r.checkpoint=-1 }
	if r.switch_cell==i { r.switch_cell=-1 }
	if r.gate_cell==i { r.gate_cell=-1 }
	r.device_tune[i]=0
	#partial switch brush {
	case .Spawn: r.cells[i]=.Empty; r.spawn=i
	case .Exit: r.cells[i]=.Empty; r.exit=i
	case .Checkpoint: r.cells[i]=.Empty; r.checkpoint=i
	case .Switch: r.cells[i]=.Empty; r.switch_cell=i
	case .Gate: r.cells[i]=.Empty; r.gate_cell=i
	case .Ferry_Left: r.cells[i]=.Ferry_Left
	case .Wind: r.cells[i]=.Wind; r.device_tune[i]=tune&7
	case .Crumble: r.cells[i]=.Crumble; r.device_tune[i]=min(tune,2)
	case .Belt: r.cells[i]=.Belt; r.device_tune[i]=tune&1
	case: r.cells[i]=Editor_Cell(brush)
	}
}
editor_brush_line :: proc(r:^Editor_Room, brush:Editor_Brush, a,b:int, tune:u8=0) {
	if !editor_cell_valid(a) || !editor_cell_valid(b) { return }
	if brush>=.Spawn && brush<=.Gate { editor_place(r,brush,b,tune); return }
	x,y:=a%ED_COLS,a/ED_COLS
	x1,y1:=b%ED_COLS,b/ED_COLS
	dx,dy:=abs(x1-x),-abs(y1-y)
	sx:=1 if x1>x else -1
	sy:=1 if y1>y else -1
	err:=dx+dy
	for {
		editor_place(r,brush,y*ED_COLS+x,tune)
		if x==x1 && y==y1 { return }
		twice:=2*err
		if twice>=dy { err+=dy; x+=sx }
		if twice<=dx { err+=dx; y+=sy }
	}
}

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
	l:=&report.level
	if !editor_cell_valid(r.spawn) || !editor_cell_valid(r.exit) ||
		(r.checkpoint!=-1 && !editor_cell_valid(r.checkpoint)) {
		report.problem="Place one spawn and one exit."
		return
	}
	has_gate:=r.gate_cell!=-1 || r.switch_cell!=-1
	if has_gate && (!editor_cell_valid(r.gate_cell) || !editor_cell_valid(r.switch_cell)) {
		report.problem="Place a switch and its gate as a pair."
		editor_mark(&report,r.switch_cell,r.gate_cell)
		return
	}
	markers:=[5]int{r.spawn,r.exit,r.checkpoint,r.switch_cell,r.gate_cell}
	for marker,j in markers {
		if marker<0 { continue }
		for prev in markers[:j] {
			if prev==marker { report.problem="Keep the markers on separate cells."; editor_mark(&report,marker); return }
		}
		if r.cells[marker]!=.Empty {
			report.problem="A marker overlaps terrain or a device."
			editor_mark(&report,marker)
			return
		}
	}
	if has_gate {
		if r.gate_cell<ED_COLS || editor_y(r.gate_cell)+ED_WORLD_CELL>=H-12 {
			report.problem="Gate must fit two cells above the void."
			editor_mark(&report,r.gate_cell)
			return
		}
		l.editor_gate=editor_gate_box(r.gate_cell)
		b:=editor_actor_box(r.switch_cell)
		l.editor_switch={b.x-4,b.y,b.width+8,b.height}
	}
	for marker,j in ([2]int{r.spawn,r.checkpoint}) {
		if marker<0 { continue }
		below:=marker+ED_COLS
		if !editor_cell_valid(below) || r.cells[below]!=.Solid {
			dynamic_floor:=editor_cell_valid(below) && (r.cells[below]==.Crumble || r.cells[below]==.Belt || r.cells[below]==.Ferry || r.cells[below]==.Ferry_Left)
			if dynamic_floor { report.problem="A restart must stand on permanent ground, not a device." }
			else { report.problem="Spawn needs a solid cell beneath it." if j==0 else "Checkpoint needs a solid cell below." }
			editor_mark(&report,marker,below)
			return
		}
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
	if !editor_tide_check(r,&report) || !editor_beat_check(r,&report) || !editor_cable_check(r,&report) { return }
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
	return
}

// This is not a jump solver: allow any direction and ignore moving platforms,
// thorns and gravity. Warn, rather than reject, if the coarse grid is closed.
editor_open_route :: proc(r:^Editor_Room,l:^Level,target:int,gate_closed:bool) -> bool {
	CELL :: 16
	ABOVE :: 128
	COLS :: W/CELL
	ROWS :: (H+ABOVE)/CELL
	sx:=int(editor_x(r.spawn))/CELL
	sy:=(int(editor_actor_box(r.spawn).y)+ABOVE)/CELL
	ex:=int(editor_x(target))/CELL
	ey:=(int(editor_actor_box(target).y)+ABOVE)/CELL
	goal:=ey*COLS+ex
	queue:[COLS*ROWS]int
	seen:[COLS*ROWS]bool
	count:=1
	queue[0]=sy*COLS+sx
	seen[queue[0]]=true
	for at:=0; at<count; at+=1 {
		i:=queue[at]
		if i==goal { return true }
		x,y:=i%COLS,i/COLS
		xs:=[4]int{x-1,x+1,x,x}
		ys:=[4]int{y,y,y-1,y+1}
		for xx,j in xs {
			yy:=ys[j]
			if xx<0 || xx>=COLS || yy<0 || yy>=ROWS { continue }
			key:=yy*COLS+xx
			if seen[key] { continue }
			seen[key]=true
			probe:=Rect{f32(xx*CELL)-PW*0.5+1,f32(yy*CELL-ABOVE)+1,PW-2,PH-2}
			if probe.x<0 || probe.x+probe.width>W || probe.y+probe.height>=H-12-SPIKE_H { continue }
			blocked:=false
			for tile in l.tiles[:l.count] {
				if tile.travel==0 && tile.spikes==0 && overlap(probe,tile.box) { blocked=true; break }
			}
			if !blocked && !(gate_closed && overlap(probe,l.editor_gate)) { queue[count]=key; count+=1 }
		}
	}
	return false
}

editor_room_load :: proc(g:^Game,r:^Editor_Room) -> bool {
	result:=editor_check(r)
	if result.problem!="" { return false }
	g.level=result.level
	g.devices={layout=result.devices}
	g.time=0 // Same ferry phase and first history sample in play and replay.
	g.water={layout=result.water}
	g.rhythm={layout=result.rhythm}
	spawn(g)
	if result.water.basin_count>0 { water_init(g) }
	if result.rhythm.group_count>0 { rhythm_init(g) }
	g.cable={}
	if result.cable.rail_count>0 { cable_init(g,result.cable) }
	return true
}

editor_checksum :: proc(r:^Editor_Room) -> u64 {
	// Canonical byte order, independent of alignment/padding and host endian.
	h:=u64(0xcbf29ce484222325)
	for n in ([6]int{ED_GEOMETRY_VERSION,ED_PROOF_VERSION,ED_COLS,r.spawn,r.exit,r.checkpoint}) {
		v:=u64(n+1)
		for shift in 0..<4 {
			h=(h~((v>>u64(8*shift)) & 255))*0x100000001b3
		}
	}
	gale:=false
	for cell in r.cells {
		h=(h~u64(cell))*0x100000001b3
		gale=gale || cell>=.Wind
	}
	// V1-V3 receipts keep exactly their old geometry hash if no device exists.
	if gale {
		h=(h~u64(0x47))*0x100000001b3
		for tune in r.device_tune { h=(h~u64(tune))*0x100000001b3 }
	}
	if r.switch_cell!=-1 || r.gate_cell!=-1 {
		// Retain existing v1 hashes only when neither new marker is present.
		for n in ([2]int{r.switch_cell,r.gate_cell}) {
			v:=u64(n+1)
			for shift in 0..<4 { h=(h~((v>>u64(8*shift)) & 255))*0x100000001b3 }
		}
	}
	if editor_tide_present(r) {
		h=(h~u64(0xA7))*0x100000001b3
		for z,i in r.tide {
			v:=r.valves[i]
			for n in ([5]u8{z.first,z.last,z.tune,v.cell,v.depth}) { h=(h~u64(n))*0x100000001b3 }
		}
	}
	if editor_beat_present(r) {
		h=(h~u64(0xB9))*0x100000001b3
		for g in r.beat_groups {
			for n in ([2]u16{g.period,g.offset}) {
				for shift in ([2]u16{0,8}) { h=(h~u64(u8(n>>shift)))*0x100000001b3 }
			}
		}
		for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
			for p in editor_beat_parts(r,b) {
				for n in ([3]u8{p.cell,p.group,p.half}) { h=(h~u64(n))*0x100000001b3 }
			}
		}
	}
	if editor_cable_present(r) {
		h=(h~u64(0xCD))*0x100000001b3
		for rail in r.cable_rails {
			for n in ([6]u8{rail.start,rail.main,rail.alt,rail.group,u8(rail.ticks),u8(rail.ticks>>8)}) {
				h=(h~u64(n))*0x100000001b3
			}
		}
		for c,i in r.cable_switch {
			h=(h~u64(c))*0x100000001b3
			h=(h~u64(r.cable_echo[i]))*0x100000001b3
		}
	}
	return h
}

editor_encode :: proc(c:Controls) -> u8 {
	axis:=u8(1) if c.axis<0 else 2 if c.axis>0 else 0
	return axis | (u8(c.jump)<<2) | (u8(c.held)<<3) | (u8(c.push)<<4) | (u8(c.action)<<5)
}
editor_decode :: proc(b:u8) -> Controls {
	ax:=b&3
	return {axis=-1 if ax==1 else 1 if ax==2 else 0, jump=b&4!=0, held=b&8!=0, push=b&16!=0, action=b&32!=0}
}
editor_valid_word :: proc(b:u8) -> bool { return b&3!=3 && b&0xc0==0 }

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
