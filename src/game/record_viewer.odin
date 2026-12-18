package game

import "core:fmt"
import rp "../replay"
import rl "vendor:raylib"

RT_STRIDE :: 3600
RT_MAX_SEEK :: 8
RT_FRAME_BUDGET :: 192
RT_MAX_MARKS :: RT_LIMIT
RT_Milestone :: union { Device_Event, Water_Event, Rhythm_Event, Cable_Event, Trace_Event, PK_Mixed_Event }
RT_Mark :: struct { frame:int, death,beacon:bool, event:RT_Milestone }
RT_Snapshot :: struct {frame:int,g:Game}
RT_Index :: struct {
	snapshots:[dynamic]RT_Snapshot,
	marks:[dynamic]RT_Mark,
}
RT_Work :: enum {Pending, Good, Bad}
RT_Validation :: struct {
	g:Game,
	rhythm_proof:RR_Proof,
	frame,stride:int,
	state:RT_Work,
}
RT_Seek :: struct {
	g:Game,
	frame,target:int,
	pending,paused:bool,
}
RT_View :: struct {
	g:Game,
	frame:int,
	accum:f32,
	paused, slow:bool,
	// 0 inherits the inline graphics setting. Explicit choices are local to
	// this viewer, never a saved preference or part of replay state.
	world_scale:u8,
	mixed_page:int,
	seek:^RT_Seek,
}

rt_verify_begin :: proc(t:^RT_Tape,job:^RT_Validation,index:^RT_Index,cache:=true) {
	job.frame,job.state=0,.Bad
	job.rhythm_proof={}
	if t==nil || !t.valid || t.n<=0 || t.n>RT_LIMIT || t.n>len(t.data) ||
	   t.stage>=ROOM_COUNT || t.mode>=3 || t.wind_id>RT_WIND_COUNT || t.water_id>RT_TIDE_COUNT || t.rhythm_id>RT_RHYTHM_COUNT || t.cable_id>RT_CABLE_COUNT || t.trace_id>RT_TRACE_COUNT ||
	   (t.challenge.id>0 && !rch_id_ok(t.challenge.id)) || ((t.wind_id>0 || t.water_id>0) && (!t.practice || t.start!=0)) ||
	   (t.water_id>0 && (t.wind_id>0 || t.challenge.id>0 || t.active!=t.n)) || t.active<=0 || t.active>t.n ||
	   !(t.start>=0 && t.start<=86400*7) { return }
	if t.pack!=nil && (!pk_identity_ok(t.pack.layout,t.pack.index) || t.practice || t.start!=0 ||
	   t.active!=t.n || t.challenge.id!=0 || t.wind_id!=0 || t.water_id!=0 || t.rhythm_id!=0 || t.cable_id!=0 || t.trace_id!=0 || t.momentum_id!=0 || t.ferry_id!=0 || !pk_version_for(t.pack.layout,t.pack.index,t.version)) { return }
	if t.rhythm_id>0 && (!t.practice || t.start!=0 || t.active!=t.n || t.wind_id!=0 ||
	   t.water_id!=0 || t.cable_id!=0 || t.challenge.id!=0 || !rt_rhythm_version_ok(int(t.rhythm_id),t.version)) { return }
	if t.cable_id>0 && (!t.practice || t.start!=0 || t.active!=t.n || t.wind_id!=0 ||
	   t.water_id!=0 || t.rhythm_id!=0 || t.challenge.id!=0 || t.version!=rt_cable_hash(int(t.cable_id)) ||
	   !rl_meta_shape(t.cable_meta[:],int(t.cable_id),t.n)) { return }
	if t.trace_id>0 && (!t.practice || t.start!=0 || t.active!=t.n || t.wind_id!=0 ||
	   t.water_id!=0 || t.rhythm_id!=0 || t.cable_id!=0 || t.challenge.id!=0 ||
	   t.version!=rt_trace_hash(int(t.trace_id)) || !rd_meta_shape(t.trace_meta[:],int(t.trace_id),t.n)) { return }
	if t.momentum_id>0 && (t.mode!=u8(Difficulty.Standard) || t.practice || t.start!=0 || t.active!=t.n || t.wind_id!=0 ||
	   t.water_id!=0 || t.rhythm_id!=0 || t.cable_id!=0 || t.trace_id!=0 || t.challenge.id!=0 ||
	   !rm_meta_shape(t.momentum_meta[:],int(t.momentum_id),t.n) ||
	   t.version!=rt_momentum_hash(rt_momentum_scope(t))) { return }
	if t.ferry_id>0 && (t.mode>1 || t.practice || t.start!=0 || t.active!=t.n || t.stage!=0 ||
	   t.wind_id!=0 || t.water_id!=0 || t.rhythm_id!=0 || t.cable_id!=0 || t.trace_id!=0 || t.momentum_id!=0 || t.challenge.id!=0 ||
	   !rf_meta_shape(t.ferry_meta[:],t.ferry_id,t.mode) || t.version!=rt_ferry_hash()) { return }
	rt_start_room(t,&job.g)
	if t.ferry_id>0 && (job.g.ferry_id!=rt_ferry_scope(t) || !rf_initial_matches(&job.g,&t.ferry_meta)) { return }
	if t.momentum_id>0 && (job.g.momentum_id!=rt_momentum_scope(t) || !rm_initial_matches(&job.g,&t.momentum_meta)) { return }
	if t.trace_id>0 && (job.g.trace_id!=int(t.trace_id) || !rd_initial_matches(&job.g,&t.trace_meta)) { return }
	if t.cable_id>0 && (job.g.cable_id!=int(t.cable_id) || !rl_initial_matches(&job.g,&t.cable_meta)) { return }
	if t.rhythm_id>0 && (job.g.rhythm_id!=int(t.rhythm_id) || rr_meta(&job.g)!=t.rhythm_meta) { return }
	job.state=.Pending
	job.stride=max(RT_STRIDE,(t.n+RT_MAX_SEEK-1)/RT_MAX_SEEK)
	if index!=nil {
		rc_index_close(index)
		if cache { index.snapshots=make([dynamic]RT_Snapshot,0,(t.n-1)/job.stride+1) }
	}
}

