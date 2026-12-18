package main

import "core:fmt"
import "core:hash"
import rl "vendor:raylib"

RT_RHYTHM_MAGIC :: u32(0x31525752) // RWR1
RT_RHYTHM_COUNT :: 7
RT_RHYTHM_REV :: u8(1)
RR_META :: 64
RR_BRAKE_CAP :: 16
RR_PHASE_CAP :: 48
RR_Proof :: struct {
	seen,brake_total,phase_total:int,
	brakes:[RR_BRAKE_CAP]Rhythm_Event,
	phases:[RR_PHASE_CAP]Rhythm_Event,
}

rt_rhythm_hash :: proc(id:int) -> u64 {
	h:=hash.fnv64a(#load("rhythm.odin"),rec_sim_checksum())
	h=hash.fnv64a(#load("rhythm_rooms.odin"),h)
	tag:=[2]u8{RT_RHYTHM_REV,u8(id)}
	return hash.fnv64a(tag[:],h)
}

rt_rhythm_version_ok :: proc(id:int,v:u64) -> bool {
	tag:=[2]u8{RT_RHYTHM_REV,u8(id)}
	return v==rt_rhythm_hash(id) || v==hash.fnv64a(tag[:],RT_LAN10_RHYTHM_SEED)
}

rt_rhythm_scope :: proc(t:^RT_Tape) -> int { return 400+int(t.rhythm_id) }
rt_rhythm_name :: proc(id:int) -> string { return fmt.tprintf("DAI NHIP %d / %s",400+id,rhythm_title(id)) }

rs_rhythm_dir :: proc(id:int,version:u64=0) -> string {
	if id<1 || id>RT_RHYTHM_COUNT { return "" }
	root:=rec_directory()
	defer delete(root)
	base:=pk_child(root,"dai-nhip")
	defer delete(base)
	room:=pk_child(base,fmt.tprintf("room-%d",400+id))
	defer delete(room)
	fp:=version if version!=0 else rt_rhythm_hash(id)
	return pk_child(room,fmt.tprintf("layout-%016x",fp))
}

rr_f32 :: proc(h:u64,n:f32) -> u64 { return rch_scalar(h,transmute(u32)n) }
rr_rect :: proc(seed:u64,b:Rect) -> u64 {
	h:=rr_f32(seed,b.x)
	h=rr_f32(h,b.y)
	h=rr_f32(h,b.width)
	return rr_f32(h,b.height)
}

// Canonical initial room geometry alongside device geometry and schedules.
// No raw Odin struct padding or runtime values enter the room identity.
rr_layout_hash :: proc(g:^Game) -> u64 {
	r:=&g.rhythm.layout
	l:=&g.level
	domain:="Rewind rhythm room/v1"
	h:=hash.fnv64a(transmute([]byte)domain)
	h=rr_f32(h,l.width)
	h=rr_f32(h,l.portal.x)
	h=rr_f32(h,l.portal.y)
	h=rr_rect(h,g.hero.body)
	for count in ([6]int{l.count,r.group_count,r.shutter_count,r.platform_count,r.brake_count,r.switch_count}) {
		h=rch_scalar(h,u32(count))
	}
	for t in l.tiles[:l.count] {
		h=rr_rect(h,t.box)
		for f in ([3]f32{t.base,t.travel,t.spikes}) { h=rr_f32(h,f) }
		h=rch_scalar(h,u32(t.flag))
	}
	for q in r.groups[:r.group_count] {
		h=rch_scalar(h,u32(q.period))
		h=rch_scalar(h,u32(q.offset))
	}
	for list in ([2][]Rhythm_Block{r.shutters[:r.shutter_count],r.platforms[:r.platform_count]}) {
		for q in list {
			h=rr_rect(h,q.box)
			h=rch_scalar(h,u32(q.group))
			h=rch_scalar(h,u32(q.from))
			h=rch_scalar(h,u32(q.ticks))
		}
	}
	for list in ([2][]Rhythm_Link{r.brakes[:r.brake_count],r.switches[:r.switch_count]}) {
		for q in list {
			h=rr_rect(h,q.box)
			h=rch_scalar(h,u32(q.group))
		}
	}
	return h
}

rr_meta :: proc(g:^Game) -> (out:[RR_META]byte) {
	r:=&g.rhythm.layout
	rt_u64(out[:],0,rr_layout_hash(g))
	// Not just a version hash: each starting period and offset is visible in
	// the wire snapshot, while all duty windows are bound in the room digest.
	out[16],out[17],out[18],out[19],out[20]=u8(r.group_count),u8(r.shutter_count),
		u8(r.platform_count),u8(r.brake_count),u8(r.switch_count)
	out[21]=RT_RHYTHM_REV
	rt_u32(out[:],56,120)
	for q,i in r.groups[:r.group_count] {
		rt_u32(out[:],24+i*8,u32(q.period))
		rt_u32(out[:],28+i*8,u32(q.offset))
	}
	return
}

rr_meta_shape :: proc(m:[]byte) -> bool {
	if len(m)!=RR_META || rt_get64(m,0)==0 || rt_get64(m,8)!=0 ||
	   m[16]<1 || m[16]>4 || m[17]>6 || m[18]>6 || m[19]>4 || m[20]>4 ||
	   m[21]!=RT_RHYTHM_REV || m[22]!=0 || m[23]!=0 ||
	   rt_get32(m,56)!=120 || rt_get32(m,60)!=0 { return false }
	for i in 0..<4 {
		period,offset:=rt_get32(m,24+i*8),rt_get32(m,28+i*8)
		if i<int(m[16]) {
			if period<2 || period>RT_LIMIT || offset>=period { return false }
		} else if period!=0 || offset!=0 { return false }
	}
	return true
}

rr_layout_matches :: proc(id:int,claimed:^[RR_META]byte) -> bool {
	if id<1 || id>RT_RHYTHM_COUNT { return false }
	g:=new(Game)
	defer free(g)
	launch_rhythm(g,id,false)
	return g.rhythm_id==id && g.rec==nil && rr_meta(g)==claimed^
}

rr_brake :: proc(e:Rhythm_Event) -> bool { return e.kind==.Brake_On || e.kind==.Brake_Off }

// Called per active input. Archive/verification never derives a marker from
// the ideal clock: it reads only what the actual collision/device step emitted.
// Frequent phase changes get a different quota from actual echo brake changes.
rr_capture :: proc(p:^RR_Proof,g:^Game) {
	if g.rhythm.event_seq<=p.seen { return }
	latest:=g.rhythm.event_seq
	for i in max(p.seen+1,latest-RHYTHM_EVENTS+1)..=latest {
		e,ok:=rhythm_event(g,i)
		if !ok || e.tick<=0 || e.tick>g.ticks { continue }
		if rr_brake(e) {
			p.brakes[p.brake_total%RR_BRAKE_CAP]=e
			p.brake_total+=1
		} else {
			p.phases[p.phase_total%RR_PHASE_CAP]=e
			p.phase_total+=1
		}
	}
	p.seen=latest
}

rt_rhythm_finish_hash :: proc(g:^Game,seed:u64) -> u64 {
	r:=&g.rhythm
	b:[16]byte
	rt_u32(b[:],0,u32(g.rhythm_id))
	rt_u32(b[:],4,u32(r.event_seq))
	h:=hash.fnv64a(b[:8],seed)
	for c,i in r.clock {
		rt_u32(b[:],0,u32(c))
		b[4],b[5]=u8(r.flipped[i]),u8(r.braked[i])
		h=hash.fnv64a(b[:6],h)
	}
	for live,i in r.shutter_live {
		b[0],b[1]=u8(live),u8(r.shutter_held[i])
		h=hash.fnv64a(b[:2],h)
	}
	for live in r.platform_live {
		b[0]=u8(live)
		h=hash.fnv64a(b[:1],h)
	}
	if r.event_seq>0 {
		for i in max(1,r.event_seq-RHYTHM_EVENTS+1)..=r.event_seq {
			if e,ok:=rhythm_event(g,i); ok {
				rt_u32(b[:],0,u32(e.kind))
				rt_u32(b[:],4,u32(e.index))
				rt_u32(b[:],8,u32(e.value))
				rt_u32(b[:],12,u32(e.tick))
				h=hash.fnv64a(b[:],h)
			}
		}
	}
	return h
}

rr_caption :: proc(e:Rhythm_Event,buf:[]byte) -> string {
	s:=e.tick
	switch e.kind {
	case .Shutter_On, .Shutter_Off:
		return fmt.bprintf(buf,"T%d / GATE %02d %s / GROUP %02d",s,e.index+1,
			"CLOSED" if e.kind==.Shutter_On else "OPEN",e.value+1)
	case .Shutter_Hold:
		return fmt.bprintf(buf,"T%d / GATE %02d HELD OPEN / GROUP %02d",s,e.index+1,e.value+1)
	case .Brake_On, .Brake_Off:
		return fmt.bprintf(buf,"T%d / ECHO BRAKE %s / GROUP %02d",s,
			"HELD" if e.kind==.Brake_On else "RELEASED",e.index+1)
	case .Switch:
		return fmt.bprintf(buf,"T%d / PHASE SWITCH %02d / GROUP %02d",s,e.index+1,e.value+1)
	case .Platform_On, .Platform_Off:
		return fmt.bprintf(buf,"T%d / STEP %02d %s / GROUP %02d",s,e.index+1,
			"ACTIVE" if e.kind==.Platform_On else "RESET",e.value+1)
	}
	return ""
}

rr_color :: proc(e:Rhythm_Event) -> rl.Color { return LIGHT if rr_brake(e) else GOLD }

rn_rhythm_panel :: proc(r:^Run_Recorder) {
	rn_panel(650,123,581,255,"DAI NHIP / PHASE AND BRAKE MILESTONES")
	p:=&r.rhythm_proof
	if p.seen==0 { label("NO DEVICE MILESTONE IN THIS RUN",670,181,1.6,LIGHT) }
	buf:[102]byte
	row:=0
	for k in max(0,p.brake_total-3)..<p.brake_total {
		e:=p.brakes[k%RR_BRAKE_CAP]
		label(rr_caption(e,buf[:]),670,175+f32(row*26),1.56,rr_color(e))
		row+=1
	}
	for k in max(0,p.phase_total-(6-row))..<p.phase_total {
		e:=p.phases[k%RR_PHASE_CAP]
		label(rr_caption(e,buf[:]),670,175+f32(row*26),1.56,rr_color(e))
		row+=1
	}
	label("TIMELINE KEEPS UP TO 48 PHASE + 16 BRAKE CHANGES",670,338,1.3,LIGHT)
}
