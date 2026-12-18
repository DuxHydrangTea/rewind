package game

import "core:bytes"
import "core:fmt"
import "core:os"
import "core:strconv"

echo_links_record_actual :: proc(g:^Game,r:^Run_Recorder,s:^Pack_Session,index:int,alternate:=false) -> bool {
	if !pk_optical_room(&s.layout,index) { return false }
	for i in 0..<index { s.cleared[i]=true } // private fixture, not unlocks
	g.rec=r
	return pack_launch_room(g,s,index,false) && echo_links_walkthrough(g,index,alternate) &&
		g.mode==.Review && r.tape.valid && s.portal
}

echo_links_replay_fixture_entry :: proc(args:[]string) {
	room:=1
	if len(args)==4 {
		id,ok:=strconv.parse_int(args[3])
		if !ok || id<1 || id>PACK_ROOMS { fmt.eprintln("Expected optical Pack room 1 through 7"); os.exit(2) }
		room=id
	} else if len(args)!=3 { fmt.eprintln("Usage: ghost_ledger --fixture-echo-links-replay FILE [1..7]"); os.exit(2) }
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	s:=new(Pack_Session)
	defer free(s)
	echo_links_pack(&s.layout)
	if !echo_links_record_actual(g,r,s,room-1) || !pk_write_replay(&r.tape,args[2]) {
		fmt.eprintln("Could not write a new verified optical Pack replay")
		os.exit(2)
	}
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}

verify_echo_links_recorder :: proc() {
	settings,loaded:=ui_settings_state,ui_settings_loaded
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	defer { ui_settings_state,ui_settings_loaded=settings,loaded }
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	s:=new(Pack_Session)
	defer free(s)
	echo_links_pack(&s.layout)
	assert(pack_format(&s.layout)==PACK_OPTICAL_VERSION)
	assert(pk_optical_engine()!=pk_engine() && pk_optical_engine()!=pk_mixed_engine())
	seen:[PK_Mixed_Family]bool
	markers,seeks,same:=0,0,0
	for room in 0..<s.layout.count {
		assert(echo_links_record_actual(g,r,s,room))
		t:=&r.tape
		assert(t.version==pk_optical_engine() && !pk_version_for(&s.layout,room,pk_mixed_engine()))
		events,steps,ties:=po_verify_seeks(g,t,&seen)
		markers+=events
		seeks+=steps
		same+=ties
		if room==0 { po_verify_forged(g,t,s) }
	}
	assert(seen[.Optical] && seen[.Cable] && seen[.Water] && seen[.Rhythm] && same>0)
	po_verify_bound()
	po_verify_brake(&s.layout)
	fmt.printf("PASS Vệt & Máy #24/#25: %d ordered native device events (%d shared-tick adjacencies), %d exact renderer-independent native seeks\n",markers,same,seeks)
	po_verify_profile(&s.layout)
}

po_verify_seeks :: proc(live:^Game,t:^RT_Tape,seen:^[PK_Mixed_Family]bool) -> (marks,seeks,ties:int) {
	i:RT_Index
	defer rc_index_close(&i)
	job:=new(RT_Validation)
	defer free(job)
	rt_verify_begin(t,job,&i)
	job.stride=max(1,(t.n+3)/4)
	assert(rt_verify_batch(t,job,&i,RT_LIMIT)==.Good && len(i.snapshots)>1)
	assert(job.g.pack_events==live.pack_events && job.g.trace==live.trace && job.g.rec==nil)
	g:=new(Game)
	defer free(g)
	rt_start_room(t,g)
	v:=new(RT_View)
	defer free(v)
	defer rt_view_close(v)
	at:=0
	variable_color:[120]byte
	for m in i.marks {
		e,ok:=m.event.(PK_Mixed_Event)
		if !ok { continue }
		assert(m.frame==int(e.tick) && m.frame>=at && m.frame<=t.n)
		assert(e==pk_mixed_at(&live.pack_events,marks))
		marks+=1
		seen[e.family]=true
		if e.family==.Optical {
			o:=pk_opt_event(e)
			assert(o.channel>=0 && o.channel<TRACE_CHANNELS && len(pk_mixed_caption(e,variable_color[:]))>0)
		}
		if m.frame==at { ties+=1; continue }
		for j in at..<m.frame { assert(rt_replay_word(t,g,j)) }
		rt_seek(t,v,&i,m.frame)
		a:=&v.g
		assert(v.frame==m.frame && a.ticks==g.ticks && a.mode==g.mode && a.hero==g.hero && a.rec==nil)
		assert(a.pack_events==g.pack_events && a.mixed==g.mixed && a.trace==g.trace &&
			a.water==g.water && a.rhythm==g.rhythm && a.cable==g.cable)
		assert(trace_solid_boxes(a)==trace_solid_boxes(g) && rhythm_solid_boxes(a)==rhythm_solid_boxes(g))
		for ch in 0..<TRACE_CHANNELS {
			x,xa:=trace_pose(a,ch)
			y,ya:=trace_pose(g,ch)
			assert(x==y && xa==ya)
		}
		at=m.frame
		seeks+=1
	}
	assert(marks==min(live.pack_events.total,PK_MIXED_CAP) && at>0)
	rt_seek(t,v,&i,t.n)
	assert(v.frame==t.n && v.g.pack.portal && v.g.pack.last.reached && rt_state_hash(&v.g)==t.verify)
	rt_seek(t,v,&i,max(0,at-1))
	assert(v.frame==max(0,at-1) && !v.g.pack.portal && !v.g.pack.last.reached && !v.g.pack.cleared[v.g.pack.index])
	rt_seek(t,v,&i,t.n)
	assert(v.frame==t.n && rt_state_hash(&v.g)==t.verify)
	return
}

