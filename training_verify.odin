package main

import "core:fmt"

verify_round_two_training :: proc() {
	g:=new(Game)
	defer free(g)
	t:=new(Training)
	defer free(t)
	training_init(t)
	defer training_close(t)
	verify_training_rate(g,t)
	verify_training_bookmark(g,t)
	verify_training_clear(g,t)
}

verify_training_rate :: proc(g:^Game,t:^Training) {
	restart(g)
	t.slow=true
	assert(training_frame_time(g,t,0.08)==0.08)
	begin_practice(g,0)
	assert(training_frame_time(g,t,0.08)==0.04)
	a,b:=new(Game),new(Game)
	defer free(a); defer free(b)
	a^,b^=g^,g^
	t.slow=true
	for _ in 0..<120 {
		step(a,{axis=1})
		sim:=training_frame_time(b,t,2*STEP)
		assert(sim==STEP)
		// Same input per tick produces the same position and world phase.
		step(b,{axis=1})
	}
	assert(a.ticks==b.ticks && a.hero==b.hero && a.time==b.time && a.mode==b.mode)
	b.mode=.Rewinding
	assert(training_frame_time(b,t,0.08)==0.08)
	fmt.println("PASS L2 #9: practice half wall-clock, same fixed ticks; campaign and rewind FX unchanged")
}

verify_training_bookmark :: proc(g:^Game,t:^Training) {
	g.unlocked=4
	begin_practice(g,4)
	g.time=1.39
	move_ferry(g)
	ferry:=g.level.tiles[2].box
	g.hero=Player{body={ferry.x+18,ferry.y-PH,PW,PH},ground=2,face=-1,grace=COYOTE}
	t.slow=true
	g.mechanisms.shortcut=true
	g.mechanisms.pulse_again=g.time+2
	g.mechanisms.beam_off=g.time+0.35
	g.hero.buffer=0.03
	add_past(g)
	g.hero.body.x-=16
	leave_echo(g)
	g.hero.body.x+=64
	t.attempts,t.landings=8,6
	assert(training_tag(g,t))
	saved:=t.bookmark
	assert(saved.hero.body==g.hero.body && saved.hero.ground==2 && saved.time==g.time)
	for _ in 0..<18 { step(g,{axis=1}) }
	assert(g.time!=saved.time && g.level.tiles[2].box.x!=saved.level.tiles[2].box.x)
	g.count=0
	g.mechanisms={}
	g.history_count=0
	assert(training_reset_tag(g,t))
	assert(g.time==saved.time && g.ticks==saved.ticks && g.level.tiles[2]==saved.level.tiles[2])
	assert(g.hero==saved.hero && g.mechanisms==saved.mechanisms && g.history_count==saved.history_count)
	assert(g.count==1 && g.bodies[0]==saved.bodies[0] && g.practice && g.rec==nil)
	assert(t.attempts==8 && t.landings==6 && t.slow)
	g.hero.ground=GROUND_AIR
	assert(!training_tag(g,t) && t.marked)
	g.practice=false
	assert(!training_tag(g,t) && !training_reset_tag(g,t))
	fmt.println("PASS L2 #10–12: exact safe ferry bookmark restores clock, beam/circuit, echo, player and history; attempts persist")
}

verify_training_clear :: proc(g:^Game,t:^Training) {
	g.unlocked=0
	training_start(g,t,.Turn)
	for _ in 0..<50 { training_step(g,t,{axis=1}) }
	for i in 0..<90 { training_step(g,t,{axis=1 if i<25 else -1,jump=i==0,held=true}) }
	assert(g.mode==.Won && t.attempts==1 && t.landings==1 && g.rec==nil && g.unlocked==0)

	training_start(g,t,.Ferry)
	for _ in 0..<1800 {
		if g.mode==.Won { break }
		training_step(g,t,navigator(g))
	}
	assert(g.mode==.Won && t.ferry_used && g.hero.ground==2 && g.unlocked==0 && g.rec==nil)

	training_start(g,t,.Echo)
	for _ in 0..<1800 {
		if g.mode==.Won { break }
		training_step(g,t,navigator(g))
	}
	assert(g.mode==.Won && t.echo_used && g.count>0 && t.deaths>0 && g.hero.ground==1)
	assert(g.unlocked==0 && g.rec==nil)
	training_start(g,t,.Echo)
	assert(t.attempts==0 && t.landings==0 && t.deaths==0 && !t.echo_used && g.mode==.Play)
	fmt.println("PASS L2 #13–16: real inputs clear midair reverse, ferry timing and solid echo drills, fresh profile, replayable")
}