rt_replay_word :: proc(t:^RT_Tape,g:^Game,i:int) -> bool {
	if g.mode==.Rewinding { finish_rewind(g) }
	return g.mode==.Play && rt_apply(t,g,i)
}

rt_verify_batch :: proc(t:^RT_Tape,job:^RT_Validation,index:^RT_Index,budget:int) -> RT_Work {
	if job.state!=.Pending { return job.state }
	g:=&job.g
	stop:=min(t.n,job.frame+budget) // freeze the Odin range bound before advancing job.frame
	for i in job.frame..<stop {
		if index!=nil && cap(index.snapshots)>0 && i%job.stride==0 {
			assert(len(index.snapshots)<RT_MAX_SEEK)
			append(&index.snapshots,RT_Snapshot{i,g^})
		}
		if g.mode==.Rewinding { finish_rewind(g) }
		s,c:=g.serial,g.level.checkpoint
		if g.mode!=.Play || !rt_apply(t,g,i) { job.state=.Bad; return .Bad }
		if index!=nil && t.rhythm_id>0 { rr_capture(&job.rhythm_proof,g) }
		if index!=nil && (s!=g.serial || c!=g.level.checkpoint) && len(index.marks)<RT_MAX_MARKS {
			append(&index.marks,RT_Mark{frame=i+1,death=s!=g.serial,beacon=c!=g.level.checkpoint})
		}
		job.frame=i+1
	}
	if job.frame<t.n { return .Pending }
	ok:=g.mode==.Review && g.ticks==t.active && rt_state_hash(g)==t.verify && g.rec==nil
	if ok && t.pack!=nil { ok=pk_final_matches(t,g) }
	if ok && t.cable_id>0 { ok=rl_final_matches(t,g) }
	if ok && t.trace_id>0 { ok=rd_final_matches(t,g) }
	if ok && t.momentum_id>0 { ok=rm_final_matches(t,g) }
	if ok && t.ferry_id>0 { ok=rf_final_matches(t,g) }
	if ok && t.challenge.id>0 {
		z:=&t.challenge
		ok=g.challenge.outcome==z.outcome && g.challenge.layout==z.layout && g.challenge.rules==z.rules
		if ok { ok=challenge_terminal(g,z.id,challenge_rules_hash(z.rules),z.outcome) }
	}
	if ok && index!=nil {
		if g.wind_id>0 { rt_insert_wind_marks(t,index,g) }
		if g.water_id>0 { rt_insert_tide_marks(t,index,g) }
		if g.rhythm_id>0 { rt_insert_rhythm_marks(t,index,&job.rhythm_proof) }
		if g.cable_id>0 { rt_insert_cable_marks(t,index,g) }
		if g.trace_id>0 { rt_insert_trace_marks(t,index,g) }
		if g.pack!=nil && g.mixed.enabled { pk_mixed_insert_marks(index,g) }
	}
	job.state=.Good if ok else .Bad
	return job.state
}

rt_run :: proc(t:^RT_Tape,index:^RT_Index,term:^Game=nil) -> bool {
	job:RT_Validation
	rt_verify_begin(t,&job,index)
	ok:=rt_verify_batch(t,&job,index,RT_LIMIT)==.Good
	if ok && term!=nil { term^=job.g }
	return ok
}

// Device rings emit in order; insert after other markers at a shared frame.
rt_insert_mark :: proc(index:^RT_Index,m:RT_Mark) {
	if len(index.marks)>=RT_MAX_MARKS { return }
	n:=len(index.marks)
	append(&index.marks,RT_Mark{})
	i:=n
	for i>0 && index.marks[i-1].frame>m.frame {
		index.marks[i]=index.marks[i-1]
		i-=1
	}
	index.marks[i]=m
}
rt_insert_wind_marks :: proc(t:^RT_Tape,index:^RT_Index,g:^Game) {
	w:RT_Wind_Proof
	rt_wind_events(g,&w)
	for e in w.events[:w.n] {
		at,ok:=rt_active_frame(t,e.tick)
		if ok { rt_insert_mark(index,{frame=at,event=e}) }
	}
}
rt_insert_tide_marks :: proc(t:^RT_Tape,index:^RT_Index,g:^Game) {
	p:RT_Tide_Proof
	rt_tide_events(g,&p)
	for e in p.events[:p.n] {
		// Tide has no practice-reset words: packet index equals active tick.
		if e.tick<=t.n { rt_insert_mark(index,{frame=e.tick,event=e}) }
	}
}

