package workshop

COLS :: 20
ROWS :: 11
CELL_COUNT :: COLS*ROWS
WORLD_CELL :: 64
FERRY_TRAVEL :: 2*WORLD_CELL
PROOF_CAP :: 120*90
ROOM_VERSION :: 9
CABLE_VERSION :: 8
RHYTHM_VERSION :: 7
TIDE_VERSION :: 6
DRY_VERSION :: 5
GEOMETRY_VERSION :: 1
PROOF_VERSION :: 1

Cell :: enum u8 { Empty, Solid, Thorns, Ferry, Ferry_Left, Wind, Crumble, Belt }
Brush :: enum u8 { Erase, Solid, Thorns, Ferry, Spawn, Exit, Checkpoint, Switch, Gate, Ferry_Left, Wind, Crumble, Belt, Water, Valve, Shutter, Phase, Brake, Cable }
Room :: struct {
	cells: [CELL_COUNT]Cell,
	device_tune: [CELL_COUNT]u8,
	spawn, exit, checkpoint, switch_cell, gate_cell: int,
	tide:[TIDE_CAP]Tide_Box,
	valves:[TIDE_CAP]Tide_Valve,
	beat_groups:[BEAT_GROUPS]Beat_Group,
	shutters,phases:[BEAT_BLOCKS]Beat_Part,
	brakes:[BEAT_BRAKES]Beat_Part,
	cable_rails:[CABLE_RAILS]Cable_Rail,
	cable_switch,cable_echo:[CABLE_GROUPS]u8,
	mix: bool,
	trace_channels:[TRACE_CHANNEL_CAP]Trace_Channel,
}
Input_Proof :: struct {
	checksum,goal_checksum: u64,
	len: int,
	tape: [PROOF_CAP]u8,
}

Default_Room :: proc() -> Room {
	room:=Room{spawn=COLS*8+2, exit=COLS*8+17, checkpoint=COLS*8+10, switch_cell=-1, gate_cell=-1}
	for x in 0..<COLS { room.cells[COLS*9+x]=.Solid }
	return room
}
Valid_Cell :: proc(i:int) -> bool { return i>=0 && i<CELL_COUNT }
Cell_X :: proc(i:int) -> f32 { return f32((i%COLS)*WORLD_CELL+WORLD_CELL/2) }
Cell_Y :: proc(i:int) -> f32 { return f32(i/COLS*WORLD_CELL) }
Paint :: proc(r:^Room, brush:Brush, i:int, tune:u8=0) {
	if !Valid_Cell(i) || brush>.Belt { return }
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
	case: r.cells[i]=Cell(brush)
	}
}
Paint_Line :: proc(r:^Room, brush:Brush, a,b:int, tune:u8=0) {
	if !Valid_Cell(a) || !Valid_Cell(b) { return }
	if brush>=.Spawn && brush<=.Gate { Paint(r,brush,b,tune); return }
	x,y:=a%COLS,a/COLS
	x1,y1:=b%COLS,b/COLS
	dx,dy:=abs(x1-x),-abs(y1-y)
	sx:=1 if x1>x else -1
	sy:=1 if y1>y else -1
	err:=dx+dy
	for {
		Paint(r,brush,y*COLS+x,tune)
		if x==x1 && y==y1 { return }
		twice:=2*err
		if twice>=dy { err+=dy; x+=sx }
		if twice<=dx { err+=dx; y+=sy }
	}
}

Selection :: struct {x,y,w,h:int}
Select_Rect :: proc(a,b:int) -> Selection {
	if !Valid_Cell(a) || !Valid_Cell(b) { return {} }
	ax,ay:=a%COLS,a/COLS
	bx,by:=b%COLS,b/COLS
	return {min(ax,bx),min(ay,by),abs(ax-bx)+1,abs(ay-by)+1}
}

Valid_Device_Tune :: proc(cell:Cell,tune:int) -> bool {
	if tune<0 { return false }
	#partial switch cell {
	case .Wind: return tune<=7
	case .Crumble: return tune<=2
	case .Belt: return tune<=1
	case: return tune==0
	}
}
TIDE_CAP :: 8
TIDE_LAYOUT_FIELDS :: 3*TIDE_CAP
TIDE_VALVE_FIELDS :: 2*TIDE_CAP

