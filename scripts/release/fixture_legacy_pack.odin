// Copied only into the exact archived LAN8 source by the LAN9 release
// verifier. The old executable produces all five original native proofs.
package main

import "core:fmt"
import "core:os"

write_legacy_pack :: proc() {
	if len(os.args)!=3 { os.exit(2) }
	dir:=os.args[2]
	s:=new(Pack_Session)
	defer free(s)
	sample_pack(&s.layout)
	data,ok:=pack_encode(&s.layout)
	assert(ok)
	defer delete(data)
	path:=fmt.aprintf("%s/test-benches.rpk",dir)
	defer delete(path)
	assert(pack_write_new(path,data))
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g.rec=r
	for i in 0..<s.layout.count {
		assert(pack_launch_room(g,s,i,false))
		sample_pack_walkthrough(g,i)
		t:=&r.tape
		assert(g.mode==.Review && s.cleared[i] && t.valid && rt_replay_verify(t))
		p:=fmt.aprintf("%s/pack-%d.rewind",dir,i+1)
		assert(pk_write_replay(t,p))
		delete(p)
	}
}
