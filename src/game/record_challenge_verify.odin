package game

import "core:fmt"

verify_challenge_recording :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	assert(launch_challenge(g,201))
	// Actual upper route passes and is exportable as a private RWC proof.
	for _ in 0..<3250 {
		if g.mode==.Review { break }
		step(g,high_navigator(g))
	}
	z:=&r.tape.challenge
	assert(z.outcome.passed && r.tape.valid && rt_replay_verify(&r.tape))
	h:=rt_header(&r.tape)
	m:=rch_encode_meta(z)
	recovered:RCH_Stamp
	assert(rt_get32(h[:],0)==RCH_MAGIC && rch_decode_meta(&recovered,m[:],201))
	assert(recovered.layout==z.layout && challenge_rules_hash(recovered.rules)==challenge_rules_hash(z.rules))
	saved:=rch_key(z)
	forged:=z.outcome
	forged.jumps+=1
	actual:=z.outcome
	z.outcome=forged
	assert(!rt_replay_verify(&r.tape))
	z.outcome=actual
	assert(launch_challenge(g,201))
	for _ in 0..<3250 {
		if g.mode==.Review { break }
		step(g,navigator(g))
	}
	assert(rch_key(z)==saved && z.outcome.reached && !z.outcome.passed && !z.outcome.echo_ok)
	assert(!r.tape.valid && !rt_replay_verify(&r.tape))
	// Even if the caller fabricates the in-memory valid flag, true failed
	// input cannot match the portal, constraints, and claimed proof at once.
	r.tape.valid=true
	m=rch_encode_meta(z)
	assert(!rch_decode_meta(&recovered,m[:],201) && !rt_replay_verify(&r.tape))
	z.outcome.passed,z.outcome.echo_ok,z.outcome.echoes=true,true,1
	assert(!rt_replay_verify(&r.tape))
	r.tape.valid=false
	fmt.println("PASS L4 recorder: room4 exact pass proof; real failing tape and fabricated metrics are not proofs")
}