// Slots are authored IDs, not a transient physics array index. Coordinates
// use cell+1 so an all-zero historical Room is still dry and hash-identical.
Tide_Box :: struct {first,last,tune:u8}
Tide_Valve :: struct {cell,depth:u8}
Tide_Depth :: enum u8 { Dry, Half, Full }
TIDE_DEFAULT :: u8(0x25) // full, light, right

Valid_Tide_Tune :: proc(t:u8) -> bool {
	return t&0x80==0 && (t>>2)&3<=2 && (t>>4)&3<=2
}
Has_Tide :: proc(r:^Room) -> bool { return r.tide!=([TIDE_CAP]Tide_Box{}) || r.valves!=([TIDE_CAP]Tide_Valve{}) }
Paint_Tide :: proc(r:^Room,id,a,b:int,tune:u8) -> bool {
	if id<0 || id>=TIDE_CAP || !Valid_Cell(a) || !Valid_Cell(b) || !Valid_Tide_Tune(tune) { return false }
	s:=Select_Rect(a,b)
	r.tide[id]={u8(s.y*COLS+s.x+1),u8((s.y+s.h-1)*COLS+s.x+s.w),tune}
	return true
}
Place_Tide_Valve :: proc(r:^Room,id,cell:int,depth:u8) -> bool {
	if id<0 || id>=TIDE_CAP || !Valid_Cell(cell) || depth>2 { return false }
	r.valves[id]={u8(cell+1),depth}
	return true
}
Valid_Tide_Box :: proc(z:Tide_Box) -> bool {
	if z.first==0 || z.last==0 { return z==(Tide_Box{}) }
	a,b:=int(z.first)-1,int(z.last)-1
	return Valid_Cell(a) && Valid_Cell(b) && a/COLS<=b/COLS && a%COLS<=b%COLS && Valid_Tide_Tune(z.tune)
}
Valid_Tide_Valve :: proc(v:Tide_Valve) -> bool {
	if v.cell==0 { return v==(Tide_Valve{}) }
	return Valid_Cell(int(v.cell)-1) && v.depth<=2
}
Tide_Contains :: proc(z:Tide_Box,cell:int) -> bool {
	if z.first==0 || !Valid_Cell(cell) { return false }
	a,b:=int(z.first)-1,int(z.last)-1
	return a/COLS<=cell/COLS && cell/COLS<=b/COLS && a%COLS<=cell%COLS && cell%COLS<=b%COLS
}
BEAT_GROUPS :: 4
BEAT_BLOCKS :: 6
BEAT_BRAKES :: 4
BEAT_GROUP_FIELDS :: 2*BEAT_GROUPS
BEAT_PART_FIELDS :: 3*(2*BEAT_BLOCKS+BEAT_BRAKES)

