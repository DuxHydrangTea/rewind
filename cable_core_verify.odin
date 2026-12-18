package main

import "core:fmt"

verify_cable_core :: proc() {
	g:Game
	g.mode,g.lives=.Play,5
	g.level.high_ferry=-1
	build(&g.level,[]Row{{0,600,270,0,0,1},{452,545,638,0,0,0}})
	spawn(&g)
	path:=Cable_Layout{rail_count=1,group_count=1,switch_count=1,selector_count=1}
	path.rails[0]={{102,552},{548,496},{711,496},68,0}
	path.switches[0]={{195,535,30,58},0}
	path.selectors[0]={{235,594,22,8},0}
	assert(cable_layout_ok(&path))
	cable_init(&g,path)
	for _ in 0..<12 { step(&g,{}) }
	assert(!cable_rider(&g))
	step(&g,{action=true})
	assert(cable_rider(&g) && g.cable.trip.rail==0 && !g.cable.trip.alternate)
	start:=g.hero.body
	for _ in 0..<30 { step(&g,{}) }
	assert(g.cable.trip.progress==30 && g.hero.body.x>start.x+140)
	g.challenge.id=CHALLENGE_WORKSHOP // Test chargeable release, not campaign credit.
	step(&g,{jump=true,held=true})
	assert(!cable_rider(&g) && g.hero.vy<0 && g.challenge.jumps==1)
	assert(g.hero.body.x<path.rails[0].primary.x && g.cable.drift_ticks>0)
	fmt.println("PASS Ga Cap #1–3: E only, exact fixed travel, safe jump release")
}

verify_cable_suite :: proc() {
	verify_cable_core()
	verify_cable_safety()
	verify_cable_soak()
	verify_cable_rooms()
	verify_cable_visual()
	verify_cable_recorder()
}

// Short authored-shaped fixtures use normal control/state transitions; only
// their fixed geometry differs from the optional chapter's seven rooms.
cable_safety_board :: proc(g:^Game,wall:bool) {
	g^=Game{mode=.Play,lives=5,practice=true}
	g.level.high_ferry=-1
	build(&g.level,[]Row{{0,580,430,90,0,1},{830,580,420,0,0,0}})
	if wall {
		g.level.tiles[2]=Tile{{276,465,12,100},276,0,0,false}
		g.level.count+=1
	}
	spawn(g)
	l:=Cable_Layout{rail_count=1,group_count=2,switch_count=1,selector_count=1}
	l.rails[0]={{125,532},{715,529},{258,479},115,0}
	l.switches[0]={{40,520,47,50},0}
	l.selectors[0]={{172,580,40,8},1}
	cable_init(g,l)
}
verify_cable_safety :: proc() {
	g:Game
	cable_safety_board(&g,true)
	// A reach-sized gap is not a licence to snap through a thin blocker.
	g.cable.layout.switch_count=0
	g.cable.layout.rails[0].start={110,532}
	assert(cable_attach_index(&g)==0)
	g.level.tiles[2]=Tile{{104,500,9,60},104,0,0,false}
	assert(cable_attach_index(&g)<0)
	step(&g,{action=true})
	assert(!cable_rider(&g) && g.hero.body.x==58)

	cable_safety_board(&g,true)
	for _ in 0..<19 { step(&g,{axis=1}) }
	step(&g,{action=true})
	assert(cable_rider(&g) && !g.cable.trip.alternate)
	for _ in 0..<90 { if !cable_rider(&g) { break }; step(&g,{}) }
	assert(!cable_rider(&g) && g.hero.body.x+PW<=276.001 && g.cable.drift_ticks==0 && !g.finished_run)
	e,ok:=cable_event(&g,g.cable.event_seq)
	assert(ok && e.kind==.Blocked)

	cable_safety_board(&g,false)
	// A genuine console interaction before any mount selects the alternate
	// branch, and changes nothing in the unlinked group's manual state.
	step(&g,{action=true})
	assert(cable_branch(&g,0) && !cable_branch(&g,1) && !cable_rider(&g))
	for _ in 0..<19 { step(&g,{axis=1}) }
	step(&g,{action=true})
	assert(cable_rider(&g) && g.cable.trip.alternate)
	for _ in 0..<44 { step(&g,{}) }
	p:=g.hero
	assert(p.body.x>140 && p.body.y<532)
	// Directly inspect lawful vs invalid current-route restoration against
	// an actual recent sample without mutating any world history/genesis.
	j:=cable_sample_trip(cable_past(&g,0))
	q:=past_frame(&g,0).player
	assert(j.active && cable_resume_grip(&g,q,j))
	g.cable.manual[0]=false
	assert(!cable_resume_grip(&g,q,j) && cable_safe_detach(&g,q.body))
	g.preview,g.preview_ago,g.restore_ok=q,0,true
	finish_rewind(&g)
	assert(g.hero.body==q.body && !cable_rider(&g) && !cable_branch(&g,0) && g.history_count==0)

	// Real late dismount and thorn death. Rewind views the actual mounted
	// path in history, but cannot refund world/active time or create a clear.
	cable_safety_board(&g,false)
	// Deliberately arrange the marked sensor just below the first spike
	// tip. The new colliding death echo, not a test write, flips group 0.
	g.cable.layout.selectors[0]={{320,576,106,8},0}
	for _ in 0..<19 { step(&g,{axis=1}) }
	step(&g,{action=true})
	assert(cable_rider(&g) && !g.cable.trip.alternate)
	for _ in 0..<38 { step(&g,{}) }
	assert(cable_rider(&g) && g.cable.trip.progress==38)
	step(&g,{action=true})
	for _ in 0..<200 {
		if g.mode!=.Play { break }
		step(&g,{axis=1})
	}
	assert(g.mode==.Rewinding && g.serial==1 && g.count==1 && g.death_kind==.Thorns && !g.finished_run)
	if !cable_branch(&g,0) { fmt.println("Selector fixture missed",g.bodies[0].box,g.cable.layout.selectors[0].box) }
	assert(cable_branch(&g,0) && !cable_branch(&g,1) && !g.cable.manual[0])
	frozen,active:=g.time,g.ticks
	mounted:=0
	for i in 0..<g.rewind_count {
		sample:=g.rewind_route[i]
		if sample>=0 && cable_sample_trip(cable_past(&g,int(sample))).active { mounted+=1 }
	}
	if mounted<20 {
		all:=0
		for i in 0..<g.history_count { if cable_sample_trip(cable_past(&g,i)).active { all+=1 } }
		fmt.println("Cable historical grip fixture",mounted,all,"history/route",g.history_count,g.rewind_count,g.rewind_ago,"ticks",g.ticks,g.hero.body)
	}
	assert(mounted>=20)
	for _ in 0..<180 {
		if g.mode!=.Rewinding { break }
		step(&g,{})
	}
	assert(g.mode==.Play && g.time==frozen && g.ticks==active && !g.finished_run && g.count==1 && cable_branch(&g,0))
	step(&g,{})
	assert(g.ticks==active+1 && g.time>frozen)
	fmt.printf("PASS Ga Cap #3–6/#27: true wall block at solid boundary; keyed branch; safe authentic detach; %d mounted rewind samples, no clear or clock refund\n",mounted)
}