po_verify_bound :: proc() {
	q:PK_Mixed_Trace
	idx:RT_Index
	defer rc_index_close(&idx)
	for j in 0..<PK_MIXED_CAP+11 {
		pk_mixed_append(&q,{family=.Optical,kind=i16(Trace_Event_Kind.Sense),index=0,channel=0,value=i32(j),tick=170})
	}
	assert(q.total==PK_MIXED_CAP+11 && pk_mixed_at(&q,0).value==11 &&
		pk_mixed_at(&q,PK_MIXED_CAP-1).value==PK_MIXED_CAP+10)
	for n in 0..<PK_MIXED_CAP {
		rt_insert_mark(&idx,{frame=170,event=pk_mixed_at(&q,n)})
	}
	assert(rt_mixed_pages(&idx,170)==20 && rt_mixed_pages(&idx,169)==1)
	for m,n in idx.marks {
		e,ok:=m.event.(PK_Mixed_Event)
		assert(ok && e.value==i32(n+11))
	}
}

// A legal V9 variation of "In Time with Light": a real solid echo
// brakes an independently linked platform without changing the main route.
po_verify_brake :: proc(pack:^Pack_Layout) {
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	s:=new(Pack_Session)
	defer free(s)
	s.layout=pack^
	board:=&s.layout.rooms[2].board
	assert(editor_beat_put(board,.Phase,lien_cell(1,3),1,false,360,0))
	assert(editor_beat_put(board,.Brake,lien_cell(4,8),1,false,360,0))
	assert(pack_seal(&s.layout) && s.layout.identity!=pack.identity)
	assert(echo_links_record_actual(g,r,s,2))
	t:=&r.tape
	i:RT_Index
	defer rc_index_close(&i)
	assert(rt_run(t,&i))
	v:=new(RT_View)
	defer free(v)
	defer rt_view_close(v)
	held:=false
	for mark in i.marks {
		e,ok:=mark.event.(PK_Mixed_Event)
		if !ok || e.family!=.Rhythm || Rhythm_Event_Kind(e.kind)!=.Brake_On || e.index!=1 { continue }
		rt_seek(t,v,&i,mark.frame)
		b:=&v.g.rhythm.layout.brakes[0]
		assert(v.frame==mark.frame && v.g.rhythm.braked[1] && v.g.count>=1 &&
			rhythm_brake_contact(b.box,v.g.bodies[0].box))
		held=true
	}
	assert(held)
}

