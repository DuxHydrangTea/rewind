package main

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

RC_Kind :: enum {Closed, Replay, Compare}
RC_Lane :: struct {
	tape:RT_Tape,
	index:RT_Index,
	echoes,rewinds:int,
	event_time: [128]int,
	ok:bool,
}
RC_Panel :: struct {
	mode,back:RC_Kind,
	idx:RT_Index,
	view:RT_View,
	tape:^RT_Tape,
	marks:RB_View,
	lane:[2]RC_Lane,
	loading,error:string,
	selected,at:int,
}
rc_index_close :: proc(i:^RT_Index) {
	delete(i.marks); delete(i.snapshots); i^={}
}
rc_panel_close :: proc(r:^Run_Recorder) {
	p:=r.rec_panel
	if p==nil { return }
	rc_index_close(&p.idx)
	for &lane in p.lane {
		rc_index_close(&lane.index)
		delete(lane.tape.data)
	}
	free(p)
	r.rec_panel=nil
}
rc_panel :: proc(r:^Run_Recorder) -> ^RC_Panel {
	if r.rec_panel==nil { r.rec_panel=new(RC_Panel) }
	return r.rec_panel
}
rc_lane_storage :: proc(stage,mode,route:int,practice:bool) -> (string,string) {
	dir:=rs_profile_dir(practice)
	defer delete(dir)
	if dir=="" { return "","" }
	base:=fmt.aprintf("%s/timelines",dir)
	return base,fmt.aprintf("%s/r%d-m%d-%016x-lane%d.rewind",base,stage+1,mode,rec_sim_checksum(),route)
}