// Zero is the absent position. Authored groups keep a stable ID even when
// sparse; the Game receives compact array indices only after validation.
Beat_Group :: struct {period,offset:u16}
Beat_Part :: struct {cell,group,half:u8}
Valid_Beat_Period :: proc(period,offset:int) -> bool {
	return period>=24 && period<=1200 && period%2==0 && offset>=0 && offset<period
}
Valid_Beat_Group :: proc(g:Beat_Group) -> bool {
	return g==(Beat_Group{}) || Valid_Beat_Period(int(g.period),int(g.offset))
}
Valid_Beat_Part :: proc(p:Beat_Part,b:Brush) -> bool {
	if p.cell==0 { return p==(Beat_Part{}) }
	return Valid_Cell(int(p.cell)-1) && p.group<BEAT_GROUPS && p.half<=1 && (b!=.Brake || p.half==0)
}
Has_Beat :: proc(r:^Room) -> bool {
	return r.beat_groups!=([BEAT_GROUPS]Beat_Group{}) || r.shutters!=([BEAT_BLOCKS]Beat_Part{}) ||
	       r.phases!=([BEAT_BLOCKS]Beat_Part{}) || r.brakes!=([BEAT_BRAKES]Beat_Part{})
}
Beat_Parts :: proc(r:^Room,b:Brush) -> []Beat_Part {
	#partial switch b {
	case .Shutter: return r.shutters[:]
	case .Phase: return r.phases[:]
	case .Brake: return r.brakes[:]
	case: return nil
	}
}
Find_Beat :: proc(r:^Room,cell:int) -> (Brush,int,bool) {
	if !Valid_Cell(cell) { return .Shutter,0,false }
	for b in ([3]Brush{.Shutter,.Phase,.Brake}) {
		for p,i in Beat_Parts(r,b) {
			if int(p.cell)-1==cell { return b,i,true }
		}
	}
	return .Shutter,0,false
}
Prune_Beats :: proc(r:^Room) {
	used:[BEAT_GROUPS]bool
	for b in ([3]Brush{.Shutter,.Phase,.Brake}) {
		for p in Beat_Parts(r,b) {
			if p.cell!=0 && p.group<BEAT_GROUPS { used[p.group]=true }
		}
	}
	for v,i in used { if !v { r.beat_groups[i]={} } }
}
Place_Beat :: proc(r:^Room,b:Brush,cell,id:int,half:bool,period,offset:int) -> bool {
	if b<.Shutter || b>.Brake || !Valid_Cell(cell) || id<0 || id>=BEAT_GROUPS ||
	   !Valid_Beat_Period(period,offset) { return false }
	prev,slot,found:=Find_Beat(r,cell)
	if found && prev!=b { return false }
	parts:=Beat_Parts(r,b)
	if !found {
		slot=-1
		for p,i in parts { if p.cell==0 { slot=i; break } }
	}
	if slot<0 { return false }
	parts[slot]={u8(cell+1),u8(id),u8(half && b!=.Brake)}
	r.beat_groups[id]={u16(period),u16(offset)}
	Prune_Beats(r)
	return true
}
Erase_Beat :: proc(r:^Room,cell:int) -> bool {
	b,i,ok:=Find_Beat(r,cell)
	if !ok { return false }
	Beat_Parts(r,b)[i]={}
	Prune_Beats(r)
	return true
}
CABLE_RAILS :: 6
CABLE_GROUPS :: 4
CABLE_MIN :: 24
CABLE_MAX :: 480
CABLE_DEFAULT :: 110
CABLE_RAIL_FIELDS :: 5*CABLE_RAILS
CABLE_LINK_FIELDS :: 2*CABLE_GROUPS

// Coordinates are stable grid cell+1, zero is absent. Branch group is an
// authored ID 1..4, converted to the compact runtime index after validation.
Cable_Rail :: struct {start,main,alt,group:u8,ticks:u16}
Has_Cable :: proc(r:^Room) -> bool {
	return r.cable_rails!=([CABLE_RAILS]Cable_Rail{}) ||
	       r.cable_switch!=([CABLE_GROUPS]u8{}) || r.cable_echo!=([CABLE_GROUPS]u8{})
}
Valid_Cable_Cell :: proc(c:u8) -> bool { return c==0 || Valid_Cell(int(c)-1) }
Valid_Cable_Rail :: proc(r:Cable_Rail) -> bool {
	if r==(Cable_Rail{}) { return true }
	return (r.start!=0 || r.main!=0 || r.alt!=0) &&
	       Valid_Cable_Cell(r.start) && Valid_Cable_Cell(r.main) && Valid_Cable_Cell(r.alt) &&
	       r.group<=CABLE_GROUPS && r.ticks>=CABLE_MIN && r.ticks<=CABLE_MAX &&
	       ((r.alt==0)==(r.group==0))
}
Cable_Anchor_Allowed :: proc(r:^Room,c:u8) -> bool {
	i:=int(c)-1
	if !Valid_Cell(i) || r.spawn==i || r.exit==i || r.checkpoint==i || r.switch_cell==i || r.gate_cell==i { return false }
	return r.cells[i]==.Empty || r.cells[i]==.Wind
}
Cable_Cycle :: proc(r:^Room) -> int {
	// A start exactly on another endpoint creates a reattach edge. Although
	// reattach is manual, cyclic courses are not part of the authored format.
	edges:[CABLE_RAILS][CABLE_RAILS]bool
	for a,i in r.cable_rails {
		if a.start==0 { continue }
		for b,j in r.cable_rails {
			edges[i][j]=b.start!=0 && (a.main==b.start || a.alt==b.start)
		}
	}
	for k in 0..<CABLE_RAILS {
		for i in 0..<CABLE_RAILS {
			for j in 0..<CABLE_RAILS { edges[i][j]=edges[i][j] || (edges[i][k] && edges[k][j]) }
		}
	}
	for i in 0..<CABLE_RAILS { if edges[i][i] { return i } }
	return -1
}
