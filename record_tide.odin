package main

import "core:fmt"
import "core:hash"
import rl "vendor:raylib"

RT_TIDE_MAGIC :: u32(0x31545752) // RWT1
RT_TIDE_COUNT :: 7
RT_TIDE_REV :: u8(1)
RT_Tide_Proof :: struct {
	n:int,
	events:[WATER_EVENTS]Water_Event,
}

rt_tide_hash :: proc(id:int) -> u64 {
	h:=hash.fnv64a(#load("water.odin"),rec_sim_checksum())
	h=hash.fnv64a(#load("water_rooms.odin"),h)
	tag:=[2]u8{RT_TIDE_REV,u8(id)}
	return hash.fnv64a(tag[:],h)
}
rt_tide_scope :: proc(t:^RT_Tape) -> int { return 300+int(t.water_id) }
rt_tide_name :: proc(id:int) -> string { return fmt.tprintf("THUY TRIEU %d / %s",300+id,water_title(id)) }

rs_tide_dir :: proc(id:int,version:u64=0) -> string {
	if id<1 || id>RT_TIDE_COUNT { return "" }
	base:=rec_directory()
	defer delete(base)
	if base=="" { return "" }
	fp:=version if version!=0 else rt_tide_hash(id)
	// The archive, ghost and analytic records move together when the layout
	// or physics changes, never inheriting another generation's ranking.
	return fmt.aprintf("%s/tram-thuy-trieu/room-%d/layout-%016x",base,300+id,fp)
}

rt_tide_events :: proc(g:^Game,p:^RT_Tide_Proof) {
	p.n=0
	seq:=g.water.event_seq
	if seq<=0 { return }
	for i in max(1,seq-len(p.events)+1)..=seq {
		if e,ok:=water_event(g,i); ok && e.tick>0 && e.tick<=g.ticks {
			p.events[p.n]=e
			p.n+=1
		}
	}
}

rt_tide_finish_hash :: proc(g:^Game,seed:u64) -> u64 {
	b:[16]u8
	rt_u32(b[:],0,u32(g.water_id))
	rt_u32(b[:],4,u32(g.water.air))
	rt_u32(b[:],8,u32(g.water.event_seq))
	h:=hash.fnv64a(b[:12],seed)
	for d,i in g.water.depth {
		rt_u32(b[:],0,transmute(u32)d)
		rt_u32(b[:],4,transmute(u32)g.water.target[i])
		b[8]=u8(g.water.open[i])
		h=hash.fnv64a(b[:9],h)
	}
	p:RT_Tide_Proof
	rt_tide_events(g,&p)
	for e in p.events[:p.n] {
		rt_u32(b[:],0,u32(e.kind))
		rt_u32(b[:],4,u32(e.index))
		rt_u32(b[:],8,u32(e.value))
		rt_u32(b[:],12,u32(e.tick))
		h=hash.fnv64a(b[:],h)
	}
	return h
}

rt_tide_caption :: proc(e:Water_Event,buf:[]byte) -> string {
	t:=f32(e.tick)*STEP
	switch e.kind {
	case .Valve:
		return fmt.bprintf(buf,"%.2f S / VALVE %02d / WATER TARGET %s",t,e.index+1,"CHANGED" if e.value==1 else "RESET")
	case .Float:
		return fmt.bprintf(buf,"%.2f S / FLOATING ECHO %d / BASIN %02d",t,e.value,e.index+1)
	case .Drown:
		return fmt.bprintf(buf,"%.2f S / AIR DEPLETED / BASIN %02d",t,e.index+1)
	}
	return ""
}

rt_tide_color :: proc(e:Water_Event) -> rl.Color {
	return GOLD if e.kind==.Valve else LIGHT if e.kind==.Float else HOT
}

rn_tide_panel :: proc(r:^Run_Recorder) {
	rn_panel(650,123,581,255,"THUY TRIEU / WATER MILESTONES")
	p:=&r.tide_proof
	if p.n==0 { label("NO WATER MILESTONE IN THIS RUN",670,181,1.65,LIGHT) }
	buf:[108]byte
	for e,i in p.events[:min(p.n,6)] {
		label(rt_tide_caption(e,buf[:]),670,175+f32(i*26),1.6,rt_tide_color(e))
	}
	if p.n>6 { label("MORE MARKERS IN THE REPLAY TIMELINE",670,338,1.4,LIGHT) }
	else { label("RECORDED AT EXACT ACTIVE SIMULATION TICKS",670,338,1.37,LIGHT) }
}