rc_archive_route :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	if !r.persist || !t.valid || g.wind_id!=0 || g.stage!=3 { return }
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
	data:=make([]u8,RT_HEAD+t.n)
	defer delete(data)
	copy(data[:RT_HEAD],h[:])
	copy(data[RT_HEAD:],t.data[:t.n])
	rs_replace(dir,path,data)
}
rc_load_lane :: proc(r:^Run_Recorder,l:^RC_Lane,route:int) {
	if l.ok { return }
	if r.tape.valid && int(r.notes.report.high)==route {
		l.tape=r.tape
		l.tape.data=make([]u8,r.tape.n)
		copy(l.tape.data,r.tape.data[:r.tape.n])
	} else {
		dir,path:=rc_lane_storage(r.stage,r.mode,route,r.practice)
		defer delete(dir); defer delete(path)
		if path=="" || rt_load(path,&l.tape)!="" { return }
	}
	if l.tape.stage!=u8(r.stage) || l.tape.mode!=u8(r.mode) || l.tape.practice!=r.practice { return }
	rc_index_close(&l.index)
	if !rt_run(&l.tape,&l.index) { return }
	state:RT_View
	rt_seek(&l.tape,&state,&l.index,l.tape.n)
	if state.g.mode!=.Review || int(state.g.route_high)!=route { return }
	l.ok,l.echoes,l.rewinds=true,state.g.serial,state.g.rewinds
	// Convert marker/frame number to the documented active-control time once.
	active,mark:=0,0
	for byte,i in l.tape.data[:l.tape.n] {
		if byte!=RT_CUE_RESET { active+=1 }
		if mark>=len(l.index.marks) || mark>=len(l.event_time) { break }
		if l.index.marks[mark].frame==i+1 { l.event_time[mark]=active; mark+=1 }
	}
}
rc_open :: proc(r:^Run_Recorder,t:^RT_Tape,active:int,back:RC_Kind) -> bool {
	at,ok:=rt_active_frame(t,active)
	if !ok { return false }
	p:=rc_panel(r)
	rc_index_close(&p.idx)
	if !rt_run(t,&p.idx) { return false }
	p.mode,p.back,p.tape=.Replay,back,t
	p.view.paused,p.view.slow=true,false
	rt_seek(t,&p.view,&p.idx,at)
	rb_load(t,&p.marks)
	return p.view.frame==at
}
rc_compare_open :: proc(r:^Run_Recorder) {
	p:=rc_panel(r)
	p.mode=.Compare
	p.selected=int(r.notes.report.high)
	rc_load_lane(r,&p.lane[0],0)
	rc_load_lane(r,&p.lane[1],1)
	p.at=0
}
rc_panel_input :: proc(r:^Run_Recorder) -> bool {
	p:=r.rec_panel
	if p==nil || p.mode==.Closed { return false }
	if p.mode==.Replay {
		if !p.marks.renaming && rl.IsKeyPressed(.BACKSPACE) { p.mode=p.back; r.review_block=true; return true }
		rt_controls(p.tape,&p.view,&p.idx,&p.marks,rl.GetFrameTime())
		return true
	}
	if rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressed(.F10) { p.mode=.Closed; r.review_block=true; return true }
	if rl.IsKeyPressed(.UP) || rl.IsKeyPressed(.DOWN) { p.selected=1-p.selected }
	l:=&p.lane[p.selected]
	n:=0 if !l.ok else l.tape.active
	delta:=int(rl.IsKeyPressed(.RIGHT))-int(rl.IsKeyPressed(.LEFT))
	p.at=clamp(p.at+delta*60,0,n)
	if rl.IsKeyPressed(.ENTER) && l.ok { rc_open(r,&l.tape,p.at,.Compare) }
	return true
}
rc_draw_lane :: proc(l:^RC_Lane,route:int,y,span:f32,chosen:bool,at:int) {
	color:=TEAL if route==0 else GOLD
	rn_panel(55,y,1170,174,"LOW GAP" if route==0 else "HIGH FERRY")
	if chosen { label("SELECTED",1040,y+15,1.6,color) }
	if !l.ok {
		label("NO VALID LOCAL REPLAY / FINISH THIS ROUTE TO COMPARE",80,y+78,1.75,LIGHT)
		return
	}
	t:=&l.tape
	buf:[180]byte
	outcome:=fmt.bprintf(buf[:],"%.2f ACTIVE S / %d ECHOES / %d REWINDS  /  %d INPUT STEPS",
		f32(t.active)*STEP,l.echoes,l.rewinds,t.n)
	label(outcome,80,y+49,1.7,LIGHT)
	w:=1105*f32(t.active)/span
	block(80,y+107,1105,7,SLATE)
	block(80,y+107,w,7,alpha(color,190))
	for col in 0..<64 {
		start:=t.n*col/64
		stop:=max(start+1,t.n*(col+1)/64)
		jump,act,move:=false,false,false
		for c in t.data[start:min(t.n,stop)] {
			jump=jump || c&4!=0
			act=act || c&48!=0 || c==RT_CUE_RESET
			move=move || c&3!=0
		}
		x:=80+w*f32(col)/64
		bit_color:=GOLD if act else TEAL if jump else LIGHT
		if jump || act || move { block(x,y+88,max(1,w/64-1),10,bit_color) }
	}
	for m,i in l.index.marks {
		if i>=128 { break }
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
	center_text("TWO ROUTES / INPUT AND RESULT",W/2,43,4,LIGHT)
	center_text("TWO OBSERVED CLEARS / NOT A RANKING OR OPTIMAL ROUTE",W/2,96,1.75,TEAL)
	span:=f32(max(1,max(p.lane[0].tape.active,p.lane[1].tape.active)))
	rc_draw_lane(&p.lane[0],0,145,span,p.selected==0,p.at)
	rc_draw_lane(&p.lane[1],1,341,span,p.selected==1,p.at)
	center_text("INPUT STRIP: WHITE MOVE / TEAL JUMP / GOLD ACTION / PUSH",W/2,554,1.6,LIGHT)
	center_text("TIME BAR: RED DEATH / TEAL CHECKPOINT / WHITE INSPECT CURSOR",W/2,587,1.6,LIGHT)
	center_text("UP DOWN SELECT   LEFT RIGHT MOVE 0.5 S   ENTER INSPECT   BACKSPACE BACK",W/2,651,1.75,GOLD)
	return true
}