rt_insert_rhythm_marks :: proc(t:^RT_Tape,index:^RT_Index,p:^RR_Proof) {
	// Insert brake markers first at shared ticks, for both event-seek and
	// the two visible caption rows. The quotas have no effect on physics.
	for i in max(0,p.brake_total-RR_BRAKE_CAP)..<p.brake_total {
		e:=p.brakes[i%RR_BRAKE_CAP]
		if e.tick<=t.n { rt_insert_mark(index,{frame=e.tick,event=e}) }
	}
	for i in max(0,p.phase_total-RR_PHASE_CAP)..<p.phase_total {
		e:=p.phases[i%RR_PHASE_CAP]
		if e.tick<=t.n { rt_insert_mark(index,{frame=e.tick,event=e}) }
	}
}

rt_insert_cable_marks :: proc(t:^RT_Tape,index:^RT_Index,g:^Game) {
	p:RL_Proof
	rl_events(g,&p)
	for e in p.events[:p.n] {
		if e.tick<=t.n { rt_insert_mark(index,{frame=e.tick,event=e}) }
	}
}

rt_insert_trace_marks :: proc(t:^RT_Tape,index:^RT_Index,g:^Game) {
	p:RD_Proof
	rd_events(g,&p)
	for e in p.events[:p.n] {
		if e.tick<=t.n { rt_insert_mark(index,{frame=e.tick,event=e}) }
	}
}

rt_apply :: proc(t:^RT_Tape,g:^Game,i:int) -> bool {
	b:=t.data[i]
	if t.ferry_id>0 {
		if !rp.ferry_word(b,t.mode,t.ferry_meta[36]) { return false }
		c:=rec_decode(b&0x3f)
		c.dock=b>>6
		step(g,c)
		return true
	}
	if b==RT_CUE_RESET && rt_has_reset(t) {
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

rt_seek_prepare :: proc(t:^RT_Tape,work:^RT_Seek,index:^RT_Index,frame:int,paused:bool) {
	target:=clamp(frame,0,t.n)
	work.frame,work.target,work.pending,work.paused=0,target,true,paused
	if len(index.snapshots)==0 { rt_start_room(t,&work.g); return }
	n:=len(index.snapshots)-1
	for n>0 && index.snapshots[n].frame>target { n-=1 }
	p:=&index.snapshots[n]
	work.g,work.frame=p.g,p.frame
}

rt_seek_batch :: proc(t:^RT_Tape,v:^RT_View,work:^RT_Seek,budget:int) -> RT_Work {
	if !work.pending { return .Bad }
	stop:=min(work.target,work.frame+budget)
	for i in work.frame..<stop {
		if !rt_replay_word(t,&work.g,i) { work.pending=false; return .Bad }
		work.frame=i+1
	}
	if work.frame<work.target { return .Pending }
	v.g,v.frame,v.accum,v.paused=work.g,work.frame,0,work.paused
	v.mixed_page=0
	if rt_optical_view(&v.g) && v.frame<t.n {
		// Snapshot Games borrow the disposable Pack session. A past
		// frame must not retain a previously reconstructed clear.
		s:=v.g.pack
		s.portal,s.last,s.cleared[s.index]=false,{},false
	}
	work.pending=false
	return .Good
}

rt_seek :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,frame:int) {
	work:RT_Seek
	rt_seek_prepare(t,&work,index,frame,v.paused)
	_ = rt_seek_batch(t,v,&work,RT_LIMIT)
}

rt_request_seek :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,frame:int,paused:=true) {
	if v.seek==nil { v.seek=new(RT_Seek) }
	rt_seek_prepare(t,v.seek,index,frame,paused)
	// Commit cached/few frames immediately; long targets leave the displayed
	// Game, clock, pause mode and bookmark label untouched until completed.
	_ = rt_seek_batch(t,v,v.seek,RT_FRAME_BUDGET)
}

rt_is_seeking :: proc(v:^RT_View) -> bool { return v.seek!=nil && v.seek.pending }
rt_cancel_seek :: proc(v:^RT_View) {
	if rt_is_seeking(v) { v.seek.pending=false }
}
rt_view_close :: proc(v:^RT_View) {
	if v.seek!=nil { free(v.seek); v.seek=nil }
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
	if v.g.mode==.Play && v.frame<t.n { rt_apply(t,&v.g,v.frame); v.frame+=1; v.mixed_page=0 }
}

rt_validate_confirm :: proc(t:^RT_Tape) -> bool {
	rt_confirm_card(t,"ENTER / WATCH      ESC / CLOSE")
	for !rl.WindowShouldClose() {
		if rl.IsKeyPressed(.ENTER) { return true }
		rt_confirm_card(t,"ENTER / WATCH      ESC / CLOSE")
	}
	return false
}

