package game

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import rl "vendor:raylib"

// Each mode has a separate personal best. The 30 Hz position track halves
// its sampling rate on overflow, without skipping the rest of a long run.
REC_CAP :: 4096
REC_MAGIC :: u32(0x32574452)
REC_LOW :: u8(4)
REC_HIGH :: u8(8)
REC_CLIP :: 27
REC_DURATION :: f32(3.25)
Rec_Point :: [2]i16
Rec_Track :: struct {
	magic, ticks, stride: u32,
	n: u16,
	badges, slot: u8,
	points: [REC_CAP]Rec_Point,
	checksum: u32,
}

Rec_Shot :: struct {
	approach: [REC_CLIP]Player,
	count: int,
	echo: Corpse,
}

Rec_Edit :: struct {
	before, after: Rec_Shot,
	landing: Corpse,
	departure: [22]Player,
	used: int,
}

Run_Recorder :: struct {
	visible, showcase, practice, improved, persist, high_power: bool,
	unlocked, stage, mode, wind_id, water_id, rhythm_id, cable_id, trace_id: int,
	elapsed: f32,
	flags: u8,
	best, practice_best: [ROOM_COUNT][3]Rec_Track,
	recovery: RS_Recovery,
	current: Rec_Track,
	rolling: Rec_Shot,
	placed: [MAX_BODIES]Rec_Shot,
	cut: Rec_Edit,
	level: Level,
	notes: Rec_Debrief,
	tape: RT_Tape,
	rec_panel: ^RC_Panel,
	pack_context:^PK_Tape_Context,
	wind_best:Rec_Track,
	wind_notes:Rec_Journal,
	wind_proof:RT_Wind_Proof,
	tide_proof:RT_Tide_Proof,
	rhythm_proof:RR_Proof,
	cable_proof:RL_Proof,
	trace_proof:RD_Proof,
	chall:RCH_Run,
	review_block:bool,
}

// Only game-specific records; an empty override disables persistence.
rec_directory :: proc() -> string {
	if override, set := os.lookup_env("REWIND_SAVE_DIR", context.allocator); set { return override }
	base, err := os.user_config_dir(context.allocator)
	if err != nil || base=="" { return "" }
	defer delete(base)
	return fmt.aprintf("%s/rewind-ghost-ledger",base)
}

rec_digest :: proc(t:^Rec_Track) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(t)[:offset_of(Rec_Track,checksum)])
}

// Never read unbounded data, nor repair/overwrite a foreign or damaged file.
rec_load :: proc(path:string, slot:int, t:^Rec_Track) -> bool {
	return rs_read(path,slot,.Track,mem.ptr_to_bytes(t))==.Good
}

rec_commit :: proc(r:^Run_Recorder,slot:int, t:^Rec_Track) {
	dir:=rec_run_dir(r)
	defer delete(dir)
	if dir=="" { return }
	if err:=os.mkdir_all(dir); err!=nil && err!=.Exist { return }
	path:=fmt.aprintf("%s/record-v3-%d.bin",dir,slot)
	defer delete(path)
	old:Rec_Track
	ok,notice:=rs_load(path,slot,.Track,mem.ptr_to_bytes(&old))
	rs_note(r,notice)
	if ok {
		flags:=t.badges | old.badges
		if old.ticks<t.ticks { t^=old }
		t.badges=flags
	}
	t.checksum=rec_digest(t)
	_,changed:=rs_commit(dir,path,slot,.Track,mem.ptr_to_bytes(t))
	rs_note(r,changed)
}

rec_restore :: proc(r:^Run_Recorder,dir:string,practice:bool) {
	best:=&r.practice_best if practice else &r.best
	for s in 0..<ROOM_COUNT {
		for m in 0..<3 {
			slot:=s*3+m
			path:=fmt.aprintf("%s/record-v3-%d.bin",dir,slot)
			defer delete(path)
			ok,notice:=rs_load(path,slot,.Track,mem.ptr_to_bytes(&best[s][m]))
			rs_note(r,notice)
			if practice { continue }
			if ok { r.unlocked=max(r.unlocked,min(s+2,ROOM_COUNT)); continue }
			// Legacy play rules had different delay and badge definitions.
			legacy:=fmt.aprintf("%s/record-v2-%d.bin",dir,slot)
			defer delete(legacy)
			track:Rec_Track
			if rec_load(legacy,slot,&track) { r.unlocked=max(r.unlocked,min(s+2,ROOM_COUNT)) }
		}
	}
}

