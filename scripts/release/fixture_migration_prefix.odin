package main

import "core:fmt"

// For pristine LAN10/LAN11 archive builds only. Reach both actual portal
// colliders with the historical fixed-step simulation; do not mint PBs.
write_migration_prefix :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=Game{rec=r}
	restart(&g)
	for room in 0..<2 {
		assert(g.stage==room)
		for _ in 0..<4800 {
			if g.mode==.Review { break }
			replay_step(&g,navigator(&g))
		}
		assert(g.mode==.Review && r.tape.valid && rt_replay_verify(&r.tape))
		assert(rt_export(r)=="REPLAY SAVED / SEE TERMINAL FOR PATH")
		fmt.printf("NATIVE_PREFIX %d %016x\n",room+1,r.tape.verify)
		advance_room(&g)
	}
}
