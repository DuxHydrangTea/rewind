package main

import "core:hash"

SUSPEND_HEAD :: 80
SUSPEND_MAX :: SUSPEND_HEAD+RT_LIMIT
SUSPEND_MAGIC :: u32(0x31435352) // RSC1: an unfinished native Campaign room
SUSPEND_ABI :: u8(1)
Suspend_Status :: enum { None, Ready, Mismatch, Corrupt, Unavailable }
Suspend_Meta :: struct {
	stage:int,
	difficulty:Difficulty,
	lives,ticks,serial,beacon:int,
	start,scroll,camera_look:f32,
	checksum,digest:u64,
}

suspend_campaign :: proc(g:^Game) -> bool {
	return g.rec!=nil && !g.practice && !g.checkpoint_drill && g.pack==nil &&
	       g.remix_id==0 && g.editor_room==0 && g.annex_id==0 && g.wind_id==0 &&
	       g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.challenge.id==0 &&
	       g.stage>=0 && g.stage<ROOM_COUNT && !g.finished_run
}

suspend_eligible :: proc(g:^Game) -> bool {
	if !suspend_campaign(g) || (g.mode!=.Play && g.mode!=.Pause) ||
	   g.ticks<=0 || g.lives<=0 || g.lives>life_limit(g.difficulty) { return false }
	t:=&g.rec.tape
	return !t.valid && !t.overflow && !t.practice && t.pack==nil && t.challenge.id==0 &&
	       t.wind_id==0 && t.water_id==0 && t.rhythm_id==0 && int(t.stage)==g.stage &&
	       t.mode==u8(g.difficulty) && t.n==g.ticks && t.n==t.active &&
	       t.n<=RT_LIMIT && t.n<=len(t.data) && t.start>=0 && t.start<=7*86400
}

suspend_numbers :: proc(seed:u64, xs:..u32) -> u64 {
	arr:[64]byte
	assert(len(xs)<=len(arr)/4)
	for x,i in xs { rt_u32(arr[:],i*4,x) }
	return hash.fnv64a(arr[:len(xs)*4],seed)
}

suspend_floats :: proc(seed:u64, xs:..f32) -> u64 {
	arr:[64]byte
	assert(len(xs)<=len(arr)/4)
	for x,i in xs { rt_u32(arr[:],i*4,transmute(u32)x) }
	return hash.fnv64a(arr[:len(xs)*4],seed)
}

suspend_rect :: proc(seed:u64, b:Rect) -> u64 {
	return suspend_floats(seed,b.x,b.y,b.width,b.height)
}

suspend_player :: proc(seed:u64, p:Player) -> u64 {
	h:=suspend_floats(suspend_rect(seed,p.body), p.vy,p.face,p.grace,p.buffer,p.squash,p.stride)
	return suspend_numbers(h,u32(p.ground))
}

suspend_tiles :: proc(seed:u64, l:^Level) -> u64 {
	h:=suspend_floats(suspend_numbers(seed,u32(l.count),u32(l.high_ferry)),l.width,l.portal.x,l.portal.y)
	for t in l.tiles[:l.count] {
		h=suspend_numbers(suspend_floats(suspend_rect(h,t.box),t.base,t.travel,t.spikes),u32(t.flag))
	}
	return h
}

// Layout fingerprint starts from the built pristine room. State fingerprint
// covers the mutable world, not pointers, padding, visual FX or player history
// slots that have already expired. Mode is normalized to live Play.
suspend_layout :: proc(stage:int,mode:Difficulty) -> u64 {
	g:Game
	g.difficulty=mode
	load_room(&g,stage)
	return suspend_tiles(hash.fnv64a(transmute([]byte)string("rewind campaign layout v1")), &g.level)
}

suspend_digest :: proc(g:^Game) -> u64 {
	h:=suspend_player(hash.fnv64a(transmute([]byte)string("rewind campaign state v1")),g.hero)
	h=suspend_tiles(h,&g.level)
	h=suspend_numbers(h,u32(g.stage),u32(g.difficulty),u32(g.ticks),u32(g.lives),u32(g.serial),
		u32(g.level.checkpoint),u32(g.count),u32(g.history_count),u32(g.history_at),
		u32(g.death_seen),u32(g.death_tick),u32(g.death_kind),u32(g.rewinds),u32(g.beacon_returns),u32(g.route_high),u32(g.return_blocked))
	h=suspend_floats(h,g.time,g.last_axis,g.return_axis,g.return_timer,g.camera_look)
	m:=g.mechanisms
	h=suspend_numbers(h,u32(m.shortcut),u32(m.high_power),u32(m.repeated),u32(m.pulses))
	h=suspend_floats(h,m.pulse_again,m.beam_off)
	for e in g.bodies[:g.count] {
		h=suspend_numbers(suspend_floats(suspend_rect(h,e.box),e.anchor,e.face,e.pulse_due),
			u32(e.number),u32(e.ferry),u32(e.pulse))
	}
	for i in 0..<g.history_count {
		p:=past_frame(g,i)
		h=suspend_numbers(suspend_player(h,p.player),u32(p.tick))
	}
	return h
}

suspend_packet_checksum :: proc(data:[]byte) -> u64 {
	return hash.fnv64a(data[SUSPEND_HEAD:],hash.fnv64a(data[:72]))
}

