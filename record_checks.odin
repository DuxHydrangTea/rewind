package main

import "core:fmt"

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
	defer { delete(idx.snapshots); delete(idx.marks) }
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
