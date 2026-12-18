package game

import "core:fmt"
import "core:hash"

// One ordered native stream. Ids are packed-room-local and tagged by family:
// rail 1, valve 1 and rhythm group 1 are intentionally distinct.
PK_MIXED_CAP :: 96
PK_Mixed_Family :: enum u8 {Wind=1, Water, Rhythm, Cable, Arbitration, Optical}
PK_Mixed_Event :: struct {
	family:PK_Mixed_Family,
	kind,index:i16,
	value,tick:i32,
	channel:i8, // only the Optical family carries a channel
}
PK_Mixed_Trace :: struct {
	events:[PK_MIXED_CAP]PK_Mixed_Event,
	total:int,
	digest:u64,
}

pk_mixed_room :: proc(l:^Pack_Layout,index:int) -> bool {
	return pk_identity_ok(l,index) && l.rooms[index].board.mix
}

// Separate identity for the new explicitly opted-in physics. The RPR1
// framing remains the same; historical ordinary-pack versions stay exact.
pk_mixed_engine_raw :: proc() -> u64 {
	h:=hash.fnv64a(transmute([]byte)string("RPR1 mixed ordered trace/v1"),pk_engine())
	h=engine_source_fingerprint(#load("mixed.odin"),h)
	h=engine_source_fingerprint(#load("game.odin"),h)
	h=engine_source_fingerprint(#load("devices.odin"),h)
	h=engine_source_fingerprint(#load("water.odin"),h)
	h=engine_source_fingerprint(#load("rhythm.odin"),h)
	h=engine_source_fingerprint(#load("cable.odin"),h)
	h=engine_source_fingerprint(#load("editor_checks.odin"),h)
	h=engine_source_fingerprint(#load("../workshop/mixed.odin"),h)
	return engine_source_fingerprint(#load("../workshop/wire.odin"),h)
}

pk_mixed_engine :: proc() -> u64 {
	raw:=pk_mixed_engine_raw()
	if raw==R21_MIXED_IDENTITY[0] { return R21_MIXED_IDENTITY[1] }
	if raw==R20_MIXED_IDENTITY[0] { return R20_MIXED_IDENTITY[1] }
	if raw==TRACE_MIXED_IDENTITY[0] { return TRACE_MIXED_IDENTITY[1] }
	return R17_MIXED_IDENTITY[1] if raw==R17_MIXED_IDENTITY[0] else raw
}

pk_optical_room :: proc(l:^Pack_Layout,index:int) -> bool {
	return pk_mixed_room(l,index) && editor_trace_present(&l.rooms[index].board)
}

// Raw composition for the optical Pack engine. A fully proven, exact
// old-scope equivalence may be attested separately, never via broad fallbacks.
pk_optical_engine_raw :: proc() -> u64 {
	h:=hash.fnv64a(transmute([]byte)string("RPR1 optical Pack ordered proof/v2"),pk_mixed_engine_raw())
	core:=raw_replay_identity(.Campaign)
	h=trace_word(trace_word(h,u32(core)),u32(core>>32))
	h=engine_source_fingerprint(#load("pack.odin"),h)
	h=engine_source_fingerprint(#load("pack_file.odin"),h)
	h=engine_source_fingerprint(#load("../workshop/trace.odin"),h)
	return trace_code_hash(h)
}

pk_optical_engine :: proc() -> u64 {
	raw:=pk_optical_engine_raw()
	if raw==R21_OPTICAL_IDENTITY[0] { return R21_OPTICAL_IDENTITY[1] }
	return R20_OPTICAL_IDENTITY[1] if raw==R20_OPTICAL_IDENTITY[0] else raw
}

pk_engine_for :: proc(l:^Pack_Layout,index:int) -> u64 {
	if pk_optical_room(l,index) { return pk_optical_engine() }
	return pk_mixed_engine() if pk_mixed_room(l,index) else pk_engine()
}

pk_version_for :: proc(l:^Pack_Layout,index:int,v:u64) -> bool {
	if pk_optical_room(l,index) { return v==pk_optical_engine() }
	return v==pk_mixed_engine() if pk_mixed_room(l,index) else pk_version_ok(v)
}

pk_mixed_landmark :: proc(e:PK_Mixed_Event,phase:bool) -> bool {
	// Preserve the exact V8 trace. In optical rooms actual shutter/bridge
	// transitions matter, too: they can coincide with an optical opening.
	if e.family!=.Rhythm || phase { return true }
	k:=Rhythm_Event_Kind(e.kind)
	return k==.Brake_On || k==.Brake_Off || k==.Switch || k==.Shutter_Hold
}

pk_mixed_append :: proc(q:^PK_Mixed_Trace,e:PK_Mixed_Event,phase:=false) {
	if !pk_mixed_landmark(e,phase) { return }
	b:[24]byte
	rt_u32(b[:],0,u32(e.family))
	rt_u32(b[:],4,u32(e.kind))
	rt_u32(b[:],8,u32(e.index))
	rt_u32(b[:],12,u32(e.value))
	rt_u32(b[:],16,u32(e.tick))
	n:=20
	if e.family==.Optical {
		rt_u32(b[:],20,u32(e.channel))
		n=24
	}
	if q.total==0 { q.digest=hash.fnv64a(b[:n]) }
	else { q.digest=hash.fnv64a(b[:n],q.digest) }
	q.events[q.total%PK_MIXED_CAP]=e
	q.total+=1
}

pk_mixed_emit :: proc(g:^Game,family:PK_Mixed_Family,kind,index,value:int) {
	if g.pack==nil || !g.mixed.enabled || g.ticks<1 || g.ticks>RT_LIMIT { return }
	pk_mixed_append(&g.pack_events,{family=family,kind=i16(kind),index=i16(index),value=i32(value),tick=i32(g.ticks)},
		phase=g.trace.layout.zone_count>0)
}

pk_optical_emit :: proc(g:^Game,kind:Trace_Event_Kind,index,channel,value:int) {
	if g.pack==nil || !g.mixed.enabled || g.trace.layout.zone_count<=0 ||
	   g.ticks<1 || g.ticks>RT_LIMIT || channel<0 || channel>=TRACE_CHANNELS { return }
	// Native standalone Capture/Play IDs are channels. In a mixed Pack
	// also attach the original local zone/console index to the event.
	id:=index
	switch kind {
	case .Capture,.Busy:
		for z,i in g.trace.layout.zones[:g.trace.layout.zone_count] {
			if z.channel==channel { id=i; break }
		}
	case .Activate:
		for b,i in g.trace.layout.buttons[:g.trace.layout.button_count] {
			if b.channel==channel { id=i; break }
		}
	case .Sense,.Gate_Open,.Gate_Close,.Expire:
	}
	pk_mixed_append(&g.pack_events,{family=.Optical,kind=i16(kind),index=i16(id),
		value=i32(value),tick=i32(g.ticks),channel=i8(channel)})
}

pk_opt_event :: proc(e:PK_Mixed_Event) -> Trace_Event {
	return {Trace_Event_Kind(e.kind),int(e.index),int(e.channel),int(e.value),int(e.tick)}
}

pk_optical_terminal :: proc(g:^Game,seed:u64) -> u64 {
	h:=rd_finish_hash(g,seed)
	// Closed gate geometry, positive occupancy, and cable branch pose
	// all come from the same native simulation that produced the marks.
	for b in trace_solid_boxes(g) { h=trace_rect_hash(h,b) }
	return rt_cable_finish_hash(g,h) if g.cable.layout.rail_count>0 else h
}

pk_mixed_at :: proc(q:^PK_Mixed_Trace,i:int) -> PK_Mixed_Event {
	n:=min(q.total,PK_MIXED_CAP)
	assert(i>=0 && i<n)
	return q.events[(q.total-n+i)%PK_MIXED_CAP]
}

pk_mixed_commit :: proc(g:^Game,seed:u64) -> u64 {
	b:[24]byte
	rt_u32(b[:],0,u32(g.pack_events.total))
	rt_u32(b[:],4,u32(g.mixed.count))
	rt_u64(b[:],8,g.pack_events.digest)
	rt_u64(b[:],16,g.mixed.digest)
	return hash.fnv64a(b[:],seed)
}

pk_mixed_insert_marks :: proc(index:^RT_Index,g:^Game) {
	q:=&g.pack_events
	for i in 0..<min(q.total,PK_MIXED_CAP) {
		e:=pk_mixed_at(q,i)
		rt_insert_mark(index,{frame=int(e.tick),event=e})
	}
}

pk_mixed_caption :: proc(e:PK_Mixed_Event,out:[]byte) -> string {
	a,b:string
	switch e.family {
	case .Wind:
		switch Device_Event_Kind(e.kind) {
		case .Collapse: a,b="Crumble","Bục sụp"
		case .First_Carry: a,b="Belt carries echo","Băng tải chở bóng"
		}
	case .Water:
		switch Water_Event_Kind(e.kind) {
		case .Valve: a,b="Valve turned","Đã xoay van"
		case .Float: a,b="Echo floats","Bóng nổi"
		case .Drown: a,b="Air depleted","Cạn khí"
		}
	case .Rhythm:
		#partial switch Rhythm_Event_Kind(e.kind) {
		case .Brake_On: a,b="Brake holds group","Phanh giữ nhóm"
		case .Brake_Off: a,b="Brake frees group","Phanh nhả nhóm"
		case .Switch: a,b="Phase switch","Công tắc đổi pha"
		case .Shutter_Hold: a,b="Shutter held","Cửa nhịp được giữ"
		case .Shutter_On: a,b="Rhythm shutter closed","Cửa nhịp đóng"
		case .Shutter_Off: a,b="Rhythm shutter opened","Cửa nhịp mở"
		case .Platform_On: a,b="Rhythm platform present","Bục nhịp hiện"
		case .Platform_Off: a,b="Rhythm platform absent","Bục nhịp ẩn"
		}
	case .Cable:
		switch Cable_Event_Kind(e.kind) {
		case .Attach: a,b="Cable attached","Đã bám cáp"
		case .Release: a,b="Cable released","Đã buông cáp"
		case .Branch:
			a,b="Cable main branch","Cáp đi nhánh chính"
			if e.value!=0 { a,b="Cable alternate branch","Cáp đi nhánh phụ" }
		case .Switch: a,b="Cable switch","Công tắc cáp"
		case .Hold_On: a,b="Echo holds selector","Bóng giữ cần cáp"
		case .Hold_Off: a,b="Echo frees selector","Bóng nhả cần cáp"
		case .Blocked: a,b="Cable blocked","Cáp bị chặn"
		case .Finish: a,b="Cable end","Đến cuối cáp"
		}
	case .Optical:
		q:=pk_opt_event(e)
		ch:=rune('A')+rune(clamp(q.channel,0,TRACE_CHANNELS-1))
		if q.kind==.Activate {
			return fmt.bprintf(out,ui_words("T%d / Console %02d / Playback %c","T%d / Bàn phát %02d / Phát dấu %c"),
				q.tick,q.index+1,ch)
		}
		if q.kind==.Gate_Open || q.kind==.Gate_Close {
			action:=ui_words("opened","mở") if q.kind==.Gate_Open else ui_words("closed","đóng")
			return fmt.bprintf(out,ui_words("T%d / Track %c / Optical gate %02d %s","T%d / Dấu %c / Cửa quang %02d %s"),
				q.tick,ch,q.index+1,action)
		}
		return rd_caption(q,out)
	case .Arbitration:
		labels:=[12]string{"None","phase switch","brake","valve","floating echo","belt echo",
			"cable release","cable switch","cable grip","cable selector","room switch","optical console"}
		vi:=[12]string{"Không có","công tắc pha","phanh","van","bóng nổi","bóng trên băng tải",
			"buông cáp","công tắc cáp","bám cáp","cần cáp","công tắc phòng","bàn phát dấu"}
		k:=clamp(int(e.kind),0,len(labels)-1)
		return fmt.bprintf(out,ui_words("T%04d / Selected %s %02d","T%04d / Đã chọn %s %02d"),
			e.tick,ui_words(labels[k],vi[k]),int(e.index)+1)
	}
	if a=="" { return "" }
	if e.index<0 { return fmt.bprintf(out,"T%04d / %s",e.tick,ui_words(a,b)) }
	return fmt.bprintf(out,"T%04d / %s %02d",e.tick,ui_words(a,b),int(e.index)+1)
}
