package main

import "core:fmt"
import "core:os"

// Copied to pristine lan-1/lan-2 sources by the package checker. The old
// implementation generates, serializes and verifies both real input streams.
write_legacy_replays :: proc() {
	if len(os.args)!=2 { os.exit(2) }
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=Game{rec=r}
	restart(&g)
	for _ in 0..<1800 {
		if g.mode==.Review { break }
		step(&g,navigator(&g))
	}
	assert(g.mode==.Review && rt_replay_verify(&r.tape))
	assert(rt_export(r)=="REPLAY SAVED / SEE TERMINAL FOR PATH")
	fmt.printf("OLD_DIGEST 1 %016x\n",r.tape.verify)
	rn_clear_check(r,&g,false)
	assert(rt_export(r)=="REPLAY SAVED / SEE TERMINAL FOR PATH")
	fmt.printf("OLD_DIGEST 4 %016x\n",r.tape.verify)
}
