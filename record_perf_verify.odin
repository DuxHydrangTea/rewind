package main

import "core:fmt"
import "core:mem"

// Exercise exact replay after enough real fixed simulation ticks to fill cache.
verify_replay_seek_perf :: proc(wait:=32_000) {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=Game{rec=r}
	load_room(&g,3)
	for _ in 0..<wait { replay_step(&g,{}) }
	for _ in 0..<3500 {
		if g.mode==.Review { break }
		replay_step(&g,navigator(&g))
	}
	t:=&r.tape
	assert(t.valid && t.n>wait && t.n<=RT_LIMIT && g.serial==2)
	index:RT_Index
	defer rc_index_close(&index)
	assert(rt_run(t,&index))
	assert(len(index.snapshots)==RT_MAX_SEEK && cap(index.snapshots)==RT_MAX_SEEK)
	v:RT_View
	defer rt_view_close(&v)
	rt_seek(t,&v,&index,0)
	v.accum,v.slow=0.002,true
	committed:=v.g
	death:=rt_event_target(&index,0,1)
	assert(death>wait)
	rt_request_seek(t,&v,&index,index.snapshots[1].frame+RT_FRAME_BUDGET*4)
	assert(rt_is_seeking(&v) && v.frame==0 && v.slow && !v.paused && v.accum==0.002)
	assert(rt_seek_batch(t,&v,v.seek,RT_FRAME_BUDGET)==.Pending)
	rt_cancel_seek(&v)
	assert(!rt_is_seeking(&v) && mem.compare(mem.ptr_to_bytes(&v.g),mem.ptr_to_bytes(&committed))==0)
	assert(v.frame==0 && v.slow && !v.paused && v.accum==0.002)
	rt_request_seek(t,&v,&index,death)
	for rt_is_seeking(&v) { _ = rt_seek_batch(t,&v,v.seek,RT_FRAME_BUDGET) }
	assert(v.frame==death && v.g.mode==.Rewinding && v.g.serial==1 && v.g.rec==nil)
	rt_request_seek(t,&v,&index,t.n)
	for rt_is_seeking(&v) { _ = rt_seek_batch(t,&v,v.seek,RT_FRAME_BUDGET) }
	assert(v.paused && v.frame==t.n && v.g.mode==.Review && rt_state_hash(&v.g)==t.verify)
	fmt.printf("PASS replay performance: %d recorded inputs, %d checkpoints / %d B backing, exact cancel and finish %016x\n",
		t.n,len(index.snapshots),cap(index.snapshots)*size_of(RT_Snapshot),t.verify)
}
