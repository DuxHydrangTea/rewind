package game

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

RC_Kind :: enum {Closed, Replay, Compare, Opening}
RC_Load :: enum {Empty, Preview, Checking, Ready, Invalid}

RC_Lane :: struct {
	tape:RT_Tape,
	source:^RT_Tape, // borrowed from the finished run, never freed by the panel
	stamp:RT_File_Stamp,
	path:string,
	index:RT_Index,
	state:RC_Load,
	echoes,rewinds:int,
	input:[64]u8,
	event_time:[128]int,
}
RC_Panel :: struct {
	mode,back:RC_Kind,
	idx:RT_Index,
	view:RT_View,
	tape:^RT_Tape,
	marks:RB_View,
	lane:[2]RC_Lane,
	job:^RT_Validation,
	error:string,
	selected,at,frame:int,
}
rc_index_close :: proc(i:^RT_Index) {
	delete(i.marks); delete(i.snapshots); i^={}
}
rc_lane_close :: proc(l:^RC_Lane) {
	rc_index_close(&l.index)
	delete(l.path)
	delete(l.tape.data)
	l^={}
}
rc_panel_close :: proc(r:^Run_Recorder) {
	p:=r.rec_panel
	if p==nil { return }
	rc_index_close(&p.idx)
	rt_view_close(&p.view)
	for &lane in p.lane { rc_lane_close(&lane) }
	if p.job!=nil { free(p.job) }
	free(p)
	r.rec_panel=nil
}
rc_panel :: proc(r:^Run_Recorder) -> ^RC_Panel {
	if r.rec_panel==nil { r.rec_panel=new(RC_Panel) }
	return r.rec_panel
}
rc_job :: proc(p:^RC_Panel) -> ^RT_Validation {
	if p.job==nil { p.job=new(RT_Validation) }
	return p.job
}
rc_lane_tape :: proc(l:^RC_Lane) -> ^RT_Tape { return l.source if l.source!=nil else &l.tape }

rc_lane_storage :: proc(stage,mode,route:int,practice:bool,version:=u64(0)) -> (string,string) {
	dir:=rs_profile_dir(practice)
	defer delete(dir)
	if dir=="" { return "","" }
	base:=fmt.aprintf("%s/timelines",dir)
	return base,fmt.aprintf("%s/r%d-m%d-%016x-lane%d.rewind",base,stage+1,mode,rec_sim_checksum() if version==0 else version,route)
}

rc_archive_route :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	if !r.persist || !t.valid || g.wind_id!=0 || g.water_id!=0 || g.rhythm_id!=0 || g.cable_id!=0 || g.trace_id!=0 || g.stage!=3 { return }
	dir,path:=rc_lane_storage(g.stage,int(g.difficulty),int(g.route_high),g.practice)
	defer delete(dir); defer delete(path)
	if dir=="" { return }
	if e:=os.mkdir_all(dir,{.Read_User,.Write_User,.Execute_User}); e!=nil && e!=.Exist { return }
	// Do not replace a foreign, corrupt, or mismatched file in this slot.
	if info,e:=os.lstat(path,context.allocator); e==nil {
		os.file_info_delete(info,context.allocator)
		old:=new(RT_Tape)
		defer free(old)
		defer { delete(old.data) }
		if rt_load(path,old)!="" || old.stage!=t.stage || old.mode!=t.mode || old.practice!=t.practice || !rt_replay_verify(old) { return }
	} else if e!=.Not_Exist { return }
	h:=rt_header(t)
	rs_replace(dir,path,h[:],t.data[:t.n])
}
// Known route slots only. Entering this list never decodes both tapes.
rc_prepare_lane :: proc(r:^Run_Recorder,l:^RC_Lane,route:int) {
	if l.state!=.Empty { return }
	if r.tape.valid && int(r.notes.report.high)==route {
		l.source,l.state=&r.tape,.Preview
		return
	}
	for version in ([9]u64{0,RT_LAN10_HASH,RT_LAN8_HASH,RT_LAN7_HASH,RT_LAN6_HASH,RT_LAN4_HASH,RT_LAN3_HASH,RT_LAN2_HASH,RT_LAN1_HASH}) {
		dir,path:=rc_lane_storage(r.stage,r.mode,route,r.practice,version)
		defer delete(dir)
		if path=="" { return }
		if info,e:=os.lstat(path,context.allocator); e==nil {
			os.file_info_delete(info,context.allocator)
			l.path=path
			t:=&l.tape
			if rt_probe(path,t,&l.stamp)!="" || t.stage!=u8(r.stage) || t.mode!=u8(r.mode) ||
				t.practice!=r.practice || t.wind_id!=0 || t.water_id!=0 || t.rhythm_id!=0 || t.cable_id!=0 || t.trace_id!=0 || t.challenge.id!=0 { l.state=.Invalid }
			else { l.state=.Preview }
			return
		} else if e!=.Not_Exist { l.path,l.state=path,.Invalid; return }
		delete(path)
	}
	l.state=.Invalid
}