run_init :: proc(r:^Run_Recorder) {
	run_close(r)
	mem.zero_item(r)
	r.visible,r.unlocked,r.persist=true,1,true
	for idx in 0..<2 {
		practice:=idx==1
		dir:=rs_profile_dir(practice)
		defer delete(dir)
		if dir=="" { continue }
		rn_restore(r,dir,practice)
		rec_restore(r,dir,practice)
	}
}

run_close :: proc(r:^Run_Recorder) {
	if r==nil { return }
	rc_panel_close(r)
	if r.pack_context!=nil {
		pk_context_close(r.pack_context)
		free(r.pack_context)
		r.pack_context=nil
	}
	r.tape.pack=nil
	delete(r.tape.data)
	r.tape.data=nil
}

record_reset :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil { return }
	if g.momentum_id>0 || g.ferry_id>0 { return }
	rc_panel_close(r)
	r.review_block=false
	if g.rhythm_practice || g.cable_practice || g.trace_practice { r.showcase,r.tape.valid=false,false; return }
	if g.pack!=nil { pk_record_reset(r,g); return }
	if g.challenge.id>0 {
		rch_begin(r,g)
		return
	}
	fresh_station:=r.wind_id!=g.wind_id || r.water_id!=g.water_id || r.rhythm_id!=g.rhythm_id || r.cable_id!=g.cable_id || r.trace_id!=g.trace_id || r.mode!=int(g.difficulty)
	r.stage,r.mode,r.practice,r.wind_id,r.water_id,r.rhythm_id,r.cable_id,r.trace_id=g.stage,int(g.difficulty),g.practice,g.wind_id,g.water_id,g.rhythm_id,g.cable_id,g.trace_id
	rec_station_reset(r,fresh_station)
	r.current={magic=REC_MAGIC,slot=u8(rec_run_slot(r)),stride=4}
	r.rolling,r.placed,r.cut={},{},{}
	r.showcase,r.improved,r.elapsed=false,false,0
	r.level=g.level
	r.high_power=false
	rn_reset(r,g)
	rt_begin(r,g)
}

rec_sample :: proc(t:^Rec_Track,p:Player) {
	if t.ticks>=0x7fff_ffff { return }
	if t.ticks%t.stride==0 {
		if t.n==REC_CAP {
			for i in 0..<REC_CAP/2 { t.points[i]=t.points[i*2] }
			t.n/=2
			t.stride*=2
		}
		t.points[t.n]={i16(p.body.x*4),i16(p.body.y*4)}
		t.n+=1
	}
	t.ticks+=1
}

rec_push :: proc(s:^Rec_Shot,p:Player) {
	if s.count>=REC_CLIP {
		copy(s.approach[:REC_CLIP-1],s.approach[1:])
		s.count-=1
	}
	s.approach[s.count]=p
	s.count+=1
}

record_death :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil || g.momentum_id>0 || g.ferry_id>0 || g.count==0 || g.challenge.id>0 || g.pack!=nil || g.rhythm_practice || g.cable_practice || g.trace_practice { return }
	rn_mark(r,g,false)
	r.notes.awaiting_return=true
	rn_save(r)
	e:=g.bodies[g.count-1]
	rec_push(&r.rolling,g.hero)
	r.rolling.echo=e
	r.placed[e.number%MAX_BODIES]=r.rolling
	r.rolling={}
}

record_tick :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil || g.momentum_id>0 || g.ferry_id>0 || g.challenge.id>0 || g.pack!=nil || g.rhythm_practice || g.cable_practice || g.trace_practice { return }
	rn_landing(r,g)
	if !rec_station_scope(r) { rec_sample(&r.current,g.hero) }
	if r.current.ticks%4==0 { rec_push(&r.rolling,g.hero) }
	// Match by serial, not by shifting array index after a retired echo.
	c:=&r.cut
	id:=g.hero.ground-ECHO_BASE
	if c.landing.number==0 && id>=0 && id<g.count {
		e:=g.bodies[id]
		origin:=&r.placed[e.number%MAX_BODIES]
		if e.number>0 && origin.echo.number==e.number {
			c.before,c.after,c.landing=origin^,r.rolling,e
			rec_push(&c.after,g.hero)
			r.level=g.level
			r.high_power=g.mechanisms.high_power
		}
	}
	if c.landing.number!=0 && c.used<len(c.departure) && r.current.ticks%4==0 {
		c.departure[c.used]=g.hero
		c.used+=1
	}
}