rt_display_room_vi :: proc(t:^RT_Tape) -> string {
	if t.pack!=nil {
		if pk_optical_room(t.pack.layout,t.pack.index) { return "Phát lại đúng gói màn quang" }
		return "Phát lại gói màn đã kiểm chứng"
	}
	if t.challenge.id>0 { return rch_heading(&t.challenge) }
	if t.ferry_id>0 { return ferry_title_vi(rt_ferry_scope(t)) }
	if t.momentum_id>0 { return momentum_title_vi(rt_momentum_scope(t)) }
	if t.trace_id>0 { return rt_trace_name(int(t.trace_id)) }
	if t.cable_id>0 { a:=CABLE_NAMES_VI; return a[clamp(int(t.cable_id),1,len(a))-1] }
	if t.rhythm_id>0 { a:=RHYTHM_NAMES_VI; return a[clamp(int(t.rhythm_id),1,len(a))-1] }
	if t.water_id>0 { a:=WATER_ROOM_VI; return a[clamp(int(t.water_id),1,len(a))-1] }
	if t.wind_id>0 { a:=STATION_NAMES_VI; return a[clamp(int(t.wind_id),1,len(a))-1] }
	a:=JOURNEY_CAMPAIGN_VI
	return a[clamp(int(t.stage),0,len(a)-1)]
}

rt_display_hint_vi :: proc(h:string)->string {
	switch h {
	case "ENTER / WATCH      ESC / CLOSE": return "Enter / Xem      Esc / Đóng"
	case "REPLAY REJECTED OR CHANGED / ESC / CLOSE": return "Không nhận bản phát lại hoặc tệp đã đổi / Esc đóng"
	case "SIMULATION DOES NOT MATCH / ESC / CLOSE": return "Mô phỏng không khớp / Esc đóng"
	}
	return h
}

