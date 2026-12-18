package main

import "core:fmt"

verify_suspend_migration :: proc() {
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g.rec,g.difficulty,g.time=r,.Assist,1.375
	load_room(g,0)
	for _ in 0..<136 { if g.mode==.Rewinding { finish_rewind(g) }; step(g,{axis=1}) }
	assert(g.serial==1 && g.mode==.Play)
	p:=suspend_build(g)
	defer delete(p)
	assert(len(p)>SUSPEND_HEAD)
	canonical:=rt_get64(p,32)
	// Test framing variants here; archive tests use packets emitted
	// separately by the genuine numbered binaries.
	for engine,i in SUSPEND_LEGACY_SIM {
		rt_u64(p,16,engine)
		builds:=SUSPEND_LEGACY_BUILD
		rt_u64(p,24,builds[i])
		rt_u64(p,72,suspend_packet_checksum(p))
		unchanged:=rt_get64(p,72)
		assert(suspend_known_legacy(p)!="")
		migrated,status:=suspend_migrate(p,.Assist)
		defer delete(migrated)
		assert(status==.Ready && rt_get64(p,72)==unchanged)
		assert(rt_get64(migrated,32)==canonical && suspend_open_packet(migrated,.Assist,nil)==.Ready)
		assert(suspend_open_packet(p,.Assist,nil)==.Mismatch)
		_,wrong:=suspend_migrate(p,.Hard)
		assert(wrong==.Wrong_Mode)
		rt_u64(p,64,rt_get64(p,64)~1)
		rt_u64(p,72,suspend_packet_checksum(p))
		_,layout:=suspend_migrate(p,.Assist)
		assert(layout==.Layout_Mismatch)
		rt_u64(p,64,suspend_layout(0,.Assist))
	}
	rt_u64(p,32,canonical~1)
	rt_u64(p,72,suspend_packet_checksum(p))
	_,wrong_state:=suspend_migrate(p,.Assist)
	assert(wrong_state==.State_Mismatch)
	// A real campaign terminal with a rechecksummed, internally plausible
	// legacy envelope is still not an unfinished suspend.
	for _ in 0..<2400 {
		if g.mode==.Review { break }
		replay_step(g,navigator(g))
	}
	assert(g.mode==.Review && g.finished_run && r.tape.valid)
	ended:=make([]byte,SUSPEND_HEAD+r.tape.n)
	defer delete(ended)
	copy(ended[:SUSPEND_HEAD],p[:SUSPEND_HEAD])
	copy(ended[SUSPEND_HEAD:],r.tape.data[:r.tape.n])
	rt_u32(ended,8,u32(r.tape.n))
	rt_u64(ended,32,suspend_digest(g))
	rt_u32(ended,40,u32(g.lives))
	rt_u32(ended,44,u32(g.serial))
	rt_u32(ended,48,u32(g.level.checkpoint))
	rt_u32(ended,52,transmute(u32)g.scroll)
	rt_u32(ended,56,transmute(u32)g.camera_look)
	rt_u64(ended,72,suspend_packet_checksum(ended))
	_,terminal:=suspend_migrate(ended,.Assist)
	assert(terminal==.Run_Already_Ended)
	fmt.println("PASS migration native: legacy allowlist, wrong mode/layout refusal, exact complete pose/history digest, actual completed-input packet refused, original unchanged")
}
