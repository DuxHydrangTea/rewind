package main

import "core:fmt"
import rl "vendor:raylib"

RT_STRIDE :: 3600
RT_MAX_SEEK :: RT_LIMIT/RT_STRIDE+1
RT_MAX_MARKS :: RT_LIMIT
RT_Mark :: struct { frame:int, death,beacon,device:bool, e:Device_Event }
RT_Snapshot :: struct {frame:int,g:Game}
RT_Index :: struct {
	snapshots:[dynamic]RT_Snapshot,
	marks:[dynamic]RT_Mark,
}
RT_View :: struct {
	g:Game,
	frame:int,
	accum:f32,
	paused, slow:bool,
}

rt_run :: proc(t:^RT_Tape, index:^RT_Index) -> bool {
	if t==nil || !t.valid || t.n<=0 || t.n>RT_LIMIT || t.n>len(t.data) ||
	   t.stage>=ROOM_COUNT || t.mode>=3 || t.wind_id>RT_WIND_COUNT || (t.challenge.id>0 && !rch_id_ok(t.challenge.id)) || (t.wind_id>0 && (!t.practice || t.start!=0)) || t.active<=0 || t.active>t.n ||
	   !(t.start>=0 && t.start<=86400*7) { return false }
	g:Game
	rt_start_room(t,&g)
	for i in 0..<t.n {
		if index!=nil && i%RT_STRIDE==0 && len(index.snapshots)<RT_MAX_SEEK {
			append(&index.snapshots,RT_Snapshot{i,g})
		}
		if g.mode==.Rewinding { finish_rewind(&g) }
		if g.mode!=.Play { return false }
		s,c:=g.serial,g.level.checkpoint
		if !rt_apply(t,&g,i) { return false }
		if index!=nil && (s!=g.serial || c!=g.level.checkpoint) && len(index.marks)<RT_MAX_MARKS {
			append(&index.marks,RT_Mark{frame=i+1,death=s!=g.serial,beacon=c!=g.level.checkpoint})
		}
	}
	ok:=g.mode==.Review && g.ticks==t.active && rt_state_hash(&g)==t.verify && g.rec==nil
	if ok && t.challenge.id>0 {
		z:=&t.challenge
		ok=g.challenge.outcome==z.outcome && g.challenge.layout==z.layout && g.challenge.rules==z.rules
		if ok { ok=challenge_terminal(&g,z.id,challenge_rules_hash(z.rules),z.outcome) }
	}
	if ok && index!=nil && g.wind_id>0 { rt_insert_wind_marks(t,index,&g) }
	return ok
}

// One bounded ring supplies both the debrief and replay. Translate actual
// control ticks to packet frames (practice reset words consume no control tick).
rt_insert_wind_marks :: proc(t:^RT_Tape,index:^RT_Index,g:^Game) {
	w:RT_Wind_Proof
	rt_wind_events(g,&w)
	for e in w.events[:w.n] {
		at,ok:=rt_active_frame(t,e.tick)
		if !ok || len(index.marks)>=RT_MAX_MARKS { continue }
		// The device ring is ordered by emission; insert after other markers
		// at the same frame so exact seeking and within-frame labels are stable.
		n:=len(index.marks)
		append(&index.marks,RT_Mark{})
		i:=n
		for i>0 && index.marks[i-1].frame>at {
			index.marks[i]=index.marks[i-1]
			i-=1
		}
		index.marks[i]={frame=at,device=true,e=e}
	}
}

rt_apply :: proc(t:^RT_Tape,g:^Game,i:int) -> bool {
	b:=t.data[i]
	if b==RT_CUE_RESET && t.practice && t.challenge.id==0 {
		pose:=safe_beacon(g)
		if !past_clear(g,pose) { return false }
		g.hero=pose
		g.history_at,g.history_count=0,0
	} else {
		if !rec_valid_word(b) { return false }
		if t.challenge.id==RCH_WORKSHOP {
			prior,feet:=editor_verifying,ui_feet
			editor_verifying=true
			step(g,rec_decode(b))
			editor_verifying,ui_feet=prior,feet
		} else { step(g,rec_decode(b)) }
	}
	return true
}

rt_seek :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index, frame:int) {
	target:=clamp(frame,0,t.n)
	if len(index.snapshots)==0 { rt_start_room(t,&v.g); v.frame=0 }
	else {
		n:=min(target/RT_STRIDE,len(index.snapshots)-1)
		p:=&index.snapshots[n]
		v.g,v.frame=p.g,p.frame
	}
	for v.frame<target {
		if v.g.mode==.Rewinding { finish_rewind(&v.g) }
		if v.g.mode!=.Play { break }
		rt_apply(t,&v.g,v.frame)
		v.frame+=1
	}
	v.accum=0
}

