package game

import rp "../replay"

import "core:fmt"
import "core:hash"
import rl "vendor:raylib"

RT_CABLE_MAGIC :: rp.MAGIC_CABLE
RT_CABLE_REV :: u8(1)
RT_CABLE_COUNT :: 7
RL_META :: rp.NATIVE_META
RL_Proof :: struct {
	n:int,
	events:[CABLE_EVENTS]Cable_Event,
}

cable_code_hash :: proc(seed:u64) -> u64 {
	h:=engine_source_fingerprint(#load("cable.odin"),seed)
	h=engine_source_fingerprint(#load("cable_rewind.odin"),h)
	return engine_source_fingerprint(#load("cable_launch.odin"),h)
}

rt_cable_hash :: proc(id:int) -> u64 {
	tag:=[2]u8{RT_CABLE_REV,u8(id)}
	return hash.fnv64a(tag[:],replay_identity(.Cable))
}

rt_cable_scope :: proc(t:^RT_Tape) -> int { return 500+int(t.cable_id) }
rt_cable_name :: proc(id:int) -> string { return fmt.tprintf("GA CAP %d / %s",500+id,cable_title(id)) }

rs_cable_dir :: proc(id:int,version:u64=0) -> string {
	if id<1 || id>RT_CABLE_COUNT { return "" }
	root:=rec_directory()
	defer delete(root)
	base:=pk_child(root,"ga-cap")
	defer delete(base)
	room:=pk_child(base,fmt.tprintf("room-%d",500+id))
	defer delete(room)
	fp:=version if version!=0 else rt_cable_hash(id)
	return pk_child(room,fmt.tprintf("layout-%016x",fp))
}

// Separately bind the collision geometry around the rails, including the
// exit and initial player position. This is independent of raw structs.
rl_room_hash :: proc(g:^Game) -> u64 {
	l:=&g.level
	tag:="Rewind cable room/v1"
	h:=hash.fnv64a(transmute([]byte)tag)
	h=rch_scalar(h,u32(l.count))
	h=rch_scalar(h,u32(l.high_ferry))
	for f in ([3]f32{l.width,l.portal.x,l.portal.y}) { h=rr_f32(h,f) }
	h=rr_rect(h,g.hero.body)
	for t in l.tiles[:l.count] {
		h=rr_rect(h,t.box)
		for f in ([3]f32{t.base,t.travel,t.spikes}) { h=rr_f32(h,f) }
		h=rch_scalar(h,u32(t.flag))
	}
	return h
}

rl_initial_meta :: proc(g:^Game) -> (m:[RL_META]byte) {
	rt_u64(m[:],0,cable_layout_hash(&g.cable.layout))
	rt_u64(m[:],8,rl_room_hash(g))
	m[16],m[17]=u8(g.cable_id),RT_CABLE_REV
	rt_u32(m[:],20,120)
	return
}

rl_meta_shape :: proc(m:[]byte,id,frames:int) -> bool {
	if len(m)!=RL_META || id<1 || id>RT_CABLE_COUNT || frames<1 || frames>RT_LIMIT ||
	   rt_get64(m,0)==0 || rt_get64(m,8)==0 || int(m[16])!=id || m[17]!=RT_CABLE_REV ||
	   m[18]!=0 || m[19]!=0 || rt_get32(m,20)!=120 || rt_get64(m,24)!=0 ||
	   rt_get32(m,40)>u32(frames*16) || rt_get32(m,44)!=0 ||
	   rt_get64(m,48)!=0 || rt_get64(m,56)!=0 { return false }
	return rt_get32(m,40)==0 || rt_get64(m,32)!=0
}

rl_initial_matches :: proc(g:^Game,claimed:^[RL_META]byte) -> bool {
	m:=rl_initial_meta(g)
	for b,i in m[:32] { if b!=claimed[i] { return false } }
	return true
}

rl_layout_matches :: proc(id:int,claimed:^[RL_META]byte) -> bool {
	if id<1 || id>RT_CABLE_COUNT { return false }
	fresh:=new(Game)
	defer free(fresh)
	launch_cable(fresh,id,false)
	return fresh.cable_id==id && fresh.rec==nil && rl_initial_matches(fresh,claimed)
}

rl_finish_meta :: proc(t:^RT_Tape,g:^Game) {
	rt_u64(t.cable_meta[:],32,g.cable.event_digest)
	rt_u32(t.cable_meta[:],40,u32(g.cable.event_seq))
}
rl_final_matches :: proc(t:^RT_Tape,g:^Game) -> bool {
	return t.cable_id==u8(g.cable_id) &&
		rt_get64(t.cable_meta[:],32)==g.cable.event_digest &&
		rt_get32(t.cable_meta[:],40)==u32(g.cable.event_seq)
}

rl_events :: proc(g:^Game,p:^RL_Proof) {
	p.n=0
	latest:=g.cable.event_seq
	if latest<=0 { return }
	for seq in max(1,latest-len(p.events)+1)..=latest {
		if e,ok:=cable_event(g,seq); ok && e.tick>0 && e.tick<=g.ticks {
			p.events[p.n]=e
			p.n+=1
		}
	}
}

rt_cable_finish_hash :: proc(g:^Game,seed:u64) -> u64 {
	c:=&g.cable
	b:[36]byte
	rt_u32(b[:],0,u32(g.cable_id))
	rt_u32(b[:],4,u32(c.event_seq))
	rt_u64(b[:],8,c.event_digest)
	rt_u32(b[:],16,u32(c.trip.rail))
	rt_u32(b[:],20,u32(c.trip.progress))
	b[24],b[25]=u8(c.trip.alternate),u8(c.trip.active)
	for m,i in c.manual { b[26+i]=u8(m) }
	for m,i in c.held { b[30+i]=u8(m) }
	return hash.fnv64a(b[:34],seed)
}

rl_caption :: proc(e:Cable_Event,buf:[]byte) -> string {
	id:=e.index+1
	path:="MAIN" if e.value==0 else "ALT"
	switch e.kind {
	case .Attach: return fmt.bprintf(buf,"T%d / ATTACH / RAIL %02d",e.tick,id)
	case .Branch: return fmt.bprintf(buf,"T%d / BRANCH %s / RAIL %02d",e.tick,path,id)
	case .Release: return fmt.bprintf(buf,"T%d / RELEASE / RAIL %02d",e.tick,id)
	case .Switch: return fmt.bprintf(buf,"T%d / SWITCH %02d / GROUP %02d",e.tick,id,e.value+1)
	case .Hold_On: return fmt.bprintf(buf,"T%d / ECHO SELECTOR HELD / GROUP %02d",e.tick,id)
	case .Hold_Off: return fmt.bprintf(buf,"T%d / ECHO SELECTOR RELEASED / GROUP %02d",e.tick,id)
	case .Blocked: return fmt.bprintf(buf,"T%d / TRIP BLOCKED / RAIL %02d",e.tick,id)
	case .Finish: return fmt.bprintf(buf,"T%d / TRIP END / RAIL %02d",e.tick,id)
	}
	return ""
}

rl_color :: proc(e:Cable_Event) -> rl.Color {
	if e.kind==.Branch || e.kind==.Switch { return GOLD }
	if e.kind==.Attach { return TEAL }
	return LIGHT
}

rn_cable_panel :: proc(r:^Run_Recorder) {
	rn_panel(650,123,581,255,"GA CAP / NATIVE TRIP MILESTONES")
	p:=&r.cable_proof
	if p.n==0 { label("NO CABLE MILESTONE IN THIS RUN",670,181,1.6,LIGHT) }
	buf:[104]byte
	start:=max(0,p.n-6)
	for e,i in p.events[start:p.n] {
		label(rl_caption(e,buf[:]),670,175+f32(i*26),1.6,rl_color(e))
	}
	label("T: ACTIVE TICK / LAST 64 REAL CHANGES",670,338,1.37,LIGHT)
}
