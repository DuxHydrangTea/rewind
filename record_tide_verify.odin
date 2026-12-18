package main

import "core:fmt"
import "core:os"
import "core:strconv"

water_fixture_entry :: proc(args:[]string) {
	id:=7
	if len(args)==4 {
		v,ok:=strconv.parse_int(args[3])
		if !ok || v<1 || v>RT_TIDE_COUNT { fmt.eprintln("Expected Tide room 1 through 7."); os.exit(2) }
		id=v
	} else if len(args)!=3 {
		fmt.eprintln("Usage: ghost_ledger --fixture-water FILE [1-7]")
		os.exit(2)
	}
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_water(g,id)
	water_walkthrough(g,id)
	if !r.tape.valid || !rt_replay_verify(&r.tape) {
		fmt.eprintln("Fixture did not produce a verified Tide tape."); os.exit(2)
	}
	if e:=rt_write_tape(&r.tape,args[2]); e!=nil {
		fmt.eprintln("Fixture could not be saved:",e); os.exit(2)
	}
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}

// Honest engine controls; no save initialization, disk or profile reads.
verify_tide_recorder :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_water(g,7)
	initial:=g.water.depth
	water_walkthrough(g,7)
	t:=&r.tape
	assert(t.valid && t.water_id==7 && t.wind_id==0 && t.start==0 && t.active==t.n && g.ticks==t.n)
	assert(r.wind_best.ticks==u32(t.active) && r.best[0][0].ticks==0 &&
		r.practice_best[0][0].ticks==0 && r.unlocked==0)
	index:RT_Index
	defer rc_index_close(&index)
	assert(rt_run(t,&index))
	assert(len(index.snapshots)<=RT_MAX_SEEK)
	valves,floats,at:=0,0,-1
	for m in index.marks {
		e,ok:=m.event.(Water_Event)
		if !ok { continue }
		assert(m.frame==e.tick && m.frame>0 && m.frame<=t.n)
		if e.kind==.Valve {
			valves+=1
			assert(e.index>=0 && (e.value==0 || e.value==1))
			if at<0 { at=m.frame }
		}
		if e.kind==.Float {
			floats+=1
			assert(e.index>=0 && e.value>0)
		}
	}
	assert(valves>0 && floats==1 && r.tide_proof.n<=WATER_EVENTS)
	view:RT_View
	defer rt_view_close(&view)
	rt_seek(t,&view,&index,min(at+18,t.n))
	assert(view.g.water.depth!=initial)
	rt_seek(t,&view,&index,t.n)
	assert(view.g.rec==nil && rt_state_hash(&view.g)==t.verify)
	p:RT_File_Stamp
	p.h=rt_header(t)
	p.size=i64(RT_HEAD+t.n)
	copy_tape:^RT_Tape=new(RT_Tape)
	defer free(copy_tape)
	assert(rt_parse_stamp(&p,copy_tape)=="" && copy_tape.water_id==7)
	p.h[4]=6
	assert(rt_parse_stamp(&p,copy_tape)!="")
	p.h=rt_header(t)
	rt_u64(p.h[:],8,t.version~1)
	assert(rt_parse_stamp(&p,copy_tape)!="")
	t.verify~=1
	assert(!rt_replay_verify(t))
	t.verify~=1
	assert(rt_replay_verify(t))
	// Overflow the event ring through real dry valve interactions, not by
	// populating event storage directly. It retains only the newest 64.
	g.rec=nil
	launch_water(g,7)
	water_test_walk(g,226)
	for _ in 0..<(WATER_EVENTS+9) {
		step(g,{action=true})
		step(g,{})
	}
	past:RT_Tide_Proof
	rt_tide_events(g,&past)
	assert(g.water.event_seq==WATER_EVENTS+9 && past.n==WATER_EVENTS)
	_,expired:=water_event(g,9)
	assert(!expired && past.events[0].tick<past.events[past.n-1].tick)
	fmt.printf("PASS Tide recorder #27–28: %d valve / %d first float markers, %d active ticks, ring cap %d, exact %016x\n",
		valves,floats,t.active,WATER_EVENTS,t.verify)
}