suspend_build :: proc(g:^Game) -> []byte {
	if !suspend_eligible(g) { return nil }
	t:=&g.rec.tape
	p:=make([]byte,SUSPEND_HEAD+t.n)
	rt_u32(p,0,SUSPEND_MAGIC)
	p[4],p[5],p[6]=SUSPEND_ABI,u8(g.stage),u8(g.difficulty)
	rt_u32(p,8,u32(t.n))
	rt_u32(p,12,transmute(u32)t.start)
	rt_u64(p,16,rec_sim_checksum())
	rt_u64(p,24,hash.fnv64a(#load("VERSION")))
	rt_u64(p,32,suspend_digest(g))
	rt_u32(p,40,u32(g.lives))
	rt_u32(p,44,u32(g.serial))
	rt_u32(p,48,u32(g.level.checkpoint))
	rt_u32(p,52,transmute(u32)g.scroll)
	rt_u32(p,56,transmute(u32)g.camera_look)
	rt_u64(p,64,suspend_layout(g.stage,g.difficulty))
	copy(p[SUSPEND_HEAD:],t.data[:t.n])
	rt_u64(p,72,suspend_packet_checksum(p))
	return p
}

// Parse bounded typed fields before a caller applies its version policy.
// The normal in-game loader still accepts its own build only.
suspend_fields :: proc(p:[]byte, m:^Suspend_Meta) -> Suspend_Status {
	if len(p)<SUSPEND_HEAD || len(p)>SUSPEND_MAX || rt_get32(p,0)!=SUSPEND_MAGIC ||
	   p[5]>=ROOM_COUNT || p[6]>u8(Difficulty.Hard) || p[7]!=0 || rt_get32(p,60)!=0 { return .Corrupt }
	n:=int(rt_get32(p,8))
	if n<=0 || n!=len(p)-SUSPEND_HEAD || rt_get64(p,72)!=suspend_packet_checksum(p) { return .Corrupt }
	if p[4]!=SUSPEND_ABI { return .Mismatch }
	mode:=Difficulty(p[6])
	start:=transmute(f32)rt_get32(p,12)
	scroll:=transmute(f32)rt_get32(p,52)
	look:=transmute(f32)rt_get32(p,56)
	lives,serial,beacon:=int(rt_get32(p,40)),int(rt_get32(p,44)),int(rt_get32(p,48))
	if !(start>=0 && start<=7*86400 && scroll>=0 && scroll<=W*2 && look>=-101 && look<=101) ||
	   lives<1 || lives>life_limit(mode) || serial>life_limit(mode) || beacon>=MAX_TILES { return .Corrupt }
	m^={stage=int(p[5]),difficulty=mode,lives=lives,ticks=n,serial=serial,beacon=beacon,start=start,
		scroll=scroll,camera_look=look,checksum=rt_get64(p,72),digest=rt_get64(p,32)}
	return .Ready
}

suspend_header :: proc(p:[]byte, mode:Difficulty, m:^Suspend_Meta) -> Suspend_Status {
	status:=suspend_fields(p,m)
	if status!=.Ready { return status }
	if m.difficulty!=mode || rt_get64(p,16)!=rec_sim_checksum() ||
	   rt_get64(p,24)!=hash.fnv64a(#load("VERSION")) || rt_get64(p,64)!=suspend_layout(m.stage,mode) { return .Mismatch }
	return .Ready
}

// Scrubbing is side-effect free even if preflight runs with the actual window
// open. Rewind interpolation is presentation-only; finish_rewind applies the
// identical game-state transition without advancing the device clock.
suspend_play_prefix :: proc(p:[]byte, meta:Suspend_Meta, g:^Game, scratch:^Run_Recorder=nil) -> bool {
	if scratch!=nil && scratch.persist { return false }
	old:=editor_verifying
	editor_verifying=true
	defer { editor_verifying=old }
	g^=Game{difficulty=meta.difficulty,time=meta.start,rec=scratch}
	load_room(g,meta.stage)
	for b in p[SUSPEND_HEAD:] {
		if g.mode==.Rewinding { finish_rewind(g) }
		if g.mode!=.Play || !rec_valid_word(b) { return false }
		step(g,rec_decode(b))
	}
	if g.mode==.Rewinding { finish_rewind(g) }
	return g.mode==.Play && !g.finished_run
}

suspend_exact_state :: proc(g:^Game,meta:Suspend_Meta) -> bool {
	return g.ticks==meta.ticks && g.lives==meta.lives && g.serial==meta.serial &&
	       g.level.checkpoint==meta.beacon && g.camera_look==meta.camera_look &&
	       meta.scroll<=max(0,g.level.width-W) && suspend_digest(g)==meta.digest
}

suspend_simulate :: proc(p:[]byte, meta:Suspend_Meta, g:^Game, scratch:^Run_Recorder=nil) -> bool {
	return suspend_play_prefix(p,meta,g,scratch) && suspend_exact_state(g,meta)
}

suspend_open_packet :: proc(p:[]byte, mode:Difficulty, out:^Suspend_Meta) -> Suspend_Status {
	m:Suspend_Meta
	status:=suspend_header(p,mode,&m)
	if status!=.Ready { return status }
	g:Game
	if !suspend_simulate(p,m,&g) { return .Corrupt }
	if out!=nil { out^=m }
	return .Ready
}

suspend_restore :: proc(p:[]byte, g:^Game, r:^Run_Recorder) -> bool {
	if r==nil { return false }
	m:Suspend_Meta
	if suspend_header(p,g.difficulty,&m)!=.Ready || m.stage>g.unlocked { return false }
	scratch:=new(Run_Recorder)
	defer free(scratch)
	defer run_close(scratch)
	next:Game
	if !suspend_simulate(p,m,&next,scratch) { return false }
	next.ghost_enabled,next.skip_fx,next.debug_hitboxes,next.lore_enabled=g.ghost_enabled,g.skip_fx,g.debug_hitboxes,g.lore_enabled
	next.unlocked=g.unlocked
	next.scroll,next.rec=m.scroll,r
	if !suspend_adopt(r,scratch,m.stage) { return false }
	g^=next
	return true
}
