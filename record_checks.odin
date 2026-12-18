package main

import "core:fmt"
import "core:hash"
import "core:strings"

rn_clear_check :: proc(r:^Run_Recorder,g:^Game,high:bool) {
	g.time=0 if high else 1.375
	load_room(g,3)
	for _ in 0..<6500 {
		if g.mode==.Review { break }
		c:=high_navigator(g) if high else navigator(g)
		replay_step(g,c)
	}
	assert(g.mode==.Review && g.route_high==high)
	assert(r.tape.valid && r.tape.n==g.ticks && rt_replay_verify(&r.tape))
	assert(r.notes.report.ticks==u32(g.ticks) && rn_outcome_ok(&r.notes.report))
}

verify_run_notes :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=Game{rec=r}
	// No run_init => all records stay in this test instance, no disk writes.
	rn_clear_check(r,&g,false)
	j:=&r.notes.levels[3][0]
	assert(j.last.echoes==2 && j.last.landings_n==2 && j.last.splits_n==2)
	falls,returns:=0,0
	for i in 0..<RN_ROWS {
		for k in 0..<RN_COLS {
			falls+=int(j.falls[i][k])
			returns+=int(j.returns[i][k])
		}
	}
	assert(falls==2 && returns==2)
	rt_verify_controls(&r.tape)
	verify_replay_profile_audit(&r.tape)
	verify_replay_seek_perf()
	rt_verify_study_tools(r)
	low:=j.last
	rn_clear_check(r,&g,true)
	assert(r.notes.alternative==low && j.high.echoes==1 && j.high.landings_n==1)
	_,compare:=rn_delta(&low,j.high.checkpoints[0],j.high.destinations[0])
	assert(!compare)
	header:=rt_header(&r.tape)
	assert(rt_get64(header[:],8)==rec_sim_checksum())
	t:=&r.tape
	s:=t.data[0]
	hold:=t.verify
	t.verify=hold~1
	assert(!rt_replay_verify(t))
	t.verify=hold
	t.data[0]=s
	assert(rt_replay_verify(t))
	r.persist=true
	highlight_update(r,0,false,true)
	assert(r.notes.show && r.showcase)
	highlight_update(r,9,false)
	assert(r.notes.show && r.showcase)
	highlight_update(r,0,true)
	assert(!r.showcase)
	r.persist=false
	fmt.println("PASS: active splits, local fall/return heat, two routes and exact input replay")
}


// Test the viewer through a real recorded stage with both kinds of markers.
// No view/window/profile functions are needed.
rt_verify_controls :: proc(t:^RT_Tape) {
	idx:RT_Index
	defer rc_index_close(&idx)
	assert(rt_run(t,&idx) && len(idx.marks)>=2)
	v:RT_View
	death:=rt_event_target(&idx,0,1)
	rt_seek(t,&v,&idx,death)
	assert(death>0 && v.g.serial>0 && v.g.rec==nil)
	beacon:=-1
	for mark in idx.marks { if mark.beacon { beacon=mark.frame; break } }
	assert(beacon>death)
	rt_seek(t,&v,&idx,beacon)
	assert(v.g.level.checkpoint>0 && v.g.rec==nil)
	rt_seek(t,&v,&idx,0)
	rt_fixed_frame(t,&v)
	assert(v.frame==1)
	v.slow=true
	for _ in 0..<20000 {
		if v.frame==t.n && v.g.mode==.Review { break }
		rt_advance(t,&v,1.0/60)
	}
	assert(v.frame==t.n && v.g.mode==.Review && rt_state_hash(&v.g)==t.verify)
	fmt.println("PASS: fixed step, slow timing and exact death/checkpoint replay seek")
}

rt_verify_study_tools :: proc(r:^Run_Recorder) {
	t:=&r.tape
	bookmarks:RB_View
	bookmarks.file={magic=RB_MAGIC,key=rb_key(t)}
	assert(rb_add(t,&bookmarks,0))
	assert(!rb_add(t,&bookmarks,t.n+1))
	m:=&bookmarks.file.marks[0]
	assert(rb_set(m,`  ="Mốc, ải"`))
	assert(!rb_set(m,"\u202eMốc") && !rb_set(m,"\xFF"))
	csv:strings.Builder
	strings.builder_init_none(&csv)
	defer strings.builder_destroy(&csv)
	rc_build_csv(r,&bookmarks.file,&csv)
	s:=strings.to_string(csv)
	assert(strings.contains(s,`"'  =""Mốc, ải"""`))
	assert(strings.count(s,"\r\n")==int(r.notes.report.splits_n)+1)
	at,ok:=rc_split_end(&r.notes.report,0)
	assert(ok && rc_open(r,t,at,.Closed))
	p:=r.rec_panel
	assert(p.mode==.Opening)
	for p.mode==.Opening { rc_open_tick(r,p) }
	for rt_is_seeking(&p.view) { _ = rt_seek_batch(t,&p.view,p.view.seek,RT_FRAME_BUDGET) }
	assert(p.mode==.Replay && p.view.g.ticks==at && p.view.g.level.checkpoint>0 && p.view.g.rec==nil)
	v:=t.data[0]
	t.data[0]=0xff
	assert(rc_open(r,t,at,.Closed))
	for p.mode==.Opening { rc_open_tick(r,p) }
	assert(p.mode==.Closed && p.error!="")
	t.data[0]=v
	rc_panel_close(r)
	fmt.println("PASS: local bookmarks, UTF-8 CSV escaping, exact stats replay seek")
}


verify_replay_profile_audit :: proc(t:^RT_Tape) {
	h:=rt_header(t)
	packet:=make([]byte,RT_HEAD+t.n)
	defer delete(packet)
	copy(packet[:RT_HEAD],h[:])
	copy(packet[RT_HEAD:],t.data[:t.n])
	assert(rpa_replay(packet,"0")==.VERIFIED)
	assert(rpa_replay(packet,"c:2:0:-:-:-")==.HASH_OR_LAYOUT_MISMATCH)
	assert(rpa_replay(packet[:len(packet)-1],"0")==.MALFORMED)
	packet[RT_HEAD]~=1
	assert(rpa_replay(packet,"0")==.HASH_OR_LAYOUT_MISMATCH)
	packet[RT_HEAD]~=1
	rt_u64(packet,8,0xabcd)
	rt_u64(packet,32,hash.fnv64a(packet[RT_HEAD:],hash.fnv64a(packet[:32])))
	assert(rpa_replay(packet,"0")==.UNSUPPORTED_VERSION)
	packet[RT_HEAD]=0xff
	rt_u64(packet,32,hash.fnv64a(packet[RT_HEAD:],hash.fnv64a(packet[:32])))
	assert(rpa_replay(packet,"0")==.MALFORMED)
	fmt.println("PASS profile auditor: real scoped replay, hash/layout vs unsupported version vs malformed")
}
