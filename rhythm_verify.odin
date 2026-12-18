package main

import "core:fmt"

rhythm_core_fixture :: proc(g:^Game) {
	g^=Game{mode=.Play,practice=true,difficulty=.Standard,lives=5}
	g.level.high_ferry=-1
	build(&g.level,[]Row{{0,560,1280,0,0,1}})
	g.level.portal={1210,510}
	l:=&g.rhythm.layout
	l.group_count,l.shutter_count,l.platform_count,l.brake_count,l.switch_count=2,1,1,1,1
	l.groups[0],l.groups[1]={30,0},{48,0}
	l.shutters[0]={{300,434,32,126},0,6,21}
	l.platforms[0]={{580,458,88,14},1,2,10}
	l.brakes[0]={{190,560,67,8},0}
	l.switches[0]={{482,515,23,32},1}
	assert(rhythm_check(&g.level,l))
	spawn(g)
	rhythm_init(g)
}

verify_rhythm_core :: proc() {
	g:=new(Game)
	defer free(g)
	rhythm_core_fixture(g)
	assert(rhythm_window(31,32,30,5) && rhythm_window(2,32,30,5) && !rhythm_window(3,32,30,5))
	for i in 1..=580 {
		step(g,{})
		assert(g.rhythm.clock[0]==i%30 && g.rhythm.clock[1]==i%48)
		assert(g.rhythm.shutter_live[0]==rhythm_window(i%30,30,6,21))
		assert(g.rhythm.platform_live[0]==rhythm_window(i%48,48,2,10))
	}
	fmt.println("PASS L9 #1/#3: exact 580 integer ticks, seam, and independent shutter/platform duty windows")

	rhythm_core_fixture(g)
	g.hero.body.x=308
	for _ in 0..<8 { step(g,{}) }
	assert(g.rhythm.shutter_held[0] && !g.rhythm.shutter_live[0])
	assert(!past_clear(g,g.hero)) // never rewind into a due-but-waiting closure
	g.hero.body.x=120
	step(g,{})
	assert(g.rhythm.shutter_live[0] && !g.rhythm.shutter_held[0])
	g.hero.body.x=298-PW
	step(g,{axis=1})
	assert(g.hero.body.x+PW<=300 && !overlap(g.hero.body,g.rhythm.layout.shutters[0].box))
	rhythm_core_fixture(g)
	g.hero.body.x=303
	leave_echo(g)
	g.hero=checkpoint_player(g)
	for _ in 0..<8 { step(g,{}) }
	assert(g.rhythm.shutter_held[0] && !g.rhythm.shutter_live[0] && g.count==1)
	assert(overlap(g.bodies[0].box,g.rhythm.layout.shutters[0].box))
	g.bodies[0].box.x=350
	step(g,{})
	assert(g.rhythm.shutter_live[0] && !overlap(g.bodies[0].box,g.rhythm.layout.shutters[0].box))
	fmt.println("PASS L9 #2: live solid collision, actor/echo hold separately, unsafe rewind endpoint refused")

	rhythm_core_fixture(g)
	for _ in 0..<4 { step(g,{}) }
	p:=g.hero
	p.body={600,458-PH,PW,PH}
	p.ground=RHYTHM_BASE+MAX_RHYTHM_SHUTTERS
	assert(past_clear(g,p))
	g.hero=p
	for _ in 0..<9 { step(g,{}) }
	assert(!g.rhythm.platform_live[0] && g.hero.ground==GROUND_AIR && !past_clear(g,p))
	fmt.println("PASS L9 #3: live phased foothold, actual disappearing support, unsafe old snapshot refused")

	rhythm_core_fixture(g)
	for _ in 0..<18 { step(g,{axis=1}) }
	g.hero.body.x=208
	step(g,{action=true})
	assert(g.count==1 && g.serial==1 && g.death_kind==.Rhythm && g.mode==.Rewinding)
	phase:=g.rhythm.clock
	for _ in 0..<15 { step(g,{}) }
	assert(g.rhythm.clock==phase)
	finish_rewind(g)
	assert(g.mode==.Play && g.rhythm.clock==phase)
	for _ in 0..<8 { step(g,{}) }
	assert(g.rhythm.braked[0] && !g.rhythm.braked[1] && g.rhythm.clock[0]==phase[0])
	assert(g.rhythm.clock[1]==(phase[1]+8)%48)
	g.hero.body.x=485
	before:=g.rhythm.clock[1]
	step(g,{action=true})
	assert(g.rhythm.flipped[1] && !g.rhythm.flipped[0] && g.rhythm.clock[1]==(before+1)%48)
	assert(rhythm_phase(g,1)==(before+1+24)%48)
	g.bodies[0].box.x=82
	step(g,{})
	assert(!g.rhythm.braked[0] && g.rhythm.clock[0]==(phase[0]+1)%30)
	rhythm_init(g)
	assert(g.rhythm.clock[0]==0 && !g.rhythm.flipped[1] && !g.rhythm.braked[0] && g.rhythm.event_seq==0)
	fmt.println("PASS L9 #4/#5/#6: real echo sacrifice brakes one channel, E flips linked phase only, rewind preserves and reset clears")
}

