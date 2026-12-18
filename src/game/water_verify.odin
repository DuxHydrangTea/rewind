package game

import "core:fmt"

verify_water_suite :: proc() {
	verify_water_core()
	verify_water_returns()
	verify_water_rooms()
	verify_water_drill()
	verify_water_soak()
	verify_tide_recorder()
	verify_water_visual()
}

water_core_fixture :: proc(g:^Game, depth:f32, current:Vec={}, marked:bool=false) {
	g^=Game{mode=.Play,lives=5,difficulty=.Standard,practice=true}
	g.level.high_ferry=-1
	build(&g.level,[]Row{{0,560,1279,0,0,1}})
	g.level.portal={1150,502}
	g.water.layout.basin_count=1
	g.water.layout.basins[0]={{0,390,600,170},depth,current,marked}
	spawn(g)
	water_init(g)
}

verify_water_core :: proc() {
	g:=new(Game)
	defer free(g)
	water_core_fixture(g,0)
	step(g,{axis=1})
	dry:=g.hero.body.x
	water_core_fixture(g,20)
	step(g,{axis=1})
	assert(g.hero.body.x<dry && !water_head_under(g,g.hero.body) && g.water.air==WATER_AIR_TICKS)
	water_core_fixture(g,170,{126,0})
	origin:=g.hero.body.x
	step(g,{})
	assert(g.hero.body.x>origin && water_head_under(g,g.hero.body) && g.water.air==WATER_AIR_TICKS-1)
	water_core_fixture(g,170,{-126,0})
	origin=g.hero.body.x
	step(g,{})
	assert(g.hero.body.x<origin)
	fmt.println("PASS L7 #1/#2: shallow drag, two directions of real deep current, active air usage only submerged")

	water_core_fixture(g,170,{},true)
	g.water.layout.basins[0].box.x=240
	g.water.layout.basins[0].box.width=360
	g.hero.body.x=440
	g.hero.body.y=500
	kill(g,.Drown)
	if g.mode==.Rewinding { finish_rewind(g) }
	before:=g.bodies[0].box
	for _ in 0..<24 { water_step(g,{}) }
	assert(g.bodies[0].box.x==before.x && g.bodies[0].box.y<before.y)
	assert(g.bodies[0].box.width==PW && g.bodies[0].box.height==PH)
	ev,ok:=water_event(g,g.water.event_seq)
	assert(ok && ev.kind==.Float && ev.value==g.bodies[0].number)
	g.water.layout.basins[0].float_echo=false
	before=g.bodies[0].box
	for _ in 0..<24 { water_step(g,{}) }
	assert(g.bodies[0].box==before)
	fmt.println("PASS L7 #3: marked echo buoyancy is real and solid; unmarked echo never moves")

	water_core_fixture(g,20)
	g.water.layout.valve_count=1
	g.water.layout.valves[0]={{65,513,23,30},0,140}
	assert(water_check(&g.level,&g.water.layout))
	step(g,{axis=-1,action=true})
	assert(g.water.open[0] && g.water.target[0]==140 && g.water.depth[0]>20 && g.water.depth[0]<140)
	for _ in 0..<18 { step(g,{axis=1}) }
	g.hero.body.x=340
	kill(g)
	assert(g.mode==.Rewinding)
	level_depth:=g.water.depth[0]
	target:=g.water.target[0]
	for _ in 0..<16 { step(g,{}) }
	assert(g.water.depth[0]==level_depth && g.water.target[0]==target && g.water.open[0])
	finish_rewind(g)
	assert(g.water.depth[0]==level_depth && g.water.open[0])
	water_init(g)
	assert(g.water.depth[0]==20 && !g.water.open[0] && g.water.event_seq==0)
	fmt.println("PASS L7 #4/#6: valve ramps on active ticks, world stays exact through reverse, fresh state resets")

	water_core_fixture(g,170)
	g.hero.body.x=350
	g.mode=.Play
	for i in 0..<WATER_AIR_TICKS-1 {
		step(g,{})
		assert(g.serial==0 && g.water.air==WATER_AIR_TICKS-1-i)
	}
	step(g,{})
	assert(g.serial==1 && g.death_kind==.Drown)
	ev,ok=water_event(g,g.water.event_seq)
	assert(ok && ev.kind==.Drown)
	fmt.println("PASS L7 #5: fully submerged exact air budget, real drowning commits one echo")
}

verify_water_returns :: proc() {
	g:=new(Game)
	defer free(g)
	water_core_fixture(g,170)
	g.water.layout.basins[0].box.x=240
	g.water.layout.basins[0].box.width=360
	dry:=g.hero
	dry.body.x=123
	wet:=g.hero
	wet.body.x=400
	g.hero=wet
	g.water.air=WATER_SAFE_AIR-1
	add_past(g)
	g.ticks=15
	g.hero=dry
	g.water.air=WATER_AIR_TICKS
	add_past(g)
	g.ticks=600
	g.hero.body.x=495
	g.water.air=0
	kill(g,.Drown)
	assert(g.preview_ago==0 && !g.preview_exact && g.preview.body==dry.body)
	finish_rewind(g)
	assert(g.mode==.Play && g.hero.body==dry.body && g.water.air==WATER_AIR_TICKS)
	assert(!water_restore_clear(g,wet,-1)) // overhead water also cannot be a beacon

	water_core_fixture(g,170)
	g.water.layout.basins[0].box.x=240
	g.water.layout.basins[0].box.width=360
	g.hero=wet
	g.water.air=WATER_SAFE_AIR+12
	add_past(g)
	g.ticks=600
	g.hero.body.x=495
	g.water.air=0
	kill(g,.Drown)
	assert(g.preview_exact && g.preview.body==wet.body)
	finish_rewind(g)
	assert(g.mode==.Play && g.hero.body==wet.body && g.water.air==WATER_SAFE_AIR+12)
	fmt.println("PASS L7 #18: nearest true dry frame wins over imminent drowning; safe wet frame keeps its real historical air")
}

