package workshop

import "core:testing"

@(test)
terrain_and_route :: proc(t:^testing.T) {
	r:=Default_Room()
	testing.expect(t,Valid_Cell(r.spawn) && !Valid_Cell(CELL_COUNT))
	Paint_Line(&r,.Wind,0,2,7)
	testing.expect(t,r.cells[0]==.Wind && r.device_tune[2]==7)
	testing.expect(t,Cardinal_Route(3,2,{0,0},{2,0},nil,nil))
	testing.expect(t,!Cardinal_Route(3,2,{-1,0},{2,0},nil,nil))
}
@(test)
bounded_author_data :: proc(t:^testing.T) {
	testing.expect(t,Valid_Name("The Ferry 2") && !Valid_Name("../escape") && !Valid_Name(" room"))
	n:Notes
	testing.expect(t,Set_Notes(&n,"Tiếng Việt\nDòng thứ hai"))
	testing.expect(t,Notes_Prefix(&n,20)=="Tiếng Việt")
	testing.expect(t,!Set_Notes(&n,"x\u202ey"))
	testing.expect(t,!Validate_Wire(transmute([]u8)string("{\"cells\":[],\"unexpected\":3}")))
}

test_passable :: proc(x,y:int,user:rawptr) -> bool {
	grid:=cast(^[6]bool)user
	return grid[y*3+x]
}
@(test)
cardinal_is_bounded_and_does_not_cross_diagonals :: proc(t:^testing.T) {
	grid:=[6]bool{true,false,true,false,true,true}
	testing.expect(t,!Cardinal_Route(3,2,{0,0},{2,1},test_passable,&grid))
	grid[1]=true
	testing.expect(t,Cardinal_Route(3,2,{0,0},{2,1},test_passable,&grid))
	testing.expect(t,!Cardinal_Route(128,128,{0,0},{0,0},nil,nil))
	testing.expect(t,Cardinal_Route(80,53,{0,0},{79,52},nil,nil))
}
@(test)
marker_and_directed_rail_rules :: proc(t:^testing.T) {
	r:=Default_Room()
	testing.expect(t,Check_Markers(&r,720,12).problem=="")
	r.cells[r.checkpoint+COLS]=.Crumble
	report:=Check_Markers(&r,720,12)
	testing.expect(t,report.problem!="" && report.marked[r.checkpoint] && report.marked[r.checkpoint+COLS])
	testing.expect(t,!Cable_Anchor_Allowed(&r,u8(r.spawn+1)))
	r.cable_rails[0]={1,2,0,0,110}
	r.cable_rails[1]={2,3,0,0,110}
	testing.expect(t,Cable_Cycle(&r)<0)
	r.cable_rails[2]={3,4,1,1,110}
	testing.expect(t,Cable_Cycle(&r)>=0 && Valid_Cable_Rail(r.cable_rails[2]))
	r.cable_rails[2].ticks=481
	testing.expect(t,!Valid_Cable_Rail(r.cable_rails[2]))
}
@(test)
v5_through_v8_gameplay_hash_goldens :: proc(t:^testing.T) {
	// Hashes from native daee21b-generated Workshop receipts, not recomputed expectations.
	dry:=Default_Room()
	testing.expect_value(t,Layout_Checksum(&dry),u64(0xf301cf3bf07219f6))
	wet:=dry
	testing.expect(t,Paint_Tide(&wet,2,COLS*6+5,COLS*6+7,0x25))
	testing.expect_value(t,Layout_Checksum(&wet),u64(0xc8db277b8ad9b2e8))
	beat:=dry
	testing.expect(t,Place_Beat(&beat,.Phase,COLS*6+7,1,true,120,17))
	testing.expect_value(t,Layout_Checksum(&beat),u64(0x96fde3470e732f9e))
	cable:=dry
	cable.cable_rails[0]={165,174,176,3,110}
	cable.cable_switch[2]=167
	cable.cable_echo[2]=162
	testing.expect_value(t,Layout_Checksum(&cable),u64(0xcf25e951185bee54))
	cable.cable_rails[0].ticks+=1
	testing.expect(t,Layout_Checksum(&cable)!=0xcf25e951185bee54)
}
@(test)
strict_wire_and_control_bounds :: proc(t:^testing.T) {
	valid:=transmute([]u8)string(`{"version":1,"cells":[],"spawn":1,"exit":2,"checkpoint":-1}`)
	testing.expect(t,Validate_Wire(valid))
	dup:=transmute([]u8)string(`{"version":1,"version":1,"cells":[],"spawn":1,"exit":2,"checkpoint":-1}`)
	testing.expect(t,!Validate_Wire(dup))
	deep:=transmute([]u8)string(`[[[[[0]]]]]`)
	testing.expect(t,!Bounded_JSON_Depth(deep))
	testing.expect(t,Valid_Input_Word(0x1a) && !Valid_Input_Word(3) && !Valid_Input_Word(0x40))
}
@(test)
mixed_action_overlap_uses_actual_rounded_reach :: proc(t:^testing.T) {
	a:=Action_Region{left=60,right=65,top=60,bottom=65}
	valve:=Action_Region{left=0,right=20,top=0,bottom=20,radius=48}
	// Bounding rectangles overlap, but the two actual 48 px reach regions do not.
	testing.expect(t,!Action_Regions_Overlap(a,valve))
	a.left=44
	testing.expect(t,Action_Regions_Overlap(a,valve))
	testing.expect(t,Action_Regions_Overlap(valve,a))
}