record_finish :: proc(r:^Run_Recorder,g:^Game) {
	if g.ferry_id>0 { rf_record_finish(r,g); return }
	if g.momentum_id>0 { rm_record_finish(r,g); return }
	if g.rhythm_practice || g.cable_practice || g.trace_practice { return }
	if g.pack!=nil { pk_record_finish(r,g); return }
	if g.challenge.id>0 { record_challenge_attempt(r,g); return }
	if r==nil || r.showcase { return }
	r.showcase,r.elapsed=true,0
	rn_finish(r,g)
	rt_finish(r,g)
	if g.wind_id>0 { rt_wind_events(g,&r.wind_proof) }
	if g.water_id>0 { rt_tide_events(g,&r.tide_proof) }
	if g.rhythm_id>0 { rr_capture(&r.rhythm_proof,g) }
	if g.cable_id>0 { rl_events(g,&r.cable_proof) }
	if g.trace_id>0 { rd_events(g,&r.trace_proof) }
	rc_archive_route(r,g)
	if r.cut.landing.number==0 {
		r.cut.after=r.rolling
		rec_push(&r.cut.after,g.hero)
		r.level=g.level
		r.high_power=g.mechanisms.high_power
	}
	if r.current.ticks==0 { rec_sample(&r.current,g.hero) }
	best:=rec_best(r)
	r.flags=best.badges
	if !r.practice && !rec_station_scope(r) { r.unlocked=max(r.unlocked,min(r.stage+2,ROOM_COUNT)) }
	if g.serial==1 { r.flags |= 1 }
	if g.beacon_returns==0 { r.flags |= 2 }
	if !rec_station_scope(r) && r.stage==3 { r.flags |= REC_HIGH if g.route_high else REC_LOW }
	r.improved=best.ticks==0 || r.current.ticks<best.ticks
	if !r.improved && best.badges==r.flags { return }
	if r.improved { best^=r.current }
	best.badges=r.flags
	if r.persist { rec_commit(r,int(best.slot),best) }
	rec_station_archive(r)
	r.flags=best.badges
}

rec_best :: proc(r:^Run_Recorder) -> ^Rec_Track {
	if rec_station_scope(r) { return &r.wind_best }
	return &r.practice_best[r.stage][r.mode] if r.practice else &r.best[r.stage][r.mode]
}

// Never touch Game.hero or any collider: this is paint, not a simulation.
draw_best_ghost :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil || !r.visible || r.stage!=g.stage || r.wind_id!=g.wind_id || r.water_id!=g.water_id || r.rhythm_id!=g.rhythm_id || r.cable_id!=g.cable_id || r.trace_id!=g.trace_id || r.mode!=int(g.difficulty) || g.challenge.id>0 || g.pack!=nil { return }
	t:=rec_best(r)
	if t.n==0 { return }
	idx:=int(min(r.current.ticks,t.ticks-1)/t.stride)
	p:=t.points[idx]
	x,y:=f32(p.x)/4, f32(p.y)/4
	rl.DrawRectangleRounded({x,y,PW,PH},0.4,5,alpha(GOLD,64))
	block(x+5,y+8,PW-10,12,alpha(INK,120))
	for i in 0..<2 { block(x+11+f32(i*10),y+11,4,6,alpha(GOLD,205)) }
	rl.DrawRing({x+PW/2,y+PH/2},28,29,0,360,24,alpha(GOLD,175))
	center_text("PB",x+PW/2,y-19,1.5,GOLD)
}

highlight_update :: proc(r:^Run_Recorder,dt:f32,skip:bool,no_motion:=false) {
	if r==nil || !r.showcase { return }
	if r.review_block { r.review_block=false; return }
	if r.rec_panel!=nil && r.rec_panel.mode!=.Closed { return }
	if r.notes.show {
		if skip { r.showcase=false }
		return
	}
	r.elapsed+=max(dt,0)
	if skip || no_motion || r.elapsed>=REC_DURATION {
		if r.persist && r.notes.finished { r.notes.show=true }
		else { r.showcase=false }
	}
}

rec_motion :: proc(s:^Rec_Shot,t:f32) -> Player {
	if s.count==0 { return {} }
	return s.approach[clamp(int(t*f32(s.count)),0,s.count-1)]
}

rec_badge :: proc(x:f32,title:string,earned:bool) {
	color:=GOLD if earned else SLATE
	rl.DrawRectangleRounded({x-117,604,234,48},0.3,5,color)
	center_text(title,x,622,2,INK if earned else LIGHT)
}