rc_begin_lane :: proc(p:^RC_Panel,l:^RC_Lane) {
	t:=rc_lane_tape(l)
	if l.source==nil && rt_load(l.path,t,&l.stamp)!="" {
		delete(l.tape.data)
		l.tape.data=nil
		l.state=.Invalid
		return
	}
	l.state=.Checking
	rt_verify_begin(t,rc_job(p),&l.index,false)
}

rc_lane_tick :: proc(p:^RC_Panel,l:^RC_Lane,route:int) {
	t:=rc_lane_tape(l)
	status:=rt_verify_batch(t,p.job,&l.index,RT_FRAME_BUDGET)
	if status==.Pending { return }
	state:=&p.job.g
	if status!=.Good || int(state.route_high)!=route { l.state=.Invalid; return }
	l.state,l.echoes,l.rewinds=.Ready,state.serial,state.rewinds
	// Draw condensed immutable strips instead of decoding the tape every frame.
	for col in 0..<len(l.input) {
		start:=t.n*col/len(l.input)
		stop:=max(start+1,t.n*(col+1)/len(l.input))
		for c in t.data[start:min(t.n,stop)] {
			if c&3!=0 { l.input[col]|=1 }
			if c&4!=0 { l.input[col]|=2 }
			if c&48!=0 || c==RT_CUE_RESET { l.input[col]|=4 }
		}
	}
	active,mark:=0,0
	for byte,i in t.data[:t.n] {
		if byte!=RT_CUE_RESET { active+=1 }
		if mark>=len(l.index.marks) || mark>=len(l.event_time) { break }
		if l.index.marks[mark].frame==i+1 { l.event_time[mark]=active; mark+=1 }
	}
}

rc_open :: proc(r:^Run_Recorder,t:^RT_Tape,active:int,back:RC_Kind) -> bool {
	at,ok:=rt_active_frame(t,active)
	if !ok { return false }
	p:=rc_panel(r)
	p.mode,p.back,p.tape,p.frame=.Opening,back,t,at
	p.error=""
	rt_verify_begin(t,rc_job(p),&p.idx)
	return true
}

rc_open_tick :: proc(r:^Run_Recorder,p:^RC_Panel) {
	status:=rt_verify_batch(p.tape,p.job,&p.idx,RT_FRAME_BUDGET)
	if status==.Pending { return }
	if status!=.Good {
		rc_index_close(&p.idx)
		p.mode,p.error=p.back,"REPLAY DOES NOT MATCH ITS FINISH"
		if p.back==.Closed { r.notes.export_label=p.error }
		return
	}
	p.mode=.Replay
	p.view.paused,p.view.slow=true,false
	rt_seek(p.tape,&p.view,&p.idx,0)
	rt_request_seek(p.tape,&p.view,&p.idx,p.frame)
	rb_load(p.tape,&p.marks)
}

rc_compare_open :: proc(r:^Run_Recorder) {
	p:=rc_panel(r)
	for &l in p.lane { rc_lane_close(&l) }
	p.mode,p.selected,p.at,p.error=.Compare,int(r.notes.report.high),0,""
	rc_prepare_lane(r,&p.lane[p.selected],p.selected)
}

