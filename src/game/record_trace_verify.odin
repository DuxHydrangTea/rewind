package game

import "core:fmt"
import "core:os"
import "core:strconv"

trace_fixture_entry :: proc(args:[]string) {
	id:=4
	if len(args)==4 {
		room,ok:=strconv.parse_int(args[3])
		if !ok || room<1 || room>RT_TRACE_COUNT { fmt.eprintln("Expected optical room 1 through 7"); os.exit(2) }
		id=room
	} else if len(args)!=3 {
		fmt.eprintln("Usage: ghost_ledger --fixture-trace FILE [1-7]")
		os.exit(2)
	}
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_trace(g,id,true)
	t:=&r.tape
	if !trace_walkthrough(g,id) || !t.valid || !rt_replay_verify(t) {
		fmt.eprintln("Fixture did not produce an exact optical room replay")
		os.exit(2)
	}
	if err:=rt_write_tape(t,args[2]); err!=nil { fmt.eprintln("Fixture could not be saved:",err); os.exit(2) }
	fmt.printf("REPLAY_DIGEST %016x\n",t.verify)
}

verify_trace_recorder :: proc() {
	prefs,loaded:=ui_settings_state,ui_settings_loaded
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	defer { ui_settings_state,ui_settings_loaded=prefs,loaded }
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_trace(g,4,true)
	assert(trace_walkthrough(g,4))
	t:=&r.tape
	assert(t.valid && t.trace_id==4 && t.active==t.n && t.start==0 && !rt_has_reset(t))
	assert(r.wind_best.ticks==u32(g.ticks) && r.trace_proof.n>0 && r.unlocked==0 &&
	       r.best[0][0].ticks==0 && r.practice_best[0][0].ticks==0)
	assert(r.trace_proof.n==g.trace.event_seq && r.trace_proof.n<=TRACE_EVENTS)
	fmt.printf("PASS Dấu Vọng #24: %d ordered native afterimage events at %d active ticks\n",g.trace.event_seq,t.n)
	rd_verify_timeline(t)
	rd_verify_tamper(t,g)
	n,d:=t.n,t.verify
	launch_trace(g,4,false)
	assert(g.rec==nil && g.trace_practice && trace_walkthrough(g,4))
	assert(t.n==n && t.verify==d)
	rd_verify_cap(g)
}

rd_verify_timeline :: proc(t:^RT_Tape) {
	idx:RT_Index
	defer rc_index_close(&idx)
	job:=new(RT_Validation)
	defer free(job)
	rt_verify_begin(t,job,&idx)
	// A short authored room still covers actual intermediate snapshot
	// restoring without requiring artificial input padding.
	job.stride=max(1,(t.n+3)/4)
	assert(rt_verify_batch(t,job,&idx,RT_LIMIT)==.Good && len(idx.snapshots)>1)
	v:=new(RT_View)
	defer free(v)
	defer rt_view_close(v)
	forward:=new(Game)
	defer free(forward)
	rt_start_room(t,forward)
	capture,activate,sensed:[2]bool
	markers,at:=0,0
	for m in idx.marks {
		e,ok:=m.event.(Trace_Event)
		if !ok { continue }
		assert(e.tick==m.frame && e.tick>0 && e.tick>=at && e.tick<=t.n)
		for i in at..<e.tick { assert(rt_replay_word(t,forward,i)) }
		if at!=e.tick { rt_seek(t,v,&idx,e.tick) }
		at=e.tick
		a:=&v.g.trace
		assert(v.g.ticks==e.tick && v.g.hero==forward.hero && v.g.rec==nil &&
		       a.tracks==forward.trace.tracks && a.digest==forward.trace.digest &&
		       a.sensor_hits==forward.trace.sensor_hits && a.until==forward.trace.until &&
		       a.open==forward.trace.open && a.held==forward.trace.held &&
		       a.latched==forward.trace.latched && trace_solid_boxes(&v.g)==trace_solid_boxes(forward))
		p,live:=trace_pose(&v.g,e.channel)
		q,seen:=trace_pose(forward,e.channel)
		assert(p==q && live==seen)
		assert(e.channel>=0 && e.channel<2)
		switch e.kind {
		case .Capture:
			assert(e.value>0 && e.value<=TRACE_POSES && a.tracks[e.channel].count==e.value)
			capture[e.channel]=true
		case .Activate:
			assert(live && a.tracks[e.channel].state==.Playing)
			activate[e.channel]=true
		case .Sense:
			assert(e.index>=0 && e.index<a.layout.sensor_count &&
			       a.layout.sensors[e.index].channel==e.channel && a.sensor_hits[e.index]>0)
			sensed[e.channel]=true
		case .Gate_Open:
			boxes:=trace_solid_boxes(&v.g)
			assert(a.open[e.index] && boxes[e.index].width==0)
		case .Gate_Close:
			boxes:=trace_solid_boxes(&v.g)
			assert(!a.open[e.index] && boxes[e.index]==a.layout.gates[e.index].box)
		case .Expire,.Busy:
		}
		markers+=1
	}
	assert(capture==([2]bool{true,true}) && activate==([2]bool{true,true}) &&
	       sensed==([2]bool{true,true}) && markers>0 && markers<=TRACE_EVENTS)
	rt_seek(t,v,&idx,t.n)
	assert(v.g.mode==.Review && rt_state_hash(&v.g)==t.verify)
	fmt.printf("PASS Dấu Vọng #25: %d indexed markers restore both optical tracks, sensors and solid gate state / %016x\n",markers,t.verify)
}