rt_event_target :: proc(index:^RT_Index,frame:int,dir:int) -> int {
	a:=index.marks
	lo,hi:=0,len(a)
	for lo<hi {
		i:=(lo+hi)/2
		if a[i].frame<frame || (a[i].frame==frame && dir>0) { lo=i+1 }
		else { hi=i }
	}
	if dir<0 { lo-=1 }
	if lo<0 || lo>=len(a) { return -1 }
	return a[lo].frame
}

rt_fixed_frame :: proc(t:^RT_Tape,v:^RT_View) {
	if v.g.mode==.Rewinding { step(&v.g,{}); return }
	if v.g.mode==.Play && v.frame<t.n { rt_apply(t,&v.g,v.frame); v.frame+=1 }
}

rt_validate_confirm :: proc(t:^RT_Tape) -> bool {
	rt_confirm_card(t,"ENTER / WATCH      ESC / CLOSE")
	for !rl.WindowShouldClose() {
		if rl.IsKeyPressed(.ENTER) { return true }
		rt_confirm_card(t,"ENTER / WATCH      ESC / CLOSE")
	}
	return false
}

rt_confirm_card :: proc(t:^RT_Tape, hint:string) {
	ui_frame_begin()
	defer ui_frame_end()
	rl.ClearBackground(INK)
	draw_scenery(0,0,int(t.stage))
	block(168,131,944,439,alpha(INK,240))
	center_text("REPLAY DETAILS",W/2,168,4,LIGHT)
	rooms:=ROOMS
	heading:=rt_scope_name(int(t.wind_id)) if t.wind_id>0 else rooms[t.stage]
	if t.challenge.id>0 { heading=rch_heading(&t.challenge) }
	center_text(heading,W/2,247,2.6,TEAL)
	buf:[120]u8
	difficulty:=[3]string{"STANDARD","ASSIST","HARD"}
	label:="STATION" if t.wind_id>0 else "PRACTICE" if t.practice else "CAMPAIGN"
	room:=rt_station_scope(t) if t.wind_id>0 else int(t.stage)+1
	descr:=fmt.bprintf(buf[:],"ROOM %d / %s / %s / %.2f ACTIVE S",room,label,difficulty[t.mode],f32(t.active)*STEP)
	if t.challenge.id>0 {
		z:=&t.challenge
		status:="CLAIM PASS / RECHECK ON OPEN" if z.outcome.passed else "CLAIM FAIL / RECHECK ON OPEN"
		descr=fmt.bprintf(buf[:],"%s / %.2f ACTIVE S / RULES %016X",status,f32(t.active)*STEP,challenge_rules_hash(z.rules))
	}
	center_text(descr,W/2,292,1.9,LIGHT)
	version_text:="MATCHED STATION LAYOUT / VERSION" if t.wind_id>0 else "MATCHED SIMULATION VERSION" if t.version==rec_sim_checksum() else "COMPATIBLE EARLIER REPLAY VERSION"
	checksum:=fmt.bprintf(buf[:],"%s %016X",version_text,t.version)
	if t.challenge.id>0 { checksum=fmt.bprintf(buf[:],"EXACT LAYOUT %016X / ENGINE %016X",t.challenge.layout,t.version) }
	center_text(checksum,W/2,350,1.8,GOLD)
	center_text("CHECKSUM VERIFIED / VIEW ONLY / PROGRESS UNCHANGED",W/2,400,1.7,TEAL)
	center_text(hint,W/2,472,1.95,LIGHT)
}

rt_draw_view :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,b:^RB_View=nil) {
	ui_frame_begin()
	defer ui_frame_end()
	rt_draw_scene(t,v,index,b)
}