rt_confirm_card :: proc(t:^RT_Tape, hint:string) {
	ui_frame_begin()
	defer ui_frame_end()
	rl.ClearBackground(INK)
	draw_scenery(0,0,int(t.stage))
	block(168,131,944,439,alpha(INK,240))
	ui_face_center("Replay details","Chi tiết bản phát lại",W/2,168,4.3,LIGHT)
	rooms:=ROOMS
	heading:=rt_trace_name(int(t.trace_id)) if t.trace_id>0 else rt_cable_name(int(t.cable_id)) if t.cable_id>0 else rt_rhythm_name(int(t.rhythm_id)) if t.rhythm_id>0 else rt_tide_name(int(t.water_id)) if t.water_id>0 else rt_scope_name(int(t.wind_id)) if t.wind_id>0 else rooms[t.stage]
	if t.challenge.id>0 { heading=rch_heading(&t.challenge) }
	if t.ferry_id>0 { heading=ferry_title(rt_ferry_scope(t)) }
	if t.momentum_id>0 { heading=momentum_title(rt_momentum_scope(t)) }
	if t.pack!=nil { heading="EXACT OPTICAL PACK REPLAY" if pk_optical_room(t.pack.layout,t.pack.index) else "EXACT PACK REPLAY" }
	ui_face_center(heading,rt_display_room_vi(t),W/2,247,2.8,TEAL)
	buf:[120]u8
	difficulty:=[3]string{"STANDARD","ASSIST","HARD"}
	label:="AFTERIMAGE" if t.trace_id>0 else "CABLE" if t.cable_id>0 else "RHYTHM" if t.rhythm_id>0 else "TIDE" if t.water_id>0 else "STATION" if t.wind_id>0 else "PRACTICE" if t.practice else "CAMPAIGN"
	if t.momentum_id>0 { label="MOMENTUM WORKS" }
	if t.ferry_id>0 { label="SWITCHING STATION"; difficulty[t.mode]="DUO" if t.mode==1 else "SOLO" }
	room:=rt_scope_room(t)
	descr:=fmt.bprintf(buf[:],"ROOM %d / %s / %s / %d INPUT FRAMES",room,label,difficulty[t.mode],t.n)
	if t.valid { descr=fmt.bprintf(buf[:],"ROOM %d / %s / %s / %.2f ACTIVE S",room,label,difficulty[t.mode],f32(t.active)*STEP) }
	if t.challenge.id>0 {
		z:=&t.challenge
		status:="CLAIM PASS / RECHECK ON OPEN" if z.outcome.passed else "CLAIM FAIL / RECHECK ON OPEN"
		descr=fmt.bprintf(buf[:],"%s / %.2f ACTIVE S / RULES %016X",status,f32(t.active)*STEP,challenge_rules_hash(z.rules))
	}
	if t.pack!=nil {
		prefix:u64
		for b in t.pack.layout.identity[:6] { prefix=(prefix<<8)|u64(b) }
		descr=fmt.bprintf(buf[:],"STAGE %d/%d / %s / %d INPUTS / PACK %012X",
			t.pack.index+1,t.pack.layout.count,difficulty[t.mode],t.n,prefix)
	}
	vi_label:="Chiến dịch"
	if t.practice { vi_label="Luyện tập" }
	if t.wind_id>0 { vi_label="Ga Gió" }
	if t.water_id>0 { vi_label="Trạm Thủy Triều" }
	if t.rhythm_id>0 { vi_label="Đài Nhịp" }
	if t.cable_id>0 { vi_label="Ga Cáp" }
	if t.trace_id>0 { vi_label="Dấu Vọng" }
	if t.momentum_id>0 { vi_label="Xưởng Quán Tính" }
	vibuf:[156]u8
	vi:=fmt.bprintf(vibuf[:],"Màn %d / %s / %s / %d bước",room,vi_label,ui_difficulty_vi(Difficulty(t.mode)),t.n)
	if t.valid { vi=fmt.bprintf(vibuf[:],"Màn %d / %s / %s / %.2f giây chơi",room,vi_label,ui_difficulty_vi(Difficulty(t.mode)),f32(t.active)*STEP) }
	if t.ferry_id>0 { vi=fmt.bprintf(vibuf[:],"Ga Đổi Bến %d / %s / %d bước",room,"Hai vai" if t.mode==1 else "Một vai",t.n) }
	if t.pack!=nil { vi=fmt.bprintf(vibuf[:],"Màn %d/%d / %s / %d thao tác",t.pack.index+1,t.pack.layout.count,ui_difficulty_vi(Difficulty(t.mode)),t.n) }
	if t.challenge.id>0 { vi="Khi mở sẽ kiểm tra lại kết quả và điều kiện thử thách" }
	ui_face_center(descr,vi,W/2,292,2.0,LIGHT)
	version_text:="MATCHED OPTICAL ROOM / ENGINE" if t.trace_id>0 else "MATCHED CABLE ROOM / ENGINE" if t.cable_id>0 else "MATCHED RHYTHM ROOM / PERIOD SNAPSHOT" if t.rhythm_id>0 else "MATCHED TIDE LAYOUT / VERSION" if t.water_id>0 else "ACCEPTED STATION VERSION" if t.wind_id>0 else "MATCHED SIMULATION VERSION" if t.version==rec_sim_checksum() else "COMPATIBLE EARLIER REPLAY VERSION"
	checksum:=fmt.bprintf(buf[:],"%s %016X",version_text,t.version)
	if t.challenge.id>0 {
		checksum=fmt.bprintf(buf[:],"%s %016X / ENGINE %016X",
			"EXACT LAYOUT" if t.valid else "CLAIMED LAYOUT",t.challenge.layout,t.version)
	}
	if t.ferry_id>0 { checksum=fmt.bprintf(buf[:],"DOCK LAYOUT %016X / ENGINE %016X",rt_get64(t.ferry_meta[:],0),t.version) }
	if t.momentum_id>0 { checksum=fmt.bprintf(buf[:],"MATERIALS %016X / ENGINE %016X",rt_get64(t.momentum_meta[:],0),t.version) }
	if t.trace_id>0 { checksum=fmt.bprintf(buf[:],"OPTICAL LAYOUT %016X / ENGINE %016X",rt_get64(t.trace_meta[:],0),t.version) }
	if t.cable_id>0 {
		checksum=fmt.bprintf(buf[:],"CABLE GEOMETRY %016X / ENGINE %016X",rt_get64(t.cable_meta[:],0),t.version)
	}
	if t.pack!=nil {
		r:=&t.pack.layout.rooms[t.pack.index]
		checksum=fmt.bprintf(buf[:],"MATCHED ROOM %016X / ENGINE %016X",editor_checksum(&r.board),t.version)
	}
	verify_vi:=fmt.bprintf(vibuf[:],"Mã mô phỏng %016X",t.version)
	if t.ferry_id>0 { verify_vi=fmt.bprintf(vibuf[:],"Bố cục bến %016X / Mô phỏng %016X",rt_get64(t.ferry_meta[:],0),t.version) }
	if t.momentum_id>0 { verify_vi=fmt.bprintf(vibuf[:],"Chất sàn %016X / Mô phỏng %016X",rt_get64(t.momentum_meta[:],0),t.version) }
	if t.trace_id>0 { verify_vi=fmt.bprintf(vibuf[:],"Bố cục quang %016X / Mô phỏng %016X",rt_get64(t.trace_meta[:],0),t.version) }
	if t.cable_id>0 { verify_vi=fmt.bprintf(vibuf[:],"Bố cục cáp %016X / Mô phỏng %016X",rt_get64(t.cable_meta[:],0),t.version) }
	ui_face_center(checksum,verify_vi,W/2,350,1.85,GOLD)
	ui_face_center("Input checksum checked / View only / No save changes" if t.valid else
		"Header and size checked / Inputs not opened",
		"Đã đối chiếu thao tác / Chỉ xem / Không đổi dữ liệu lưu" if t.valid else
		"Đã kiểm tra đầu tệp và kích thước / Chưa đọc thao tác",W/2,400,1.82,TEAL)
	ui_face_center(hint,rt_display_hint_vi(hint),W/2,472,2.05,LIGHT)
}

rt_mixed_color :: proc(f:PK_Mixed_Family) -> rl.Color {
	switch f {
	case .Wind: return GOLD
	case .Water: return rl.Color{111,192,255,255}
	case .Rhythm: return rl.Color{217,155,250,255}
	case .Cable: return TEAL
	case .Arbitration: return LIGHT
	case .Optical: return rl.Color{247,180,112,255}
	}
	return LIGHT
}

