package game

import "core:fmt"

// Integration tests use the same fixed-step loop as the game, never teleport
// the player to solve a room or inject a corpse into the winning replay.
verify :: proc() {
	for mode in Difficulty { verify_campaign(mode) }
	verify_edges()
	verify_expansion()
	verify_round_two_training()
	verify_device_rules()
	verify_water_suite()
	verify_rhythm_suite()
	verify_cable_suite()
	verify_trace_suite()
	verify_pack_suite()
	verify_lien_khu_suite()
	verify_echo_links_suite()
	verify_version_catalogue()
	verify_story_boundary()
	verify_story_visual_layout()
	verify_momentum_core()
	verify_momentum_rooms()
	verify_momentum_replay()
	verify_momentum_progress()
	verify_momentum_visual()
	verify_ferry_core()
	verify_ferry_exit_interlock()
	verify_ferry_rooms()
	verify_ferry_replay()
	verify_ferry_progress()
	verify_dispatch_visual()
	verify_devices_soak()
	verify_wind_rooms()
	verify_station_ui()
	verify_wind_recorder()
	verify_challenges()
	verify_challenge_ui()
	verify_challenge_recording()
	verify_journey()
	verify_perf_core()
	verify_world_scale_policy()
	verify_perf_ui()
	verify_profile_help()
	verify_suspend_core()
	verify_suspend_migration()
	verify_ui_font()
	verify_readability_logic()
	verify_suspend_resume_recorder()
	verify_suspend_visual()
	verify_access_round_two()
	fmt.println("PASS: campaigns in all modes, collisions, input grace, life cycle")
}

verify_campaign :: proc(mode:Difficulty) {
	g:=Game{difficulty=mode}
	restart(&g)
	assert(g.stage == 0 && g.lives == life_limit(mode))
	for room in 0..<ROOM_COUNT {
		assert(g.stage == room)
		budget := 4800
		deaths, jumps := 0, 0
		for g.stage == room && g.mode != .Won && budget > 0 {
			controls := navigator(&g)
			if controls.jump { jumps += 1 }
			old_mode := g.mode
			replay_step(&g,controls)
			if old_mode == .Play && g.mode == .Rewinding { deaths += 1 }
			assert(g.mode != .Over)
			budget -= 1
		}
		fmt.println(mode,"room", room+1, "deaths", deaths, "jumps", jumps, "ticks", 4800-budget)
		if budget == 0 { fmt.println("Stalled at", g.hero.body, g.hero.ground) }
		assert(budget > 0 && deaths >= 1 && deaths < life_limit(mode))
	}
	assert(g.mode == .Won)
}

navigator :: proc(g:^Game) -> Controls {
	cmd := Controls{axis=1, held=true}
	p := g.hero
	if g.mode != .Play { return {} }
	if p.ground >= ECHO_BASE && p.ground<ECHO_BASE+g.count {
		cmd.jump = p.body.x>=g.bodies[p.ground-ECHO_BASE].box.x+12
		return cmd
	}
	if p.ground<0 || p.ground+1>=g.level.count { return cmd }
	floor := g.level.tiles[p.ground]
	next := g.level.tiles[p.ground+1]
	if floor.spikes>0 {
		for e in g.bodies[:g.count] {
			if e.box.x>floor.box.x && e.box.x<next.box.x && e.box.y<H {
				cmd.jump = p.body.x >= e.box.x-180
			}
		}
		return cmd
	}
	if floor.travel>0 {
		cmd.axis = 0
		if p.body.x<floor.box.x+floor.box.width-56 { cmd.axis=1 }
		else if next.box.x-(p.body.x+PW)<90 { cmd.axis, cmd.jump = 1,true }
	} else if p.body.x+PW >= floor.box.x+floor.box.width-8 {
		if next.travel>0 && next.box.x-next.base>25 { cmd.axis=0 }
		else { cmd.jump=true }
	}
	return cmd
}

verify_edges :: proc() {
	g: Game
	restart(&g)
	for _ in 0..<LIVES {
		kill(&g)
		for _ in 0..<90 { step(&g,{}) }
	}
	assert(g.mode==.Over && g.lives==0)
	restart(&g)
	assert(g.count==0 && g.lives==LIVES && g.stage==0)
	// A full-speed fall lands on a stationary echo and can jump again;
	// a ceiling blocks a rising player without horizontal penetration.
	g.hero.body={198,510,PW,PH}
	leave_echo(&g)
	g.hero.body.y, g.hero.vy = 460,FALL_LIMIT
	step(&g,{})
	assert(g.hero.ground==ECHO_BASE && g.hero.body.y==462)
	step(&g,{jump=true,held=true})
	assert(g.hero.vy<0 && g.hero.ground==GROUND_AIR)
	for _ in 0..<MAX_BODIES { leave_echo(&g) }
	assert(g.count==MAX_BODIES && g.bodies[0].number==2 && g.fade>0)
	verify_grace()
	verify_contacts()
	verify_moving_side()
	verify_ferries()
	verify_height()
}