rt_draw_scene :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,b:^RB_View=nil,inline:=false) {
	g:=&v.g
	rl.ClearBackground(INK)
	draw_scenery(g.time,g.scroll,g.stage)
	world(g)
	block(0,0,W,101,alpha(INK,233))
	label("OFFLINE REPLAY",34,25,2.5,TEAL)
	center_text("VIEW ONLY / NO SAVE CHANGES",W/2,27,1.8,LIGHT)
	buf:[80]u8
	position:=fmt.bprintf(buf[:],"%.2f / %.2f S",f32(g.ticks)*STEP,f32(t.active)*STEP)
	label(position,1002,27,1.9,GOLD)
	state:="SPEED 1X"
	if v.slow { state="SLOW 1/4X" }
	if v.paused { state="PAUSED / FIXED STEPS" }
	label(state,36,60,1.4,GOLD)
	if len(index.marks)>0 {
		center_text("RED DEATH / TEAL BEACON / GOLD COLLAPSE / WHITE CARRY" if g.wind_id>0 else
			"RED / DEATH     TEAL / CHECKPOINT",W/2,64,1.4,LIGHT)
	}
	track:=f32(W-48)
	block(24,88,track,4,SLATE)
	block(24,88,track*f32(v.frame)/f32(max(t.n,1)),4,TEAL)
	last,last_device:=-1,-1
	for m in index.marks {
		x:=24+int(track*f32(m.frame)/f32(max(t.n,1)))
		if m.device {
			if x==last_device { continue }
			last_device=x
			color:=GOLD if m.e.kind==.Collapse else LIGHT
			block(f32(x)-1,77,3,9,color)
		} else {
			if x==last { continue }
			last=x
			block(f32(x)-1,83,3,14,HOT if m.death else TEAL)
		}
	}
	if g.wind_id>0 {
		shown:=0
		for m in index.marks {
			if m.frame!=v.frame || !m.device { continue }
			if shown==2 { break }
			y:=f32(131+shown*28)
			block(340,y-5,600,23,alpha(INK,230))
			center_text(rt_device_caption(m.e,buf[:]),W/2,y,1.55,GOLD if m.e.kind==.Collapse else LIGHT)
			shown+=1
		}
	}
	block(0,H-65,W,65,alpha(INK,230))
	if v.frame==t.n {
		finish:="FINISH VERIFIED       ENTER / WATCH AGAIN"
		if t.challenge.id>0 {
			finish="REPLAY MATCHED / CHALLENGE PASSED LOCALLY" if t.challenge.outcome.passed else
				"REPLAY MATCHED / CHALLENGE CONDITIONS MISSED"
		}
		center_text(finish,W/2,H-51,1.85,TEAL)
	} else {
		center_text("P / PAUSE    PERIOD / STEP    S / SLOW    ENTER / SKIP REWIND",W/2,H-51,1.85,LIGHT)
	}
	center_text("LEFT RIGHT JUMP EVENTS     BACKSPACE RETURN" if inline else "LEFT RIGHT JUMP EVENTS     ESC CLOSE",W/2,H-26,1.65,LIGHT)
	rb_ui(t,b,track)
}

rt_advance :: proc(t:^RT_Tape,v:^RT_View,elapsed:f32) {
	if v.paused { return }
	v.accum+=min(max(elapsed,0),0.1)*(0.25 if v.slow else 1)
	for v.accum>=STEP {
		v.accum-=STEP
		rt_fixed_frame(t,v)
	}
}

rt_controls :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,b:^RB_View,dt:f32) {
	if rb_handle(t,v,index,b) { return }
	_, keys:=ui_controls(&v.g,false)
	if keys.confirm && v.frame==t.n { rt_seek(t,v,index,0); v.paused=false }
	if rl.IsKeyPressed(.P) { v.paused=!v.paused; v.accum=0 }
	if rl.IsKeyPressed(.S) { v.slow=!v.slow; v.accum=0 }
	dir:=int(rl.IsKeyPressed(.RIGHT))-int(rl.IsKeyPressed(.LEFT))
	if dir!=0 {
		frame:=rt_event_target(index,v.frame,dir)
		if frame>=0 { rt_seek(t,v,index,frame); v.paused=true }
	}
	if keys.skip && v.g.mode==.Rewinding { finish_rewind(&v.g) }
	if rl.IsKeyPressed(.PERIOD) { v.paused=true; v.accum=0; rt_fixed_frame(t,v) }
	rt_advance(t,v,dt)
}

rt_view :: proc(t:^RT_Tape) {
	rl.SetConfigFlags({.WINDOW_RESIZABLE,.MSAA_4X_HINT})
	rl.InitWindow(W,H,"REWIND / OFFLINE REPLAY")
	defer rl.CloseWindow()
	if !rl.IsWindowReady() { return }
	ui_frame_init()
	defer ui_frame_close()
	rl.SetTargetFPS(60)
	if !rt_validate_confirm(t) { return }
	index:RT_Index
	defer rc_index_close(&index)
	if !rt_run(t,&index) {
		for !rl.WindowShouldClose() { rt_confirm_card(t,"SIMULATION DOES NOT MATCH / ESC / CLOSE") }
		return
	}
	rl.SetExitKey(.KEY_NULL)
	v:RT_View
	bookmarks:RB_View
	rb_load(t,&bookmarks)
	rt_seek(t,&v,&index,0)
	for !rl.WindowShouldClose() {
		if rl.IsKeyPressed(.ESCAPE) && !bookmarks.renaming { break }
		rt_controls(t,&v,&index,&bookmarks,rl.GetFrameTime())
		rt_draw_view(t,&v,&index,&bookmarks)
	}
}