@(test)
trace_slots_are_bounded_and_canonical :: proc(t:^testing.T) {
	r:=Default_Room()
	before:=Layout_Checksum(&r)
	testing.expect(t,!Has_Trace(&r))
	testing.expect(t,!Put_Trace_Zone(&r,4,0,1,240))
	testing.expect(t,!Put_Trace_Zone(&r,0,0,1,241))
	testing.expect(t,!Put_Trace_Zone(&r,0,-1,1,240))
	testing.expect(t,Put_Trace_Zone(&r,2,COLS*8+6,COLS*5+4,240))
	channel:=r.trace_channels[2]
	testing.expect(t,Has_Trace(&r) && Layout_Checksum(&r)!=before)
	testing.expect_value(t,int(channel.zone.first),COLS*5+5)
	testing.expect_value(t,int(channel.zone.last),COLS*8+7)
	testing.expect(t,Valid_Trace_Channel(channel) && !Complete_Trace_Channel(channel))
	channel.button,channel.sensor,channel.gate=10,11,32
	testing.expect(t,Valid_Trace_Channel(channel) && Complete_Trace_Channel(channel))
	channel.gate_ticks=481
	testing.expect(t,!Valid_Trace_Channel(channel))
	channel.gate_ticks=0
	r.trace_channels[1],r.trace_channels[2]=channel,{}
	moved:=Layout_Checksum(&r)
	r.trace_channels[1].zone.record_ticks-=1
	testing.expect(t,Layout_Checksum(&r)!=moved)
	r.trace_channels={}
	testing.expect_value(t,Layout_Checksum(&r),before)
}

@(test)
mixed_trace_wire_preserves_independent_version_sections :: proc(t:^testing.T) {
	// A bounded partial channel is a valid wire/draft; Game decides playability.
	base:=`{"version":9,"cells":[],"devices":[],"spawn":162,"exit":177,"checkpoint":170,"switch_cell":-1,"gate_cell":-1,"trace_channels":[167,168,96,165,166,173,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]}`
	mixed:=`{"version":9,"mix":true,"cells":[],"devices":[],"spawn":162,"exit":177,"checkpoint":170,"switch_cell":-1,"gate_cell":-1,"trace_channels":[167,168,96,165,166,173,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]}`
	bad:=`{"version":8,"mix":true,"cells":[],"devices":[],"spawn":162,"exit":177,"checkpoint":170,"switch_cell":-1,"gate_cell":-1,"trace_channels":[167,168,96,165,166,173,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]}`
	old:=`{"version":8,"mix":true,"cells":[],"devices":[],"spawn":162,"exit":177,"checkpoint":170,"switch_cell":-1,"gate_cell":-1}`
	testing.expect(t,Validate_Wire(transmute([]u8)base))
	testing.expect(t,Validate_Wire(transmute([]u8)mixed))
	testing.expect(t,!Validate_Wire(transmute([]u8)bad))
	testing.expect(t,Validate_Wire(transmute([]u8)old))
}