verify_grace :: proc() {
	g: Game
	load_room(&g,1)
	g.hero.body.x=267
	for _ in 0..<6 { step(&g,{axis=1}) }
	assert(g.hero.ground==GROUND_AIR)
	step(&g,{jump=true,held=true})
	assert(g.hero.vy < -500)
	restart(&g)
	g.hero.ground,g.hero.grace,g.hero.vy=GROUND_AIR,0,145
	g.hero.body.y-=8
	step(&g,{jump=true,held=true})
	assert(g.hero.vy>0)
	for _ in 0..<9 { step(&g,{held=true}) }
	assert(g.hero.vy<0)
}

verify_height :: proc() {
	g: Game
	restart(&g)
	peak := g.hero.body.y
	for i in 0..<96 {
		step(&g,{jump=i==0,held=true})
		peak=min(peak,g.hero.body.y)
	}
	height:=g.hero.body.y-peak
	for i in 0..<ROOM_COUNT {
		load_room(&g,i)
		belts:=0
		for t,j in g.level.tiles[:g.level.count] {
			if t.spikes<=0 { continue }
			belts+=1
			rise:=t.box.y-g.level.tiles[j+1].box.y
			// No prior foothold reaches this wall without an echo.
			assert(rise>height && rise-PH<height)
		}
		assert(belts>=1)
	}
	fmt.println("Jump apex",height,"px; every room has an echo-only rise.")
}

verify_contacts :: proc() {
	g: Game
	restart(&g)
	// A fast horizontal sweep stops at the side of an echo.
	g.hero.body={248,512,PW,PH}
	leave_echo(&g)
	g.hero.body.x=210
	for _ in 0..<40 { step(&g,{axis=1}) }
	assert(g.hero.body.x==212 && g.bodies[0].box.x==248)
	for _ in 0..<45 { step(&g,{axis=1,push=true}) }
	assert(g.bodies[0].box.x==248+MAX_PUSH)
	assert(!overlap(g.hero.body,g.bodies[0].box))
	// The underside is solid, as are both vertical cliff faces.
	p:=Player{body={60,98,PW,PH},vy=-JUMP}
	solve_y(&p,{50,80,72,20},1)
	assert(p.vy==0 && p.body.y==100)
	p.body.x=29
	solve_x(&p,{63,90,12,52},1)
	assert(p.body.x==27)
	p.body.x=74
	solve_x(&p,{63,90,12,52},-1)
	assert(p.body.x==75)
	// Low jump and long jump must not be interchangeable.
	restart(&g)
	y0:=g.hero.body.y
	low:=y0
	for i in 0..<80 {
		step(&g,{jump=i==0,held=i<3})
		low=min(low,g.hero.body.y)
	}
	assert(y0-low>20 && y0-low<50)
}

verify_ferries :: proc() {
	for seed in 0..<16 {
		g:Game
		g.time=f32(seed)*0.25
		restart(&g)
		for _ in 0..<11000 {
			if g.mode==.Won { break }
			replay_step(&g,navigator(&g))
			assert(g.mode!=.Over)
		}
		assert(g.mode==.Won)
	}
	fmt.println("PASS: 16 different ferry phases")
}

verify_moving_side :: proc() {
	g: Game
	load_room(&g,2)
	// A stationary falling player is brushed by the ferry's leading edge.
	t:=&g.level.tiles[1]
	g.time=0.8
	move_ferry(&g)
	g.hero.ground=GROUND_AIR
	g.hero.body={t.box.x+t.box.width,t.box.y-8,PW,PH}
	step(&g,{})
	assert(!overlap(g.hero.body,t.box) && g.hero.ground==GROUND_AIR && g.hero.body.x >= t.box.x+t.box.width)
	// The ferry carries a standing player exactly by its own displacement.
	g.hero.ground=1
	g.hero.body={t.box.x+10,t.box.y-PH,PW,PH}
	step(&g,{})
	assert(g.hero.ground==1 && abs(g.hero.body.x-t.box.x-10)<0.001)
}

replay_step :: proc(g:^Game, cmd:Controls) {
	if g.mode==.Review { advance_room(g) }
	step(g,cmd)
}
