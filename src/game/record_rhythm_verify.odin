package game

import "core:fmt"
import "core:os"
import "core:strconv"

rhythm_fixture_entry :: proc(args:[]string) {
	id:=3
	if len(args)==4 {
		room,ok:=strconv.parse_int(args[3])
		if !ok || room<1 || room>RT_RHYTHM_COUNT { fmt.eprintln("Expected rhythm room 1 through 7"); os.exit(2) }
		id=room
	} else if len(args)!=3 {
		fmt.eprintln("Usage: ghost_ledger --fixture-rhythm FILE [1-7]")
		os.exit(2)
	}
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_rhythm(g,id)
	rhythm_walkthrough(g,id)
	t:=&r.tape
	if !t.valid || !rt_replay_verify(t) {
		fmt.eprintln("Fixture did not produce an exact rhythm room replay"); os.exit(2)
	}
	if e:=rt_write_tape(t,args[2]); e!=nil {
		fmt.eprintln("Fixture could not be saved:",e); os.exit(2)
	}
	fmt.printf("REPLAY_DIGEST %016x\n",t.verify)
}

// Drive the authored brake room through its actual thorns/imitated echo,
// push, waits and exit; never assign a pose or change a runtime clock.
verify_rhythm_recorder :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_rhythm(g,3)
	rhythm_walkthrough(g,3)
	t:=&r.tape
	assert(t.valid && t.rhythm_id==3 && t.water_id==0 && t.wind_id==0 && t.start==0 &&
		t.active==t.n && t.n==g.ticks && r.wind_best.ticks==u32(t.active))
	assert(r.best[0][0].ticks==0 && r.practice_best[0][0].ticks==0 && r.unlocked==0)
	n:=t.n
	digest:=t.verify
	rr_verify_timeline(t,false)
	wire:=RT_File_Stamp{h=rt_header(t),meta=t.rhythm_meta,size=i64(RT_HEAD+RR_META+t.n)}
	p:=new(RT_Tape)
	defer free(p)
	assert(rt_parse_stamp(&wire,p)=="" && p.rhythm_meta==t.rhythm_meta)
	wire.h[4]=2
	assert(rt_parse_stamp(&wire,p)!="")
	wire.h=rt_header(t)
	period:=rt_get32(wire.meta[:],24)
	rt_u32(wire.meta[:],24,period+1)
	assert(rr_meta_shape(wire.meta[:]) && rt_parse_stamp(&wire,p)!="")
	// A valid-layout claim with an altered terminal digest still fails actual simulation.
	t.verify~=1
	assert(!rt_replay_verify(t))
	t.verify~=1

	launch_rhythm(g,3,false)
	assert(g.rhythm_practice && g.rec==nil)
	rhythm_walkthrough(g,3)
	assert(t.n==n && t.verify==digest)
	fmt.printf("PASS Rhythm recorder #24–27: actual gates + brake hold/release, %d exact inputs, read-only practice, terminal %016x\n",n,digest)

	// Rebuild the same genuine solution with extended phase churn after
	// holding and releasing the echo brake. Both old brake markers must
	// survive the engine ring rolling over multiple times.
	g.rec=r
	launch_rhythm(g,3)
	rhythm_test_brake(g)
	for _ in 0..<12_500 { rhythm_test_step(g,{}) }
	rhythm_test_gate(g,0)
	rhythm_test_gate(g,1)
	rhythm_test_goal(g)
	assert(t.valid && r.rhythm_proof.phase_total>RHYTHM_EVENTS && r.rhythm_proof.brake_total==2)
	rr_verify_timeline(t,true)
}

rr_verify_timeline :: proc(t:^RT_Tape,long:bool) {
	index:RT_Index
	defer rc_index_close(&index)
	assert(rt_run(t,&index))
	v:RT_View
	defer rt_view_close(&v)
	phase,gate,hold,release:=0,0,0,0
	last:=0
	for marker in index.marks {
		e,ok:=marker.event.(Rhythm_Event)
		if !ok { continue }
		assert(marker.frame==e.tick && e.tick>=last && e.tick>0 && e.tick<=t.n)
		last=e.tick
		rt_seek(t,&v,&index,marker.frame)
		assert(v.g.ticks==e.tick && v.g.rec==nil)
		if rr_brake(e) {
			assert(e.index>=0 && e.index<v.g.rhythm.layout.group_count)
			assert(v.g.rhythm.braked[e.index]==(e.kind==.Brake_On))
			if e.kind==.Brake_On { hold+=1 }
			else { release+=1 }
		} else {
			phase+=1
			if e.kind==.Shutter_On || e.kind==.Shutter_Off {
				assert(e.index>=0 && e.index<v.g.rhythm.layout.shutter_count)
				assert(v.g.rhythm.shutter_live[e.index]==(e.kind==.Shutter_On))
				gate+=1
			}
		}
	}
	assert(gate>0 && hold==1 && release==1 && phase<=RR_PHASE_CAP)
	if long {
		assert(phase==RR_PHASE_CAP)
		fmt.printf("PASS Rhythm timeline cap: %d input ticks, %d phase changes + %d retained real brake changes\n",t.n,phase,hold+release)
	}
	rt_seek(t,&v,&index,t.n)
	assert(v.g.mode==.Review && rt_state_hash(&v.g)==t.verify)
}