rc_panel_input :: proc(r:^Run_Recorder) -> bool {
	p:=r.rec_panel
	if p==nil || p.mode==.Closed { return false }
	if p.mode==.Opening {
		if rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressed(.ESCAPE) {
			p.mode=p.back
			rc_index_close(&p.idx)
			r.review_block=true
		} else { rc_open_tick(r,p) }
		return true
	}
	if p.mode==.Replay {
		if !p.marks.renaming && !rt_is_seeking(&p.view) && rl.IsKeyPressed(.BACKSPACE) {
			p.mode=p.back
			rc_index_close(&p.idx)
			r.review_block=true
			return true
		}
		rt_controls(p.tape,&p.view,&p.idx,&p.marks,rl.GetFrameTime())
		return true
	}
	l:=&p.lane[p.selected]
	if l.state==.Checking {
		if rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressed(.ESCAPE) {
			rc_index_close(&l.index)
			delete(l.tape.data)
			l.tape.data=nil
			l.state=.Preview
		} else { rc_lane_tick(p,l,p.selected) }
		return true
	}
	if rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressed(.F10) { p.mode=.Closed; r.review_block=true; return true }
	if rl.IsKeyPressed(.UP) || rl.IsKeyPressed(.DOWN) {
		p.selected=1-p.selected
		l=&p.lane[p.selected]
		rc_prepare_lane(r,l,p.selected)
		p.error=""
	}
	t:=rc_lane_tape(l)
	n:=t.active if l.state==.Ready else 0
	delta:=int(rl.IsKeyPressed(.RIGHT))-int(rl.IsKeyPressed(.LEFT))
	p.at=clamp(p.at+delta*60,0,n)
	if rl.IsKeyPressed(.ENTER) {
		if l.state==.Preview { rc_begin_lane(p,l) }
		else if l.state==.Ready {
			if l.source==nil {
				current:RT_File_Stamp
				peek:RT_Tape
				if rt_probe(l.path,&peek,&current)!="" || current!=l.stamp {
					rc_lane_close(l)
					rc_prepare_lane(r,l,p.selected)
					p.error="ARCHIVE CHANGED / PREVIEW REFRESHED"
					return true
				}
			}
			rc_open(r,t,p.at,.Compare)
		}
	}
	return true
}
rc_draw_lane :: proc(l:^RC_Lane,route:int,y,span:f32,chosen:bool,at:int,checking:int) {
	color:=TEAL if route==0 else GOLD
	rn_panel(55,y,1170,174,"LOW GAP" if route==0 else "HIGH FERRY")
	if chosen { label("SELECTED",1040,y+15,1.6,color) }
	t:=rc_lane_tape(l)
	buf:[150]byte
	switch l.state {
	case .Empty:
		label("SELECT THIS ROUTE TO SEE ITS REPLAY DETAILS",80,y+78,1.75,LIGHT)
		return
	case .Invalid:
		label("NO VALID LOCAL REPLAY / FINISH THIS ROUTE OR REFRESH",80,y+78,1.75,LIGHT)
		return
	case .Preview, .Checking:
		brief:=fmt.bprintf(buf[:],"%d INPUT FRAMES / VERSION %016X",t.n,t.version)
		label(brief,80,y+52,1.75,LIGHT)
		tip:="ENTER / CHECK SELECTED REPLAY" if chosen else "INPUT NOT DECODED"
		if l.state==.Checking { tip=fmt.bprintf(buf[:],"CHECKING INPUT %d / %d   ESC / CANCEL",checking,t.n) }
		label(tip,80,y+88,1.6,GOLD)
		return
	case .Ready:
	}
	outcome:=fmt.bprintf(buf[:],"%.2f ACTIVE S / %d ECHOES / %d REWINDS  /  %d INPUT STEPS",
		f32(t.active)*STEP,l.echoes,l.rewinds,t.n)
	label(outcome,80,y+49,1.7,LIGHT)
	w:=1105*f32(t.active)/span
	block(80,y+107,1105,7,SLATE)
	block(80,y+107,w,7,alpha(color,190))
	for flags,col in l.input {
		if flags==0 { continue }
		x:=80+w*f32(col)/64
		bit_color:=GOLD if flags&4!=0 else TEAL if flags&2!=0 else LIGHT
		block(x,y+88,max(1,w/64-1),10,bit_color)
	}
	for m,i in l.index.marks {
		if i>=len(l.event_time) { break }
		x:=80+1105*f32(l.event_time[i])/span
		block(x-1,y+103,3,19,HOT if m.death else TEAL)
	}
	x:=80+1105*f32(min(at,t.active))/span
	block(x-1,y+80,2,50,LIGHT)
	tag:=fmt.bprintf(buf[:],"INSPECT %.2f S",f32(min(at,t.active))*STEP)
	label(tag,80,y+142,1.55,color)
}
rc_panel_draw :: proc(r:^Run_Recorder) -> bool {
	p:=r.rec_panel
	if p==nil || p.mode==.Closed { return false }
	if p.mode==.Replay {
		rt_draw_scene(p.tape,&p.view,&p.idx,&p.marks,true)
		return true
	}
	block(0,0,W,H,INK)
	if p.mode==.Opening {
		buf:[120]byte
		progress:=fmt.bprintf(buf[:],"CHECKING REPLAY %d / %d FRAMES",p.job.frame,p.tape.n)
		center_text(progress,W/2,310,2.8,LIGHT)
		center_text("ESC OR BACKSPACE / CANCEL",W/2,372,1.8,GOLD)
		return true
	}
	center_text("TWO ROUTES / INPUT AND RESULT",W/2,43,4,LIGHT)
	center_text("TWO OBSERVED CLEARS / NOT A RANKING OR OPTIMAL ROUTE",W/2,96,1.75,TEAL)
	span:=f32(1)
	checking:=0
	if p.job!=nil { checking=p.job.frame }
	for &l in p.lane {
		if l.state==.Ready { span=max(span,f32(rc_lane_tape(&l).active)) }
	}
	rc_draw_lane(&p.lane[0],0,145,span,p.selected==0,p.at,checking)
	rc_draw_lane(&p.lane[1],1,341,span,p.selected==1,p.at,checking)
	center_text("INPUT STRIP: WHITE MOVE / TEAL JUMP / GOLD ACTION / PUSH",W/2,554,1.6,LIGHT)
	center_text("TIME BAR: RED DEATH / TEAL CHECKPOINT / WHITE INSPECT CURSOR",W/2,587,1.6,LIGHT)
	if p.error!="" { center_text(p.error,W/2,618,1.55,HOT) }
	center_text("UP DOWN SELECT   LEFT RIGHT MOVE 0.5 S   ENTER LOAD OR INSPECT   BACKSPACE BACK",W/2,651,1.75,GOLD)
	return true
}