po_verify_forged :: proc(g:^Game,t:^RT_Tape,s:^Pack_Session) {
	q:=g.pack_events
	assert(q.total<PK_MIXED_CAP)
	sense,tie:=-1,-1
	for n in 0..<q.total {
		e:=pk_mixed_at(&q,n)
		if e.family==.Optical && pk_opt_event(e).kind==.Sense { sense=n }
		if n+1<q.total && e.family==.Arbitration && pk_mixed_at(&q,n+1).family==.Optical &&
		   e.tick==pk_mixed_at(&q,n+1).tick { tie=n }
	}
	assert(sense>=0 && tie>=0)
	dir,err:=os.mkdir_temp("","rewind-opt-proof-*",context.allocator)
	assert(err==nil)
	defer { os.remove_all(dir); delete(dir) }
	genuine:=fmt.tprintf("%s/genuine.rewind",dir)
	assert(pk_write_replay(t,genuine) && !pk_write_replay(t,genuine))
	read:=new(RT_Tape)
	defer free(read)
	defer delete(read.data)
	ctx:=PK_Tape_Context{layout=&s.layout}
	defer pk_context_close(&ctx)
	assert(pk_load(genuine,read,&ctx)=="" && rt_replay_verify(read))
	original:=g.trace
	for fault in 0..<5 {
		other:=t^
		valid:=PK_Mixed_Trace{}
		for n in 0..<q.total {
			j:=n
			if fault==1 && n==tie { j=tie+1 }
			if fault==1 && n==tie+1 { j=tie }
			e:=pk_mixed_at(&q,j)
			if fault==0 && j==sense { e.channel=(e.channel+1)%TRACE_CHANNELS }
			pk_mixed_append(&valid,e,phase=true)
		}
		g.pack_events=valid
		if fault==2 { g.trace.until[0]+=1 }
		if fault==3 { g.trace.open[0]=!g.trace.open[0] }
		if fault==4 { g.trace.event_seq+=1 }
		other.verify=rt_state_hash(g)
		g.pack_events,g.trace=q,original
		assert(other.verify!=t.verify)
		path:=fmt.tprintf("%s/forged-%d.rewind",dir,fault)
		assert(pk_write_replay(&other,path))
		assert(pk_load(path,read,&ctx)=="" && !rt_replay_verify(read))
	}
	changed:=s.layout
	changed.rooms[0].meta.rules.max_ticks=t.n-1
	assert(pack_seal(&changed) && changed.identity!=s.layout.identity)
	altered:=PK_Tape_Context{layout=&changed}
	defer pk_context_close(&altered)
	assert(pk_load(genuine,read,&altered)!="")
	other:=t^
	other.pack=&altered
	rekeyed:=fmt.tprintf("%s/rekeyed.rewind",dir)
	assert(pk_write_replay(&other,rekeyed))
	assert(pk_load(rekeyed,read,&altered)=="" && !rt_replay_verify(read))
	other.version=pk_mixed_engine()
	downgraded:=fmt.tprintf("%s/downgrade.rewind",dir)
	assert(pk_write_replay(&other,downgraded) && pk_load(downgraded,read,&altered)!="")
	fmt.println("PASS Vệt & Máy #27: verified native packet only; re-sealed channel/order/deadline/collider/count/rules forgery and engine downgrade refused")
}

po_verify_profile :: proc(layout:^Pack_Layout) {
	prev,set:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
	defer delete(prev)
	dir,e:=os.mkdir_temp("","rewind-opt-profile-*",context.allocator)
	assert(e==nil && os.set_env("REWIND_SAVE_DIR",dir)==nil)
	defer {
		if set { assert(os.set_env("REWIND_SAVE_DIR",prev)==nil) }
		else { assert(os.unset_env("REWIND_SAVE_DIR")) }
		os.remove_all(dir)
		delete(dir)
	}
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	d:=new(Pack_Session)
	defer free(d)
	assert(lien_khu_record_actual(g,r,d,3))
	r.persist,d.allow_saves=true,true
	pk_record_finish(r,g)
	prior:=pk_run_room(&d.layout,3)
	defer delete(prior)
	old_pack:=fmt.aprintf("%s/pb-m0.rewind",prior)
	defer delete(old_pack)
	a,ea:=os.read_entire_file(old_pack,context.allocator)
	defer delete(a)
	assert(ea==nil)
	g.rec=r
	launch_trace(g,4)
	assert(trace_walkthrough(g,4))
	trace_dir:=rs_trace_dir(4)
	defer delete(trace_dir)
	old_trace:=fmt.aprintf("%s/record-v3-0.bin",trace_dir)
	defer delete(old_trace)
	b,eb:=os.read_entire_file(old_trace,context.allocator)
	defer delete(b)
	assert(eb==nil)
	s:=new(Pack_Session)
	defer free(s)
	s.layout,s.allow_saves=layout^,true
	assert(!s.cleared[0] && echo_links_record_actual(g,r,s,0))
	fresh:=pk_run_room(layout,0)
	defer delete(fresh)
	path:=fmt.aprintf("%s/pb-m0.rewind",fresh)
	defer delete(path)
	c,ec:=os.read_entire_file(path,context.allocator)
	defer delete(c)
	assert(ec==nil && fresh!=prior && fresh!=trace_dir)
	cold:=new(Pack_Session)
	defer free(cold)
	assert(pack_session_open(cold,layout,true,true))
	assert(cold.results[0].prior && cold.results[0].terminal==r.tape.verify &&
		cold.results[0].ticks==r.tape.n && !cold.cleared[1])
	assert(pack_launch_room(g,cold,0,true) && g.rec==nil && echo_links_walkthrough(g,0))
	for file,j in ([3]string{old_pack,old_trace,path}) {
		got,ok:=os.read_entire_file(file,context.allocator)
		defer delete(got)
		expected:=a if j==0 else b if j==1 else c
		assert(ok==nil && bytes.equal(got,expected))
	}
	fmt.println("PASS Vệt & Máy #26: cold verified PB only in exact Pack scope; practice, viewer and V8/RWD1 records preserved")
}