rhythm_soak_mix :: proc(h:u64,n:int) -> u64 { return (h~u64(n))*1099511628211 }

rhythm_soak :: proc() -> u64 {
	g:=new(Game)
	defer free(g)
	rhythm_core_fixture(g)
	r:=&g.rhythm
	// Stress starts on both edges of a real gate. These two fixtures give
	// reproducible occupancies; the authored-room suite separately supplies
	// ordinary controls from door to portal.
	g.hero.body.x=304
	for _ in 0..<8 { step(g,{}) }
	assert(r.shutter_held[0] && !r.shutter_live[0])
	kill(g,.Rhythm)
	if g.mode==.Rewinding { finish_rewind(g) }
	assert(g.count==1 && g.mode==.Play && past_clear(g,g.hero))
	assert(overlap(g.bodies[0].box,r.layout.shutters[0].box))
	h:=u64(14695981039346656037)
	holds,solids,platforms:=0,0,0
	for i in 0..<32400 {
		mode,phase:=g.mode,r.clock
		if i==544 { g.bodies[0].box.x=351 } // remove the deliberate test obstruction
		axis:=f32(1) if (i/160)%2==0 else -1
		cmd:=Controls{axis=axis,jump=i%109==30,held=i%109>=30 && i%109<68,
		              push=i%160<63,action=i%101==12}
		step(g,cmd)
		assert(g.mode==.Play || g.mode==.Rewinding)
		assert(g.count<=MAX_BODIES && r.clock[0]>=0 && r.clock[0]<30 &&
		       r.clock[1]>=0 && r.clock[1]<48)
		if mode==.Rewinding { assert(r.clock==phase) }
		if r.shutter_held[0] { holds+=1 }
		if r.shutter_live[0] { solids+=1 }
		if r.platform_live[0] { platforms+=1 }
		assert(!rhythm_solid_overlap(g,g.hero.body))
		for e in g.bodies[:g.count] { assert(!rhythm_solid_overlap(g,e.box)) }
		for c in r.clock[:2] { h=rhythm_soak_mix(h,c) }
		h=rhythm_soak_mix(h,int(r.shutter_live[0])+2*int(r.platform_live[0])+4*int(r.shutter_held[0]))
		h=rhythm_soak_mix(h,r.event_seq+g.serial)
	}
	assert(holds>20 && solids>100 && platforms>100 && r.event_seq>RHYTHM_EVENTS)
	_,old:=rhythm_event(g,1)
	now,ok:=rhythm_event(g,r.event_seq)
	assert(!old && ok && now.tick<=g.ticks)
	return h
}

verify_rhythm_soak :: proc() {
	g:=new(Game)
	defer free(g)
	rhythm_core_fixture(g)
	g.hero.body={610,460,PW,PH}
	g.hero.ground=GROUND_AIR
	step(g,{})
	step(g,{})
	assert(g.rhythm.platform_held[0] && !g.rhythm.platform_live[0] && !past_clear(g,g.hero))
	g.hero=checkpoint_player(g)
	step(g,{})
	assert(g.rhythm.platform_live[0] && !g.rhythm.platform_held[0])
	a:=rhythm_soak()
	b:=rhythm_soak()
	assert(a==b)
	fmt.printf("PASS L9 #28: two 32400-step soaks; held shutter and appearing deck, player/echo never penetrated, verified ring wrap %016x\n",a)
}

verify_rhythm_suite :: proc() {
	verify_rhythm_core()
	verify_rhythm_rooms()
	verify_rhythm_soak()
	verify_rhythm_recorder()
	verify_rhythm_visual()
}
