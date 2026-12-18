package game

import "core:fmt"

verify_round_one :: proc() {
	verify_access_round_one()
	verify_obstructed_beacon()
	verify_echo_capacity()
	verify_double_hazard()
	verify_checkpoint_drill()
	verify_landing_hint()
}

verify_obstructed_beacon :: proc() {
	g:Game
	restart(&g)
	center:=checkpoint_player(&g)
	g.hero=center
	kill(&g)
	assert(g.mode==.Play && g.beacon_notice>0 && g.lives==LIVES-1)
	assert(past_clear(&g,g.hero) && !overlap(g.hero.body,g.bodies[0].box))
	assert(abs(g.hero.body.x-center.body.x)==PW && g.hero.body.y==center.body.y)
	fmt.println("PASS L1 #7: covered beacon relocates to nearest exact clear supported edge")
}

verify_echo_capacity :: proc() {
	g:Game
	restart(&g)
	for i in 0..<MAX_BODIES {
		g.hero.body={100+f32(i*40),500,PW,PH}
		leave_echo(&g)
	}
	g.hero.body={100,500-PH,PW,PH}
	g.hero.ground=ECHO_BASE
	assert(echo_retirement(&g)==1)
	leave_echo(&g)
	assert(g.count==MAX_BODIES && g.bodies[0].number==1 && g.hero.ground==ECHO_BASE)
	assert(g.fading.number==2 && g.echo_alert>0)
	g.hero.ground=GROUND_AIR
	g.hero.body={69,500-PH,PW,PH} // just five px overlap at the edge
	assert(echo_retirement(&g)==1)
	g.hero.body.x=64
	assert(echo_retirement(&g)==0)
	fmt.println("PASS L1 #9: bounded echo ledger protects both tracked support and real edge contact")
}

verify_double_hazard :: proc() {
	g:Game
	restart(&g)
	g.hero=checkpoint_player(&g)
	kill(&g,.Thorns)
	assert(g.mode==.Play && g.count==1)
	kill(&g,.Laser)
	assert(g.mode==.Play && g.count==1 && g.lives==LIVES-1 && g.death_kind==.Thorns)
	step(&g,{})
	kill(&g,.Laser)
	assert(g.count==2 && g.lives==LIVES-2)
	fmt.println("PASS L1 #10: same-tick hazards debit once even with immediate no-motion restoration")
}

verify_checkpoint_drill :: proc() {
	g,saved:=new(Game),new(Game)
	defer free(g); defer free(saved)
	load_room(g,3)
	g.unlocked=4
	g.lives=2
	activate_checkpoint(g,2)
	g.time=26
	g.mode=.Pause
	r:=new(Run_Recorder)
	defer free(r)
	g.rec=r
	r.unlocked=5
	before:=r.unlocked
	assert(begin_checkpoint_drill(g,saved))
	assert(g.checkpoint_drill && g.practice && g.rec==nil && g.mode==.Play)
	assert(g.level.checkpoint==2 && g.hero.body==safe_beacon(g).body)
	for _ in 0..<3 {
		step(g,{axis=1})
		kill(g)
		settle_rewind(g)
	}
	assert(g.lives==2 && r.unlocked==before)
	end_checkpoint_drill(g,saved)
	assert(!g.practice && g.mode==.Pause && g.rec==r && g.time==26 && g.count==0 && g.unlocked==4)
	fmt.println("PASS L1 #12: exact checkpoint drill and byte-stable campaign fields restored on exit")
}

verify_landing_hint :: proc() {
	g:Game
	restart(&g)
	p:=Player{body={80,382,PW,PH},vy=-115,ground=GROUND_AIR}
	b,ok:=landing_hint(&g,p)
	assert(ok && b.y==g.level.tiles[0].box.y)
	p.body.x=404
	_,ok=landing_hint(&g,p)
	assert(!ok) // marked thorns, never promise an unsafe landing
	g.preview=Player{body={80,400,PW,PH},vy=110,ground=GROUND_AIR}
	g.restore_ok=true
	g.mode=.Rewinding
	finish_rewind(&g)
	assert(g.mode==.Play && g.return_landing_time>0)
	for _ in 0..<90 { if g.hero.ground>=0 { break }; step(&g,{}) }
	assert(g.hero.ground==0 && g.return_landing_time==0)
	fmt.println("PASS L1 #8: neutral prediction lands on real floor, rejects thorns, and clears on touchdown")
}
