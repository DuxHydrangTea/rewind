package main

import "core:fmt"
import "core:os"
import "core:strconv"

cable_fixture_entry :: proc(args:[]string) {
	id:=4
	if len(args)==4 {
		room,ok:=strconv.parse_int(args[3])
		if !ok || room<1 || room>RT_CABLE_COUNT { fmt.eprintln("Expected cable room 1 through 7"); os.exit(2) }
		id=room
	} else if len(args)!=3 {
		fmt.eprintln("Usage: ghost_ledger --fixture-cable FILE [1-7]")
		os.exit(2)
	}
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_cable(g,id)
	t:=&r.tape
	if !cable_walkthrough(g,id) || !t.valid || !rt_replay_verify(t) {
		fmt.eprintln("Fixture did not produce an exact cable room replay"); os.exit(2)
	}
	if e:=rt_write_tape(t,args[2]); e!=nil {
		fmt.eprintln("Fixture could not be saved:",e); os.exit(2)
	}
	fmt.printf("REPLAY_DIGEST %016x\n",t.verify)
}

verify_cable_recorder :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_cable(g,4)
	assert(cable_walkthrough(g,4))
	t:=&r.tape
	assert(t.valid && t.cable_id==4 && t.rhythm_id==0 && t.start==0 && t.active==t.n &&
	       t.n==g.ticks && r.wind_best.ticks==u32(g.ticks))
	assert(r.best[0][0].ticks==0 && r.practice_best[0][0].ticks==0 && r.unlocked==0)
	rl_verify_timeline(t,false)
	old_meta,digest,count:=t.cable_meta,t.verify,t.n
	wire:=RT_File_Stamp{h=rt_header(t),meta=t.cable_meta,size=i64(RT_HEAD+RL_META+t.n)}
	p:=new(RT_Tape)
	defer free(p)
	assert(rt_parse_stamp(&wire,p)=="" && p.cable_id==4 && p.cable_meta==t.cable_meta)
	wire.h[4]=3
	assert(rt_parse_stamp(&wire,p)!="")
	wire.h=rt_header(t)
	wire.meta[0]~=1
	assert(rt_parse_stamp(&wire,p)!="")
	// Claim a different branch event transcript without changing actual
	// controls or final game pose. This must not survive re-simulation.
	t.cable_meta[32]~=1
	assert(!rt_replay_verify(t))
	t.cable_meta=old_meta
	t.verify~=1
	assert(!rt_replay_verify(t))
	t.verify=digest

	launch_cable(g,4,false)
	assert(g.rec==nil && g.cable_practice && cable_walkthrough(g,4))
	assert(r.tape.n==count && r.tape.verify==digest)
	fmt.printf("PASS Cable recorder #24–26: attach/branch/release seek exact; %d active inputs / digest %016x\n",count,digest)

	// Overflow the same actual ring with E presses, retaining only 64
	// markers, then take the selected branch and finish normally.
	g.rec=r
	launch_cable(g,3)
	cable_proof_switch(g,0,true)
	for _ in 0..<(CABLE_EVENTS+7) {
		step(g,{action=true})
		step(g,{})
	}
	assert(!cable_branch(g,0))
	assert(cable_walkthrough(g,3,true))
	assert(g.cable.event_seq>CABLE_EVENTS && r.cable_proof.n==CABLE_EVENTS)
	_,stale:=cable_event(g,g.cable.event_seq-CABLE_EVENTS)
	assert(!stale)
	rl_verify_timeline(t,true)
}

rl_verify_timeline :: proc(t:^RT_Tape,long:bool) {
	i:RT_Index
	defer rc_index_close(&i)
	assert(rt_run(t,&i))
	v:RT_View
	defer rt_view_close(&v)
	fwd:=new(Game)
	defer free(fwd)
	rt_start_room(t,fwd)
	at,attached,branched,released,markers:=0,0,0,0,0
	for m in i.marks {
		e,ok:=m.event.(Cable_Event)
		if !ok { continue }
		assert(e.tick==m.frame && e.tick>0 && e.tick<=t.n && e.tick>=at)
		for frame in at..<e.tick { assert(rt_replay_word(t,fwd,frame)) }
		at=e.tick
		rt_seek(t,&v,&i,m.frame)
		assert(v.g.rec==nil && v.g.ticks==e.tick && v.g.hero==fwd.hero && v.g.cable.trip==fwd.cable.trip &&
		       v.g.cable.event_digest==fwd.cable.event_digest)
		switch e.kind {
		case .Attach:
			assert(v.g.cable.trip.rail==e.index && v.g.cable.trip.active)
			attached+=1
		case .Branch:
			assert(v.g.cable.trip.active && v.g.cable.trip.rail==e.index &&
			       int(v.g.cable.trip.alternate)==e.value && e.value==1)
			branched+=1
		case .Release:
			assert(!v.g.cable.trip.active)
			released+=1
		case .Switch,.Hold_On,.Hold_Off,.Blocked,.Finish:
		}
		markers+=1
	}
	assert(attached==1 && branched==1 && released==1 && markers<=CABLE_EVENTS)
	rt_seek(t,&v,&i,t.n)
	assert(v.g.mode==.Review && rt_state_hash(&v.g)==t.verify)
	if long {
		assert(markers==CABLE_EVENTS)
		fmt.printf("PASS Cable timeline cap: %d real events retain %d markers plus full transcript digest\n",v.g.cable.event_seq,markers)
	}
}