verify_water_drill :: proc() {
	g,saved:=new(Game),new(Game)
	defer free(g); defer free(saved)
	r:=new(Run_Recorder)
	defer free(r)
	r.unlocked=4
	launch_water(g,5)
	water_test_walk(g,124)
	water_test_leap(g,214,1)
	assert(g.level.checkpoint==1)
	step(g,{action=true})
	for _ in 0..<18 { step(g,{}) }
	g.mode=.Pause
	assert(g.water.open[0] && water_drill_available(g))
	g.rec=r
	depth,phase,event_seq,ticks,origin:=g.water.depth,g.water.target,g.water.event_seq,g.ticks,g.hero.body
	assert(begin_checkpoint_drill(g,saved))
	assert(g.mode==.Play && g.checkpoint_drill && g.rec==nil && g.water.depth==depth &&
	       g.water.target==phase && !water_head_under(g,g.hero.body))
	step(g,{action=true})
	assert(!g.water.open[0] && g.water.event_seq==event_seq+1)
	reset_checkpoint_drill(g,saved)
	assert(g.water.depth==depth && g.water.target==phase && g.water.open[0] && g.rec==nil)
	end_checkpoint_drill(g,saved)
	assert(g.mode==.Pause && !g.checkpoint_drill && g.rec==r && r.unlocked==4 &&
	       g.ticks==ticks && g.hero.body==origin && g.water.event_seq==event_seq)
	fmt.println("PASS L7 #20: real checkpoint/valve, isolated drill, replay same world phase, return untouched")
}

water_soak_mix :: proc(h:u64,n:int) -> u64 {
	return (h~u64(n))*1099511628211
}

// Each probe begins at a predetermined, unobstructed underwater seat in a
// deterministic stress room. Deaths, capped echoes, phase and recovery run
// through the real engine; authored rooms separately use entirely real input.
water_soak :: proc(marked:bool) -> u64 {
	g:=new(Game)
	defer free(g)
	g^=Game{mode=.Play,lives=5,difficulty=.Standard,practice=true}
	g.level.high_ferry=-1
	build(&g.level,[]Row{{0,650,1279,0,0,1}})
	g.level.portal={1180,595}
	g.water.layout.basin_count=1
	g.water.layout.basins[0]={{240,390,900,260},195,{},marked}
	g.water.layout.valve_count=1
	g.water.layout.valves[0]={{57,602,25,36},0,240}
	assert(water_check(&g.level,&g.water.layout))
	spawn(g)
	water_init(g)
	h:=u64(14695981039346656037)
	for round in 0..<36 {
		// Turn a nearby real valve while on the dry beacon periodically.
		if round%3==0 {
			prev:=g.water.open[0]
			step(g,{action=true})
			assert(g.water.open[0]!=prev)
		}
		seed:=checkpoint_player(g)
		seed.body.x=250+f32((round%14)*62)
		assert(past_clear(g,seed) && water_head_under(g,seed.body))
		g.hero=seed
		g.water.air=WATER_AIR_TICKS
		g.history_at,g.history_count=0,0
		for oxygen in 0..<WATER_AIR_TICKS {
			step(g,{})
			if oxygen<WATER_AIR_TICKS-1 { assert(g.mode==.Play && g.serial==round) }
		}
		assert(g.serial==round+1 && g.death_kind==.Drown && g.count==min(round+1,MAX_BODIES))
		assert(g.mode==.Play || g.mode==.Rewinding)
		if g.mode==.Rewinding {
			v:=g.water.depth[0]
			finish_rewind(g)
			assert(g.water.depth[0]==v)
		}
		assert(g.mode==.Play && !water_head_under(g,g.hero.body) && past_clear(g,g.hero))
		assert(g.water.air==WATER_AIR_TICKS)
		for _ in 0..<40 { step(g,{}) }
		for e in g.bodies[:g.count] {
			assert(e.box.width==PW && e.box.height==PH && e.box.x>=240 && e.box.x+PW<=g.level.width &&
			       e.box.y>=0 && e.box.y+PH<=650.01)
			h=water_soak_mix(h,int(transmute(u32)e.box.y))
		}
		h=water_soak_mix(h,int(transmute(u32)g.water.depth[0]))
		h=water_soak_mix(h,g.water.event_seq)
	}
	assert(g.water.event_seq>=48 && g.count==MAX_BODIES && g.rewinds==36)
	assert(water_test_has(g,.Drown) && water_test_has(g,.Valve))
	assert(water_test_has(g,.Float)==marked)
	if marked { _,ok:=water_event(g,1); assert(!ok && g.water.event_seq>WATER_EVENTS) }
	return h
}

verify_water_soak :: proc() {
	a,b:=water_soak(false),water_soak(true)
	assert(a==water_soak(false) && b==water_soak(true) && a!=b)
	fmt.printf("PASS L7 #29: 4 deterministic soaks, 144 real oxygen deaths, cap %d, valves/float/air returns; digests %016x / %016x\n",MAX_BODIES,a,b)
}
