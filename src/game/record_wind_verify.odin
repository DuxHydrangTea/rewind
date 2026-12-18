package game

import "core:fmt"

// No run_init: all runs here use memory-only recording.
verify_wind_recorder :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	launch_wind(g,7)
	wind_walkthrough(g,7)
	t:=&r.tape
	assert(t.valid && t.wind_id==7 && t.start==0 && t.active==g.ticks)
	assert(r.wind_best.ticks==u32(g.ticks) && r.best[0][0].ticks==0 &&
		r.practice_best[0][0].ticks==0 && r.unlocked==0)
	index:RT_Index
	defer rc_index_close(&index)
	assert(rt_run(t,&index))
	collapse,carry:=0,0
	for m in index.marks {
		e,ok:=m.event.(Device_Event)
		if !ok { continue }
		if e.kind==.Collapse { collapse+=1 }
		else if e.kind==.First_Carry { carry+=1 }
		assert(e.index>=0 && e.tick>0 && m.frame>=e.tick)
	}
	assert(collapse==1 && carry==1 && r.wind_proof.n==2)
	h:=rt_header(t)
	assert(rt_get32(h[:],0)==RT_WIND_MAGIC && h[4]==7 &&
		rt_get64(h[:],8)==rt_station_hash(7) && rt_get64(h[:],24)==t.verify)
	saved:=t.wind_id
	t.wind_id=5
	assert(!rt_replay_verify(t))
	t.wind_id=saved
	assert(rt_replay_verify(t))
	fmt.printf("PASS Ga Gio recording: both real markers, scoped PB and exact Station 107 replay %016x\n",t.verify)
}