cable_soak_run :: proc(g:^Game) -> (int,int,u64) {
	g^=Game{mode=.Play,lives=5,practice=true}
	g.level.high_ferry=-1
	build(&g.level,[]Row{{0,580,1280,0,0,1}})
	spawn(g)
	l:=Cable_Layout{rail_count=1}
	l.rails[0]={{101,532},{171,498},{},41,-1}
	cable_init(g,l)
	mounts,releases:=0,0
	for i in 0..<33_600 {
		assert(g.mode==.Play && !g.finished_run)
		if cable_rider(g) {
			if g.cable.trip.progress>=23 && mounts%2==0 {
				step(g,{action=true})
				releases+=1
			} else { step(g,{}) }
		} else if cable_attach_index(g)>=0 && (i%5==0) {
			step(g,{action=true})
			mounts+=1
		} else {
			dir:=f32(0)
			dx:=g.hero.body.x+PW/2-101
			if dx>3 { dir=-1 }
			if dx< -3 { dir=1 }
			step(g,{axis=dir})
		}
		assert(g.count<=MAX_BODIES && g.hero.body.x>=0 && g.hero.body.x+PW<=g.level.width)
	}
	assert(g.ticks==33_600 && g.history_count==PAST_CAP && mounts>200 && releases>80 && g.cable.event_seq>CABLE_EVENTS)
	assert(past_frame(g,REWIND_TICKS-1).tick==g.ticks-REWIND_TICKS)
	_,old:=cable_event(g,g.cable.event_seq-CABLE_EVENTS)
	_,newest:=cable_event(g,g.cable.event_seq)
	assert(!old && newest)
	return mounts,releases,g.cable.event_digest
}
verify_cable_soak :: proc() {
	g:=new(Game)
	defer free(g)
	a,b,h:=cable_soak_run(g)
	c,d,k:=cable_soak_run(g)
	assert(a==c && b==d && h==k)
	fmt.printf("PASS Ga Cap #28: 2 x 33600 active ticks, %d attaches/%d manual releases, bounded frame/event rollover %016x\n",a,b,h)
}
