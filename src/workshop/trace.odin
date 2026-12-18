package workshop

TRACE_CHANNEL_CAP :: 4
TRACE_ZONE_W :: 8
TRACE_ZONE_H :: 5
TRACE_RECORD_MIN :: 24
TRACE_RECORD_MAX :: 240
TRACE_GATE_MAX :: 480
TRACE_FIELDS :: 7
TRACE_WIRE_FIELDS :: TRACE_CHANNEL_CAP*TRACE_FIELDS

// A stable authored slot is its channel; zero cells mean absent. A zero
// timer on a nonzero gate is a latch, not a zero-tick timed gate.
Trace_Zone :: struct {first,last:u8,record_ticks:u16}
Trace_Channel :: struct {zone:Trace_Zone,button,sensor,gate:u8,gate_ticks:u16}
Has_Trace :: proc(r:^Room) -> bool { return r.trace_channels!=([TRACE_CHANNEL_CAP]Trace_Channel{}) }

Valid_Trace_Zone :: proc(z:Trace_Zone) -> bool {
	if z.first==0 || z.last==0 { return z==(Trace_Zone{}) }
	a,b:=int(z.first)-1,int(z.last)-1
	if !Valid_Cell(a) || !Valid_Cell(b) || z.record_ticks<TRACE_RECORD_MIN || z.record_ticks>TRACE_RECORD_MAX { return false }
	w,h:=b%COLS-a%COLS+1,b/COLS-a/COLS+1
	return w>=1 && w<=TRACE_ZONE_W && h>=1 && h<=TRACE_ZONE_H
}
Valid_Trace_Channel :: proc(c:Trace_Channel) -> bool {
	return Valid_Trace_Zone(c.zone) && (c.button==0 || Valid_Cell(int(c.button)-1)) &&
		(c.sensor==0 || Valid_Cell(int(c.sensor)-1)) &&
		((c.gate==0 && c.gate_ticks==0) || (Valid_Cell(int(c.gate)-1) && c.gate>COLS && c.gate_ticks<=TRACE_GATE_MAX))
}
Complete_Trace_Channel :: proc(c:Trace_Channel) -> bool {
	return c.zone.first!=0 && c.button!=0 && c.sensor!=0 && c.gate!=0
}
Put_Trace_Zone :: proc(r:^Room,id,a,b,ticks:int) -> bool {
	if id<0 || id>=TRACE_CHANNEL_CAP || ticks<TRACE_RECORD_MIN || ticks>TRACE_RECORD_MAX { return false }
	s:=Select_Rect(a,b)
	if s.w<1 || s.w>TRACE_ZONE_W || s.h<1 || s.h>TRACE_ZONE_H { return false }
	r.trace_channels[id].zone={u8(s.y*COLS+s.x+1),u8((s.y+s.h-1)*COLS+s.x+s.w),u16(ticks)}
	return true
}

Trace_Zone_Contains :: proc(z:Trace_Zone,cell:int) -> bool {
	if z.first==0 || !Valid_Cell(cell) { return false }
	a,b:=int(z.first)-1,int(z.last)-1
	return a/COLS<=cell/COLS && cell/COLS<=b/COLS && a%COLS<=cell%COLS && cell%COLS<=b%COLS
}

Trace_Fields :: proc(c:Trace_Channel) -> [TRACE_FIELDS]int {
	return {int(c.zone.first),int(c.zone.last),int(c.zone.record_ticks),int(c.button),int(c.sensor),int(c.gate),int(c.gate_ticks)}
}
Read_Trace_Fields :: proc(v:[]int) -> (c:Trace_Channel,ok:bool) {
	if len(v)!=TRACE_FIELDS { return }
	for bit,i in v {
		bound:=TRACE_RECORD_MAX if i==2 else TRACE_GATE_MAX if i==TRACE_FIELDS-1 else CELL_COUNT
		if bit<0 || bit>bound { return }
	}
	c={{u8(v[0]),u8(v[1]),u16(v[2])},u8(v[3]),u8(v[4]),u8(v[5]),u16(v[6])}
	ok=Valid_Trace_Channel(c)
	return
}
