package game

import "core:fmt"

// Reconstruct every shipped room from the same controls as normal play.
verify_pack_recorder :: proc() {
	s:=new(Pack_Session)
	defer free(s)
	sample_pack(&s.layout)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	n:=0
	for i in 0..<s.layout.count {
		assert(pack_launch_room(g,s,i,false))
		sample_pack_walkthrough(g,i)
		t:=&r.tape
		assert(g.mode==.Review && s.cleared[i] && s.results[i].verified &&
			t.valid && t.n==g.ticks && t.pack.index==i && rt_replay_verify(t))
		n+=t.n
		if i==0 {
			pk_verify_wrong_order(t)
			index:RT_Index
			defer rc_index_close(&index)
			assert(rt_run(t,&index))
			v:RT_View
			defer rt_view_close(&v)
			rt_seek(t,&v,&index,t.n)
			assert(v.frame==t.n && v.g.mode==.Review && v.g.rec==nil && rt_state_hash(&v.g)==t.verify)
		}
	}
	assert(pack_complete(s) && r.best[0][0].ticks==0 && r.practice_best[0][0].ticks==0 && r.unlocked==0)
	old:=s.results[0]
	assert(pack_launch_room(g,s,0,true) && g.rec==nil)
	sample_pack_walkthrough(g,0)
	assert(s.results[0]==old)

	// The optional goal fails, but the same actual one-echo portal clear
	// still yields a read-only authentic result in this now-different pack.
	s.layout.rooms[0].meta.rules.max_echoes=0
	assert(pack_seal(&s.layout))
	s.cleared,s.results={},{}
	g.rec=r
	assert(pack_launch_room(g,s,0,false))
	sample_pack_walkthrough(g,0)
	assert(s.last.reached && !s.last.passed && s.cleared[0] && s.results[0].verified &&
		!s.results[0].goals_passed && rt_replay_verify(&r.tape))
	fmt.printf("PASS Pack recorder #25–27: %d real rooms / %d active inputs, optional miss, exact ordered replay with no campaign writes\n",
		s.layout.count,n)
}

pk_verify_wrong_order :: proc(t:^RT_Tape) {
	other:=new(Pack_Layout)
	defer free(other)
	other^=t.pack.layout^
	other.rooms[1],other.rooms[2]=other.rooms[2],other.rooms[1]
	assert(pack_seal(other) && other.identity!=t.pack.layout.identity)
	contextual:=PK_Tape_Context{layout=other}
	defer pk_context_close(&contextual)
	candidate:=new(RT_Tape)
	defer free(candidate)
	h:=pk_header(t)
	size:=i64(PK_HEAD+t.n)
	assert(pk_parse_header(&h,size,candidate,&contextual)!="")
	// Even if the altered order is announced and rechecksummed, the old
	// finish digest binds to the original ordered pack and room index.
	copy(h[8:40],other.identity[:])
	sum:=pk_digest(h[:],t.data[:t.n])
	copy(h[80:],sum[:])
	assert(pk_parse_header(&h,size,candidate,&contextual)=="")
	candidate.valid,candidate.data=true,t.data
	assert(!rt_replay_verify(candidate))
}