RT_MIXED_ROWS :: 5
rt_optical_view :: proc(g:^Game) -> bool {
	return g.pack!=nil && g.mixed.enabled && g.trace.layout.zone_count>0
}
rt_mixed_pages :: proc(index:^RT_Index,frame:int) -> int {
	n:=0
	for m in index.marks {
		if m.frame>frame { break }
		if m.frame==frame {
			if _,ok:=m.event.(PK_Mixed_Event); ok { n+=1 }
		}
	}
	return max(1,(n+RT_MIXED_ROWS-1)/RT_MIXED_ROWS)
}

rt_view_scale :: proc(v:^RT_View) -> u8 {
	return v.world_scale if world_scale_valid(v.world_scale) else world_scale_view()
}

rt_cycle_view_scale :: proc(v:^RT_View) {
	switch rt_view_scale(v) {
	case 100: v.world_scale=75
	case 75: v.world_scale=50
	case: v.world_scale=100
	}
}

rt_draw_view :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,b:^RB_View=nil) {
	ui_frame_begin()
	defer ui_frame_end()
	rt_draw_scene(t,v,index,b)
}

rt_draw_scene :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,b:^RB_View=nil,inline:=false) {
	g:=&v.g
	scaled:=ui_world_begin(rt_view_scale(v))
	rl.ClearBackground(INK)
	draw_scenery(g.time,g.scroll,g.stage)
	world(g,low_detail=scaled)
	ui_world_end(scaled)
	if scaled { draw_world_critical(g) }

	// Timeline, captions, control hints and modal messages have the same
	// full-resolution target as the normal HUD, regardless of the world.
	block(0,0,W,101,alpha(INK,233))
	ui_label("Offline replay","Phát lại ngoại tuyến",34,25,2.5,TEAL)
	ui_face_center("View only / No save changes","Chỉ xem / Không đổi dữ liệu lưu",W/2,27,1.94,LIGHT)
	buf:[80]u8
	position:=fmt.bprintf(buf[:],"%.2f / %.2f S",f32(g.ticks)*STEP,f32(t.active)*STEP)
	ui_label(position,position,1002,27,1.9,GOLD)
	state,state_vi:="Speed 1x","Tốc độ 1x"
	if v.slow { state,state_vi="Slow 1/4x","Chậm 1/4x" }
	if v.paused { state,state_vi="Paused / Fixed steps","Tạm dừng / Từng bước" }
	ui_label(state,state_vi,36,60,1.5,GOLD)
	scale_label:=fmt.bprintf(buf[:],ui_words("F7 / World %d%%","F7 / Cảnh %d%%"),world_scale_actual())
	ui_label(scale_label,scale_label,1002,60,1.5,GOLD)
	optical:=rt_optical_view(g)
	if len(index.marks)>0 {
		help,vi:="Red / Death      Teal / Checkpoint","Đỏ / Mất mạng     Xanh / Mốc lưu"
		if g.wind_id>0 { help,vi="Red death / Teal beacon / Gold collapse / White carry","Đỏ mất mạng / Xanh mốc lưu / Vàng bục sụp / Trắng chở bóng" }
		if g.water_id>0 { help,vi="Red death / Teal beacon / Gold valve / White float","Đỏ mất mạng / Xanh mốc lưu / Vàng van / Trắng bóng nổi" }
		if g.rhythm_id>0 { help,vi="Gold phase / White brake / T: active tick","Vàng đổi pha / Trắng phanh / T: nhịp đang chơi" }
		if g.cable_id>0 { help,vi="Teal grip / Gold branch / White release","Xanh bám cáp / Vàng rẽ nhánh / Trắng buông" }
		if g.trace_id>0 { help,vi="Teal create / Violet playback / Gold sensor","Xanh tạo dấu / Tím phát / Vàng cảm biến" }
		if g.pack!=nil && g.mixed.enabled { help,vi="Wind / Water / Rhythm / Cable / Selection","Gió / Nước / Nhịp / Cáp / Lựa chọn" }
		if optical { help,vi="Wind / Water / Rhythm / Cable / Selection / Optical","Gió / Nước / Nhịp / Cáp / Lựa chọn / Quang" }
		ui_face_center(help,vi,W/2,64,1.49,LIGHT)
	}
	track:=f32(W-48)
	block(24,88,track,4,SLATE)
	block(24,88,track*f32(v.frame)/f32(max(t.n,1)),4,TEAL)
	last,last_device:=-1,-1
	for m in index.marks {
		x:=24+int(track*f32(m.frame)/f32(max(t.n,1)))
		if e,mixed:=m.event.(PK_Mixed_Event); mixed {
			y:=f32(68+4*(int(e.family)-1))
			dx:=f32(0)
			color:=rt_mixed_color(e.family)
			if optical {
				y=f32(69+3*(int(e.family)-1))
				if e.family==.Optical {
					q:=pk_opt_event(e)
					if q.kind==.Activate { dx=-2 }
					else if q.kind==.Gate_Open || q.kind==.Gate_Close { dx=2 }
					color=rd_color(q)
				}
			}
			block(f32(x)-1+dx,y,3,3,color)
		} else if d,wind:=m.event.(Device_Event); wind {
			if x==last_device { continue }
			last_device=x
			block(f32(x)-1,77,3,9,GOLD if d.kind==.Collapse else LIGHT)
		} else if e,tide:=m.event.(Water_Event); tide {
			block(f32(x)-1,74,3,10,rt_tide_color(e))
		} else if e,rhythm:=m.event.(Rhythm_Event); rhythm {
			y:=f32(76)
			if rr_brake(e) { y=70 }
			block(f32(x)-1,y,3,10,rr_color(e))
		} else if e,trace:=m.event.(Trace_Event); trace {
			y:=f32(68+4*clamp(e.channel,0,3))
			// Playback, sensor and gate commonly share a tick. Keep all
			// three distinguishable instead of painting over the sensor.
			dx:=f32(0)
			if e.kind==.Activate { dx=-2 }
			else if e.kind==.Gate_Open || e.kind==.Gate_Close { dx=2 }
			block(f32(x)+dx,y,2,4,rd_color(e))
		} else if e,cable:=m.event.(Cable_Event); cable {
			y:=f32(76)
			if e.kind==.Branch { y=69 }
			block(f32(x)-1,y,3,10,rl_color(e))
		} else {
			if x==last { continue }
			last=x
			block(f32(x)-1,83,3,14,HOT if m.death else TEAL)
		}
	}
	mixed_trace:=g.pack!=nil && g.mixed.enabled
	if g.wind_id>0 || g.water_id>0 || g.rhythm_id>0 || g.cable_id>0 || g.trace_id>0 || mixed_trace {
		shown,passed:=0,0
		page:=0
		if optical { page=clamp(v.mixed_page,0,rt_mixed_pages(index,v.frame)-1) }
		cap_rows:=RT_MIXED_ROWS if mixed_trace || g.trace_id>0 else 2
		for m in index.marks {
			if m.frame!=v.frame { continue }
			if shown==cap_rows { break }
			caption:string
			color:=LIGHT
			if e,mixed:=m.event.(PK_Mixed_Event); mixed {
				caption=pk_mixed_caption(e,buf[:])
				color=rt_mixed_color(e.family)
				if e.family==.Optical { color=rd_color(pk_opt_event(e)) }
			} else if d,wind:=m.event.(Device_Event); wind {
				caption=rt_device_caption(d,buf[:])
				if d.kind==.Collapse { color=GOLD }
			} else if e,tide:=m.event.(Water_Event); tide {
				caption=rt_tide_caption(e,buf[:])
				color=rt_tide_color(e)
			} else if e,rhythm:=m.event.(Rhythm_Event); rhythm {
				caption=rr_caption(e,buf[:])
				color=rr_color(e)
			} else if e,trace:=m.event.(Trace_Event); trace {
				caption=rd_caption(e,buf[:])
				color=rd_color(e)
			} else if e,cable:=m.event.(Cable_Event); cable {
				caption=rl_caption(e,buf[:])
				color=rl_color(e)
			}
			if caption!="" {
				passed+=1
				if passed<=page*RT_MIXED_ROWS { continue }
				y:=f32(131+shown*28)
				block(340,y-5,600,23,alpha(INK,230))
				if mixed_trace || g.trace_id>0 { ui_face_center(caption,caption,W/2,y,1.55,color) }
				else { center_text(caption,W/2,y,1.55,color) }
				shown+=1
			}
		}
	}
	if optical {
		pages:=rt_mixed_pages(index,v.frame)
		if pages>1 {
			page:=clamp(v.mixed_page,0,pages-1)
			note:=fmt.bprintf(buf[:],ui_words("Ordered events / Up Down / Page %d of %d","Thứ tự mốc / Lên xuống / Trang %d trên %d"),page+1,pages)
			block(340,272,600,23,alpha(INK,230))
			ui_face_center(note,note,W/2,276,1.48,LIGHT)
		}
	}

	block(0,H-65,W,65,alpha(INK,230))
	if v.frame==t.n {
		finish,vi:="Finish verified       Enter / Watch again","Đã kiểm chứng đích       Enter / Xem lại"
		if t.challenge.id>0 {
			finish="REPLAY MATCHED / CHALLENGE PASSED LOCALLY" if t.challenge.outcome.passed else
				"REPLAY MATCHED / CHALLENGE CONDITIONS MISSED"
			vi="Phát lại khớp / Đạt thử thách" if t.challenge.outcome.passed else "Phát lại khớp / Chưa đủ điều kiện thử thách"
		}
		ui_face_center(finish,vi,W/2,H-51,1.95,TEAL)
	} else {
		ui_face_center("P Pause / . Step / S Slow / Enter Skip rewind","P Tạm dừng / . Từng bước / S Chậm / Enter Bỏ qua tua",W/2,H-51,1.95,LIGHT)
	}
	controls:="LEFT RIGHT JUMP EVENTS     BACKSPACE RETURN" if inline else "LEFT RIGHT JUMP EVENTS     ESC CLOSE"
	vi_control:="Trái phải / Đến mốc     Backspace / Quay lại" if inline else "Trái phải / Đến mốc     Esc / Đóng"
	if rt_is_seeking(v) { controls,vi_control="Cancel keeps the current frame","Hủy để giữ nguyên khung hiện tại" }
	ui_face_center(controls,vi_control,W/2,H-26,1.78,LIGHT)
	rb_ui(t,b,track)
	if rt_is_seeking(v) {
		block(328,106,624,43,alpha(INK,239))
		work:=v.seek
		info:=fmt.bprintf(buf[:],ui_words("Seeking %d / %d frames    Esc / Cancel","Đang tìm %d / %d khung    Esc / Hủy"),work.frame,work.target)
		ui_face_center(info,info,W/2,123,1.68,GOLD)
	}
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
	if rt_is_seeking(v) && (rl.IsKeyPressed(.ESCAPE) || rl.IsKeyPressed(.BACKSPACE)) {
		rt_cancel_seek(v)
		return
	}
	// Consume this graphics-only action before advancing a pending seek or
	// the displayed frame. Existing Esc/Backspace cancellation is unchanged.
	if rl.IsKeyPressed(.F7) && !rl.IsKeyDown(.LEFT_CONTROL) && !rl.IsKeyDown(.RIGHT_CONTROL) &&
	   (b==nil || !b.renaming) {
		rt_cycle_view_scale(v)
		return
	}
	if rt_is_seeking(v) {
		_ = rt_seek_batch(t,v,v.seek,RT_FRAME_BUDGET)
		return
	}
	if b!=nil && rb_handle(t,v,index,b) { return }
	_, keys:=ui_controls(&v.g,false)
	if keys.confirm && v.frame==t.n { rt_request_seek(t,v,index,0,false) }
	if rl.IsKeyPressed(.P) { v.paused=!v.paused; v.accum=0 }
	if rl.IsKeyPressed(.S) { v.slow=!v.slow; v.accum=0 }
	if rt_optical_view(&v.g) {
		pages:=rt_mixed_pages(index,v.frame)
		move:=int(rl.IsKeyPressed(.DOWN))-int(rl.IsKeyPressed(.UP))
		if pages>1 && move!=0 {
			v.mixed_page=clamp(v.mixed_page+move,0,pages-1)
			v.paused=true
			return
		}
	}

	dir:=int(rl.IsKeyPressed(.RIGHT))-int(rl.IsKeyPressed(.LEFT))
	if dir!=0 {
		frame:=rt_event_target(index,v.frame,dir)
		if frame>=0 { rt_request_seek(t,v,index,frame); return }
	}
	if keys.skip && v.g.mode==.Rewinding { finish_rewind(&v.g) }
	if rl.IsKeyPressed(.PERIOD) { v.paused=true; v.accum=0; rt_fixed_frame(t,v) }
	rt_advance(t,v,dt)
}

