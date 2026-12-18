// This test driver can also be compiled against the untouched LAN20 source.
// Produces only actual authored inputs for the rough upper route in room 703.
package main

import g "./src/game"
import "core:fmt"
import "core:os"

main :: proc() {
	assert(len(os.args)==2)
	world:=new(g.Game)
	defer free(world)
	r:=new(g.Run_Recorder)
	defer { g.run_close(r); free(r) }
	assert(g.launch_momentum(world,703,false) && g.momentum_proof_attach(r,world))
	assert(g.momentum_walkthrough(world,703,true))
	assert(world.ticks==635 && world.finished_run && g.rt_replay_verify(&r.tape))
	assert(g.rt_write_tape(&r.tape,os.args[1])==nil)
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}