// One camera, two real slices of gameplay: the death and the next landing.
draw_highlight :: proc(r:^Run_Recorder) {
	if r==nil || !r.showcase { return }
	if rc_panel_draw(r) { return }
	if r.notes.show { draw_run_notes(r); return }
	c:=&r.cut
	t:=r.elapsed
	first:=c.landing.number!=0 && t<1.23
	p:=rec_motion(&c.after,(t-1.23)/0.82)
	title:="02 / STEP ON YOUR ECHO"
	if c.landing.number==0 {
		p=rec_motion(&c.after,t/2); title="ROOM CLEARED"
	} else if first {
		p=rec_motion(&c.before,t/0.86); title="01 / LEAVE AN ECHO"
	} else if t>2.05 && c.used>0 {
		p=c.departure[clamp(int((t-2.05)*24),0,c.used-1)]
	}
	focus:=c.landing.box
	if c.landing.number==0 { focus=p.body }
	draw_scenery(t,0,r.stage)
	rl.BeginMode2D({target={focus.x+PW/2,focus.y},offset={640,390},zoom=1.13})
	for tile,i in r.level.tiles[:r.level.count] {
		if i==r.level.high_ferry && !r.high_power { continue }
		if tile.travel>0 { ferry(tile,t) } else { cliff(tile) }
	}
	if c.landing.number==0 { gateway(r.level.portal,t) }
	if !first && c.landing.number>0 { draw_echo(c.landing,t,1) }
	if first && t>=0.86 { draw_echo(c.before.echo,t,1) } else { actor(p,t) }
	rl.EndMode2D()
	block(0,0,W,110,alpha(INK,224))
	center_text(title,W/2,29,3,TEAL)
	center_text("ENTER / SKIP    F5 / RUN NOTES    F6 / EXPORT",W/2,74,2,LIGHT)
	rec_results(r)
}

rec_results :: proc(r:^Run_Recorder) {
	block(0,559,W,161,alpha(INK,238))
	block(0,559,W*min(r.elapsed/REC_DURATION,1),4,TEAL)
	if r.trace_id>0 {
		ui_face_center(rt_trace_name(r.trace_id),rt_trace_name(r.trace_id),W/2,622,2,TEAL)
		return
	}
	if r.cable_id>0 {
		center_text(rt_cable_name(r.cable_id),W/2,622,2,TEAL)
		return
	}
	if r.rhythm_id>0 {
		center_text(rt_rhythm_name(r.rhythm_id),W/2,622,2,TEAL)
		return
	}
	if r.water_id>0 {
		center_text(rt_tide_name(r.water_id),W/2,622,2,TEAL)
		return
	}
	if r.wind_id>0 {
		center_text(rt_scope_name(r.wind_id),W/2,622,2,TEAL)
		return
	}
	if r.practice {
		center_text("PRACTICE / SEPARATE RECORDS",W/2,624,2,LIGHT)
		return
	}
	title:="ROOM CLEARED"
	if r.improved { title="NEW PERSONAL BEST" }
	center_text(title,W/2,576,2,GOLD)
	offset:=f32(130)
	if r.stage==3 {
		offset=260
		rec_badge(900,"TWO ROUTES",r.flags&12==12)
	}
	rec_badge(640-offset,"ONE ECHO",r.flags&1!=0)
	rec_badge(900-offset,"NO BEACON",r.flags&2!=0)
	buf:[96]u8
	stamp:=fmt.bprintf(buf[:],"PLAY %.2f S  /  BEST %.2f S",
		f32(r.current.ticks)*STEP,f32(rec_best(r).ticks)*STEP)
	center_text(stamp,W/2,675,2,TEAL)
}

// No run_init means no disk access, even with a real recorder attached.
// Both wins feed the public game controls through the room, not a mock.
verify_recorder :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=Game{rec=r}
	for route in 0..<2 {
		g.time=0
		load_room(&g,3)
		for _ in 0..<6000 {
			if g.mode==.Review { break }
			cmd:=high_navigator(&g) if route==1 else navigator(&g)
			replay_step(&g,cmd)
		}
		assert(g.mode==.Review && r.showcase && g.route_high==(route==1))
		assert(r.cut.landing.number>0 && r.cut.before.echo.number==r.cut.landing.number)
		assert(r.cut.used>0 && r.unlocked==5 && r.best[3][0].ticks>0)
		if route==0 { assert(r.flags==6) }
		else { assert(r.flags==15) }
		highlight_update(r,REC_DURATION*0.5,false)
		assert(r.showcase)
		highlight_update(r,REC_DURATION*0.5,route==1)
		assert(!r.showcase)
	}
	saved:=r.best[3][0]
	begin_practice(&g,3)
	record_tick(r,&g)
	record_finish(r,&g)
	assert(r.best[3][0]==saved)
	assert(r.best[3][1].ticks==0 && r.best[2][0].ticks==0)
	for _ in 0..<REC_CAP*5 { rec_sample(&r.current,g.hero) }
	assert(r.current.stride==8 && r.current.n<=REC_CAP)
	fmt.println("PASS: campaign badges, PB isolation, echo landing highlights, bounded recordings")
}