rt_view :: proc(t:^RT_Tape,path:string="",preview:^RT_File_Stamp=nil,pack_preview:^PK_Header=nil) {
	if !ui_settings_loaded { ui_settings_state,ui_settings_loaded=ui_default_settings(),true }
	rl.SetConfigFlags({.WINDOW_RESIZABLE,.MSAA_4X_HINT})
	rl.InitWindow(W,H,"REWIND / OFFLINE REPLAY")
	defer rl.CloseWindow()
	if !rl.IsWindowReady() { return }
	ui_frame_init()
	defer ui_frame_close()
	perf_apply_cap()
	if !rt_validate_confirm(t) { return }
	if preview!=nil || pack_preview!=nil {
		details:=t^
		err:=pk_load(path,t,t.pack,pack_preview) if pack_preview!=nil else rt_load(path,t,preview)
		if err!="" {
			fmt.eprintln("Replay rejected:",err)
			// Keep the preflight labels truthful if the file changed on disk.
			for !rl.WindowShouldClose() { rt_confirm_card(&details,"REPLAY REJECTED OR CHANGED / ESC / CLOSE") }
			return
		}
	}
	index:RT_Index
	defer rc_index_close(&index)
	job:=new(RT_Validation)
	defer free(job)
	rt_verify_begin(t,job,&index)
	buf:[96]byte
	for !rl.WindowShouldClose() && job.state==.Pending {
		rt_confirm_card(t,fmt.bprintf(buf[:],ui_words("Checking exact finish %d / %d  Esc / Close","Đang kiểm chứng đích %d / %d  Esc / Đóng"),job.frame,t.n))
		_ = rt_verify_batch(t,job,&index,RT_FRAME_BUDGET)
	}
	if job.state!=.Good {
		for !rl.WindowShouldClose() { rt_confirm_card(t,"SIMULATION DOES NOT MATCH / ESC / CLOSE") }
		return
	}
	rl.SetExitKey(.KEY_NULL)
	v:=RT_View{world_scale=100}
	defer rt_view_close(&v)
	bookmarks:RB_View
	marks:^RB_View
	if t.pack==nil && t.momentum_id==0 && t.ferry_id==0 { rb_load(t,&bookmarks); marks=&bookmarks }
	rt_seek(t,&v,&index,0)
	for !rl.WindowShouldClose() {
		if rl.IsKeyPressed(.ESCAPE) && !bookmarks.renaming && !rt_is_seeking(&v) { break }
		rt_controls(t,&v,&index,marks,rl.GetFrameTime())
		rt_draw_view(t,&v,&index,marks)
	}
}
