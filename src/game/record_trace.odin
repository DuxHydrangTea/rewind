package game

import rp "../replay"
import "core:fmt"
import "core:hash"
import rl "vendor:raylib"

RT_TRACE_MAGIC :: rp.MAGIC_TRACE
RT_TRACE_REV :: u8(1)
RT_TRACE_COUNT :: 7
RD_META :: rp.NATIVE_META
RD_Proof :: struct {
	n:int,
	events:[TRACE_EVENTS]Trace_Event,
}

rt_trace_hash :: proc(id:int) -> u64 {
	h:=trace_code_hash(rec_sim_checksum())
	h=engine_source_fingerprint(#load("trace_rooms.odin"),h)
	tag:=[2]u8{RT_TRACE_REV,u8(id)}
	return hash.fnv64a(tag[:],h)
}
rt_trace_scope :: proc(t:^RT_Tape) -> int { return 600+int(t.trace_id) }
rt_trace_name :: proc(id:int) -> string {
	return fmt.tprintf("%s %d / %s",ui_words("AFTERIMAGE","Dấu Vọng"),600+id,ui_words(trace_title(id),trace_title_vi(id)))
}

rs_trace_dir :: proc(id:int,version:u64=0) -> string {
	if id<1 || id>RT_TRACE_COUNT { return "" }
	root:=rec_directory()
	defer delete(root)
	base:=pk_child(root,"dau-vong")
	defer delete(base)
	room:=pk_child(base,fmt.tprintf("room-%d",600+id))
	defer delete(room)
	fp:=version if version!=0 else rt_trace_hash(id)
	return pk_child(room,fmt.tprintf("layout-%016x",fp))
}

rd_initial_meta :: proc(g:^Game) -> (m:[RD_META]byte) {
	rt_u64(m[:],0,trace_layout_hash(&g.trace.layout))
	// Same canonical terrain/portal/start geometry digest used for rails;
	// the separate optical-layout lane binds zones, plates, gates/channels.
	rt_u64(m[:],8,rl_room_hash(g))
	m[16],m[17],m[18],m[19]=u8(g.trace_id),RT_TRACE_REV,u8(len(g.trace.tracks)),TRACE_EVENTS
	rt_u32(m[:],20,120)
	return
}

rd_meta_shape :: proc(m:[]byte,id,frames:int) -> bool {
	if len(m)!=RD_META || id<1 || id>RT_TRACE_COUNT || frames<1 || frames>RT_LIMIT { return false }
	if rt_get64(m,0)==0 || rt_get64(m,8)==0 || int(m[16])!=id || m[17]!=RT_TRACE_REV ||
	   m[18]!=4 || m[19]!=TRACE_EVENTS || rt_get32(m,20)!=120 || rt_get64(m,24)!=0 ||
	   rt_get32(m,40)>u32(frames*32) || rt_get32(m,44)!=0 ||
	   rt_get64(m,48)==0 || rt_get64(m,56)!=0 { return false }
	return (rt_get32(m,40)==0)==(rt_get64(m,32)==0)
}

rd_initial_matches :: proc(g:^Game,claimed:^[RD_META]byte) -> bool {
	m:=rd_initial_meta(g)
	for v,i in m[:32] { if v!=claimed[i] { return false } }
	return true
}

rd_layout_matches :: proc(id:int,claimed:^[RD_META]byte) -> bool {
	if id<1 || id>RT_TRACE_COUNT { return false }
	g:=new(Game)
	defer free(g)
	launch_trace(g,id,false)
	return g.trace_id==id && g.rec==nil && rd_initial_matches(g,claimed)
}

// Hash only native optical/gate state, not padding, visual ribbons, trails
// or camera. Each valid stored pose is included even if no longer playing.
rd_optical_hash :: proc(g:^Game) -> u64 {
	s:=&g.trace
	h:=hash.fnv64a(transmute([]byte)string("RWD1 optical state/v1"))
	for &t in s.tracks {
		h=rch_scalar(h,u32(t.state))
		h=rch_scalar(h,u32(t.count))
		h=rch_scalar(h,u32(t.cursor))
		h=rch_scalar(h,u32(t.seen))
		for pose in t.samples[:clamp(t.count,0,len(t.samples))] {
			h=rr_f32(rr_f32(h,pose.pos.x),pose.pos.y)
			h=rch_scalar(h,u32(pose.face))
		}
	}
	for on,i in s.open {
		h=rch_scalar(h,u32(on) | u32(s.held[i])<<1 | u32(s.latched[i])<<2)
		h=rch_scalar(h,u32(s.until[i]))
		h=rch_scalar(h,u32(s.sensor_hits[i]))
	}
	return h
}

rd_finish_meta :: proc(t:^RT_Tape,g:^Game) {
	rt_u64(t.trace_meta[:],32,g.trace.digest)
	rt_u32(t.trace_meta[:],40,u32(g.trace.event_seq))
	rt_u64(t.trace_meta[:],48,rd_optical_hash(g))
}
rd_final_matches :: proc(t:^RT_Tape,g:^Game) -> bool {
	return t.trace_id==u8(g.trace_id) && rt_get64(t.trace_meta[:],32)==g.trace.digest &&
		rt_get32(t.trace_meta[:],40)==u32(g.trace.event_seq) &&
		rt_get64(t.trace_meta[:],48)==rd_optical_hash(g)
}
rd_finish_hash :: proc(g:^Game,seed:u64) -> u64 {
	b:[24]byte
	rt_u32(b[:],0,u32(g.trace_id))
	rt_u32(b[:],4,u32(g.trace.event_seq))
	rt_u64(b[:],8,g.trace.digest)
	rt_u64(b[:],16,rd_optical_hash(g))
	return hash.fnv64a(b[:],seed)
}
rd_events :: proc(g:^Game,p:^RD_Proof) {
	p.n=0
	last:=g.trace.event_seq
	if last<=0 { return }
	for seq in max(1,last-len(p.events)+1)..=last {
		if e,ok:=trace_event(g,seq); ok && e.tick>0 && e.tick<=g.ticks {
			p.events[p.n]=e
			p.n+=1
		}
	}
}

rd_color :: proc(e:Trace_Event) -> rl.Color {
	switch e.kind {
	case .Capture: return TEAL
	case .Activate: return rl.Color{211,158,251,255}
	case .Sense: return GOLD
	case .Gate_Open,.Gate_Close,.Expire,.Busy: return LIGHT
	}
	return LIGHT
}

rd_caption :: proc(e:Trace_Event,buf:[]byte) -> string {
	ch:=rune('A')+rune(clamp(e.channel,0,3))
	switch e.kind {
	case .Capture:
		return fmt.bprintf(buf,ui_words("T%d / Created %c / %d poses","T%d / Tạo dấu %c / %d tư thế"),e.tick,ch,e.value)
	case .Activate:
		return fmt.bprintf(buf,ui_words("T%d / Playback %c","T%d / Phát dấu %c"),e.tick,ch)
	case .Sense:
		return fmt.bprintf(buf,ui_words("T%d / Track %c / Sensor %02d","T%d / Dấu %c / Cảm biến %02d"),e.tick,ch,e.index+1)
	case .Gate_Open:
		return fmt.bprintf(buf,ui_words("T%d / Optical gate %02d opened","T%d / Cửa quang %02d mở"),e.tick,e.index+1)
	case .Gate_Close:
		return fmt.bprintf(buf,ui_words("T%d / Optical gate %02d closed","T%d / Cửa quang %02d đóng"),e.tick,e.index+1)
	case .Expire:
		return fmt.bprintf(buf,ui_words("T%d / Track %c ended","T%d / Dấu %c kết thúc"),e.tick,ch)
	case .Busy:
		return fmt.bprintf(buf,ui_words("T%d / Track %c already playing","T%d / Dấu %c đang phát"),e.tick,ch)
	}
	return ""
}
rn_trace_panel :: proc(r:^Run_Recorder) {
	rn_panel(650,123,581,255,"")
	ui_label("Optical milestones","Mốc Dấu Vọng",670,143,1.74,TEAL)
	p:=&r.trace_proof
	if p.n==0 {
		ui_label("No afterimage milestone","Chưa có mốc Dấu Vọng",670,181,1.6,LIGHT)
		return
	}
	buf:[120]byte
	for e,i in p.events[max(0,p.n-6):p.n] {
		line:=rd_caption(e,buf[:])
		ui_label(line,line,670,175+f32(i*26),1.6,rd_color(e))
	}
	ui_label("T: Active tick / Last 64 events","T: Nhịp đang chơi / 64 mốc gần nhất",670,338,1.4,LIGHT)
}