rd_verify_tamper :: proc(t:^RT_Tape,g:^Game) {
	dir,e:=os.mkdir_temp("","rewind-optical-proof-*",context.allocator)
	assert(e==nil)
	defer { os.remove(dir); delete(dir) }
	check:=new(RT_Tape)
	defer free(check)
	defer { delete(check.data) }
	genuine:=fmt.tprintf("%s/genuine.rewind",dir)
	defer os.remove(genuine)
	assert(rt_write_tape(t,genuine)==nil && rt_load(genuine,check)=="" && rt_replay_verify(check))
	stamp:=RT_File_Stamp{h=rt_header(t),meta=t.trace_meta,size=i64(RT_HEAD+RD_META+t.n)}
	assert(rt_parse_stamp(&stamp,check)=="" && check.trace_id==4)
	stamp.h[4]=3
	assert(rt_parse_stamp(&stamp,check)!="")
	stamp.h=rt_header(t)
	stamp.meta[0]~=1
	assert(rt_parse_stamp(&stamp,check)!="")

	// Rebuild the actual event commitment with the first sensor contact
	// relabeled to the other channel, then recompute the complete wire hash.
	digest:=u64(0xcbf29ce484222325)
	changed:=false
	assert(g.trace.event_seq>0 && g.trace.event_seq<=TRACE_EVENTS)
	for seq in 1..=g.trace.event_seq {
		ev,ok:=trace_event(g,seq)
		assert(ok)
		if ev.kind==.Sense && !changed { ev.channel=1-ev.channel; changed=true }
		for field in ([5]int{int(ev.kind),ev.index,ev.channel,ev.value,ev.tick}) {
			digest=trace_word(digest,u32(field))
		}
	}
	assert(changed && digest!=g.trace.digest)
	for problem in 0..<3 {
		bad:=t^
		switch problem {
		case 0: rt_u64(bad.trace_meta[:],32,digest)
		case 1: bad.trace_meta[48]~=1
		case 2: bad.n,bad.active=t.n-1,t.active-1
		}
		path:=fmt.tprintf("%s/forged%d.rewind",dir,problem)
		defer os.remove(path)
		assert(rt_write_tape(&bad,path)==nil && rt_load(path,check)=="" && !rt_replay_verify(check))
	}
	fmt.println("PASS Dấu Vọng #27: correct RWD1 checksum cannot forge sensor channel, optical state, or a preterminal clear")
}

rd_verify_cap :: proc(g:^Game) {
	// Drive the native timed-gate transitions at a deliberately dense test
	// cadence. The authored both-channel proof above uses real controls.
	launch_trace(g,3,false)
	first:=g.trace.event_seq
	for i in 0..<TRACE_EVENTS+11 {
		g.ticks+=1
		g.trace.until[0]=g.ticks+1 if i%2==0 else g.ticks
		trace_gate_refresh(g)
	}
	p:RD_Proof
	rd_events(g,&p)
	last:=g.trace.event_seq
	assert(last==first+TRACE_EVENTS+11 && p.n==TRACE_EVENTS)
	_,stale:=trace_event(g,last-TRACE_EVENTS)
	assert(!stale)
	for e,i in p.events[:p.n] {
		assert(e.tick==12+i && e.index==0 && e.channel==0)
	}
	fmt.printf("PASS Dấu Vọng cap: %d native gate transitions retain %d chronological markers\n",last,p.n)
}
