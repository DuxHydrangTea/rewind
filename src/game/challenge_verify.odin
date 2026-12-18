package game

import "core:fmt"

verify_challenges :: proc() {
	g:=new(Game)
	defer free(g)
	verify_challenge_counters(g)
	verify_challenge_routes(g)
}

verify_challenge_counters :: proc(g:^Game) {
	assert(challenge_rules_valid(CHALLENGE_OPEN))
	assert(!challenge_rules_valid({max_echoes=-2,max_jumps=-1,max_ticks=-1}))
	assert(challenge_rules_hash({max_echoes=0,max_jumps=-1,max_ticks=-1})!=challenge_rules_hash(CHALLENGE_OPEN))
	assert(launch_challenge(g,203))
	assert(g.challenge.id==203 && g.rec==nil && g.ticks==0)
	assert(!challenge_attach(g,203,CHALLENGE_OPEN)) // no silent mid-run relaxation
	assert(!challenge_terminal(g,203,challenge_rules_hash(g.challenge.rules),
		{reached=true,passed=true,echo_ok=true,jump_ok=true,time_ok=true,beacon_ok=true}))
	// Buffer at the end of a hitless fall. Pressing the button before
	// contact does not count; the following actual launch does.
	g.hero.body.y-=0.5
	g.hero.ground=GROUND_AIR
	g.hero.grace=0
	g.hero.vy=120
	step(g,{jump=true,held=true})
	assert(g.challenge.jumps==0 && g.hero.ground>=0)
	step(g,{held=true})
	assert(g.challenge.jumps==1 && g.hero.vy<0)
	now:=g.ticks
	g.mode=.Pause
	for _ in 0..<185 { step(g,{jump=true}) }
	assert(g.ticks==now && challenge_outcome(g).ticks==now)
	g.mode=.Play
	for _ in 0..<90 { step(g,{}) }
	kill(g)
	now=g.ticks
	settle_rewind(g)
	assert(g.ticks==now && challenge_outcome(g).echoes==1 && challenge_outcome(g).ticks==now)
	assert(!challenge_outcome(g).reached)
	fmt.println("PASS L4 #9–12: cap 0 is real, actual takeoff not buffered press, active ticks exclude pause/rewind, counters are distinct")
}

verify_challenge_routes :: proc(g:^Game) {
	g.unlocked=2
	for id in 201..=203 {
		assert(launch_challenge(g,id))
		assert(g.practice && g.unlocked==2 && g.rec==nil)
		if id==201 {
			for _ in 0..<3250 {
				if g.mode==.Review { break }
				step(g,high_navigator(g))
			}
			assert(g.route_high && g.serial==1)
		} else { wind_walkthrough(g,g.wind_id) }
		outcome:=challenge_outcome(g)
		sig:=challenge_rules_hash(g.challenge.rules)
		assert(outcome.reached && outcome.passed && g.unlocked==2)
		assert(challenge_terminal(g,id,sig,outcome))
		altered:=outcome
		altered.jumps+=1
		assert(!challenge_terminal(g,id,sig,altered))
		assert(!challenge_terminal(g,id,sig~1,outcome))
		fmt.println("PASS L4 authored challenge",id,": exact native clear",outcome)
		advance_room(g)
		assert(g.mode==.Won && g.unlocked==2 && challenge_outcome(g)==outcome)
	}
	// Ordinary low route really reaches the same exit in the same room,
	// but spends two echoes; no forged good counters can certify it.
	assert(launch_challenge(g,201))
	for _ in 0..<3250 {
		if g.mode==.Review { break }
		step(g,navigator(g))
	}
	bad:=challenge_outcome(g)
	assert(g.mode==.Review && bad.reached && bad.echoes==2 && !bad.echo_ok && !bad.passed)
	assert(!challenge_terminal(g,201,challenge_rules_hash(g.challenge.rules),bad))
	fake:=bad
	fake.echoes,fake.echo_ok,fake.passed=1,true,true
	assert(!challenge_terminal(g,201,challenge_rules_hash(g.challenge.rules),fake))
	assert(launch_challenge(g,202))
	for _ in 0..<150 { step(g,{}) }
	wind_walkthrough(g,g.wind_id)
	bad=challenge_outcome(g)
	assert(bad.reached && !bad.passed && !bad.time_ok && bad.ticks==556)
	assert(!challenge_terminal(g,202,challenge_rules_hash(g.challenge.rules),bad))

	assert(launch_challenge(g,203))
	for _ in 0..<2 {
		assert(g.hero.ground>=0)
		step(g,{jump=true,held=true})
		for _ in 0..<110 { step(g,{held=true}) }
	}
	wind_walkthrough(g,g.wind_id)
	bad=challenge_outcome(g)
	assert(bad.reached && !bad.passed && !bad.jump_ok && bad.jumps==4 && bad.beacons==0)

	// A missing-history hazard fixture, then a complete native path. Nothing
	// edits the recorded outcome; the real restore increments the counter.
	assert(launch_challenge(g,203))
	g.hero.body={80,H-50,PW,PH}
	g.hero.ground=GROUND_AIR
	traps_and_flags(g)
	assert(g.mode==.Play && g.beacon_returns==1)
	wind_walkthrough(g,g.wind_id)
	bad=challenge_outcome(g)
	assert(bad.reached && !bad.passed && !bad.beacon_ok && bad.beacons==1 && bad.jumps==2)
	fmt.println("PASS L4 #16/#30: goal genuinely reached with excess echoes, time, jumps or beacon yet still uncertified; forged claims rejected")
}
