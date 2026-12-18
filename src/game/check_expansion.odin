package game

import "core:fmt"

verify_expansion :: proc() {
	verify_round_one()
	verify_ui_features()
	annex_verify()
	editor_verify()
	verify_run_notes()
	verify_tuning()
	verify_weekly()
	verify_auto_rewind()
	verify_consecutive_deaths()
	verify_terminal_rewind()
	verify_rewind()
	verify_rewind_path()
	verify_blocked_route_animation()
	verify_input_rewind_path()
	verify_modes()
	verify_puzzles()
	verify_high_route()
	verify_recorder()
}

verify_rewind :: proc() {
	g:Game
	load_room(&g,2)
	_, fallback, _:=choose_past(&g)
	assert(fallback==-1)
	for i in 0..<701 {
		g.ticks=i
		g.hero.body.x=72+f32(i)*0.025
		g.hero.vy=f32(i)*0.125
		add_past(&g)
	}
	want:=g.history[(g.history_at-1-REWIND_TICKS+PAST_CAP)%PAST_CAP].player
	g.time=24.0
	move_ferry(&g)
	x:=g.level.tiles[1].box.x
	current:=g.hero
	g.hero.body.x=210
	leave_echo(&g)
	g.hero=current
	g.hero.body.x=168
	old_echo:=g.bodies[0]
	kill(&g)
	assert(g.mode==.Rewinding && g.lives==4 && g.count==2)
	target,ago,exact:=choose_past(&g)
	assert(target.body.x==want.body.x && target.vy==want.vy && ago==600 && exact)
	assert(g.rewinds==1 && g.beacon_returns==0)
	settle_rewind(&g)
	assert(g.mode==.Play && g.hero.body.x==want.body.x && g.hero.vy==want.vy)
	assert(g.time==24.0 && g.level.tiles[1].box.x==x)
	assert(g.lives==4 && g.count==2 && g.bodies[0]==old_echo)
	verify_blocked_past()
	verify_ferry_past()
	fmt.println("PASS: 5-second rewind, freeze, blocked fallback, no world/life/echo rollback")
}

verify_blocked_past :: proc() {
	g:Game
	load_room(&g,0)
	for i in 0..<601 {
		g.ticks=i
		g.hero.body.x=120
		if i<=3 { g.hero.body.x=110+f32(i)*37 }
		add_past(&g)
	}
	g.hero.body.x=110
	leave_echo(&g)
	p,j,exact:=choose_past(&g)
	assert(!exact && j==599 && p.body.x==147 && past_clear(&g,p))
	for i in 0..<g.history_count { g.history[i].player.body.x=110 }
	p,j,exact=choose_past(&g)
	assert(!exact && j==-1 && p.body==checkpoint_player(&g).body)
}

verify_modes :: proc() {
	g:Game
	for d in Difficulty {
		g.difficulty=d
		load_room(&g,1)
		assert(g.lives==life_limit(d))
		g.lives-=1
		activate_checkpoint(&g,1)
		assert(g.lives==life_limit(d)-1 && g.level.checkpoint==1)
		activate_checkpoint(&g,1)
		assert(g.lives==life_limit(d)-1)
	}
	g.difficulty=.Standard
	g.unlocked=2
	begin_practice(&g,4)
	assert(g.practice && g.stage==2)
	for i in 0..<18 { g.ticks+=1; g.hero.body.x=180+f32(i*7); kill(&g); settle_rewind(&g) }
	assert(g.mode==.Play && g.lives==LIVES && g.count==MAX_BODIES)
	g.finished_run=true
	advance_room(&g)
	assert(g.mode==.Won && g.unlocked==2)
	restart(&g)
	assert(!g.practice && g.stage==0 && g.unlocked==2)
	fmt.println("PASS: 7/5/3 difficulty life limits, no checkpoint refill, unlimited practice isolation")
}

verify_puzzles :: proc() {
	g:Game
	load_room(&g,1)
	assert(extra_solids(&g)[0].width==0)
	g.hero.body={445,488,PW,PH}
	update_mechanisms(&g,{action=true})
	assert(g.mechanisms.shortcut && extra_solids(&g)[0].width==130)
	kill(&g); settle_rewind(&g)
	assert(g.mechanisms.shortcut)
	load_room(&g,2)
	assert(plate_holder(&g)==-1 && extra_solids(&g)[1].height==140)
	g.hero.body={1018,478,PW,PH}
	leave_echo(&g)
	assert(plate_holder(&g)==0 && extra_solids(&g)[1].height==0)
	t:=g.level.tiles[1]
	add_past(&g)
	g.hero.body={t.box.x+18,t.box.y-PH,PW,PH}
	g.hero.ground=1
	update_mechanisms(&g,{action=true})
	assert(g.mode==.Rewinding && g.lives==LIVES-1)
	assert(g.bodies[1].ferry==1)
	settle_rewind(&g)
	g.time=0.7
	move_ferry(&g)
	assert(g.bodies[0].box.x==1018 && abs(g.bodies[1].box.x-g.level.tiles[1].box.x-18)<0.01)
	verify_beam(&g)
	fmt.println("PASS: durable switch, corpse plate, marked ferry echo, laser and 2s pulse")
}

verify_beam :: proc(g:^Game) {
	load_room(g,4)
	g.time=2.36
	plain:=beam_rect(g)
	assert(plain.width==122)
	g.hero.body={1500,395,PW,PH}
	leave_echo(g)
	assert(g.mechanisms.pulses==1 && g.mechanisms.pulse_again>0)
	g.mechanisms.beam_off=0
	blocked:=beam_rect(g)
	assert(blocked.x==1536 && blocked.width<plain.width)
	g.time=4.358
	update_mechanisms(g,{})
	assert(g.mechanisms.repeated==0)
	g.time=4.362
	update_mechanisms(g,{})
	assert(g.mechanisms.repeated==1 && g.mechanisms.pulses==2 && beam_rect(g).width==0)
	g.time+=6
	update_mechanisms(g,{})
	assert(g.mechanisms.repeated==1)
}

high_navigator :: proc(g:^Game) -> Controls {
	p:=g.hero
	f:=g.level.tiles[g.level.high_ferry]
	if g.mode!=.Play || (p.body.x<445 && p.ground!=g.level.high_ferry) { return navigator(g) }
	if p.ground==1 && !g.mechanisms.high_power {
		action:=overlap(p.body,high_button())
		return {axis=1,held=true,action=action}
	}
	if p.ground==1 {
		target:=f.box.x-8
		if p.body.x>=627 && f.box.x<701 {
			return {axis=1,held=true,jump=true}
		}
		return {axis=1 if p.body.x<min(627,target) else 0,held=true}
	}
	if p.ground==g.level.high_ferry {
		if f.box.x+f.box.width>1163 && p.body.x>=f.box.x+50 {
			return {axis=1,held=true,jump=true}
		}
		return {axis=1 if p.body.x<f.box.x+59 else 0,held=true}
	}
	if p.ground<0 && p.body.x>596 && p.body.x<1316 && p.body.y<395 && p.vy>0 {
		if p.body.x>=f.box.x+58 && f.box.x<1080 { return {held=true} }
	}
	return navigator(g)
}

verify_high_route :: proc() {
	g:Game
	load_room(&g,3)
	for i in 0..<4800 {
		if g.mode==.Review { break }
		replay_step(&g,high_navigator(&g))
		assert(g.mode!=.Over)
		if i==4799 { fmt.println("High stalled",g.hero.body,g.hero.ground,"bodies",g.count,"high",g.mechanisms.high_power) }
	}
	assert(g.mode==.Review && g.route_high && g.serial==1)
	fmt.println("PASS: high route solves room 4 with 1 echo, versus 2 on low route")
}

verify_ferry_past :: proc() {
	g:Game
	load_room(&g,2)
	g.ticks=0
	g.hero=checkpoint_player(&g)
	add_past(&g)
	g.ticks=1
	g.hero.body={352,538-PH,PW,PH}
	g.hero.ground=1
	add_past(&g)
	g.ticks=601
	g.time=1.92
	move_ferry(&g)
	assert(g.level.tiles[1].box.x>540)
	p,n,exact:=choose_past(&g)
	assert(!exact && n==1 && p.body==checkpoint_player(&g).body)
}

// Trigger an actual spike collision with motion/no rewind input. The same
// physics tick must pay one life, commit a solid echo, and begin the reverse path.
verify_auto_rewind :: proc() {
	g:Game
	restart(&g)
	for _ in 0..<250 {
		if g.mode!=.Play { break }
		step(&g,{axis=1})
	}
	assert(g.mode==.Rewinding && g.timer==rewind_duration(&g))
	assert(g.history_count>0 && g.preview_ago>=0)
	assert(g.rewinds==1 && g.count==1 && g.lives==LIVES-1)
	restart(&g)
	origin:=g.hero.body
	kill(&g)
	assert(g.mode==.Play && g.preview_ago==-1 && g.count==1 && g.lives==LIVES-1 && g.beacon_notice>0)
	assert(g.hero.body!=origin && past_clear(&g,g.hero) && !overlap(g.hero.body,g.bodies[0].box))
	fmt.println("PASS: no-key rewind begins on the death tick; no history falls back to beacon")
}

verify_consecutive_deaths :: proc() {
	g:Game
	restart(&g)
	run_into_thorns(&g)
	assert(g.mode==.Rewinding && g.lives==LIVES-1 && g.count==1)
	first:=g.bodies[0]
	assert(first.box==g.hero.body && !overlap(g.preview.body,first.box))
	settle_rewind(&g)
	for _ in 0..<180 { step(&g,{axis=1}) }
	assert(g.mode==.Play && g.hero.body.x+PW==first.box.x) // solid on the approach
	for i in 0..<130 {
		if g.mode!=.Play { break }
		step(&g,{axis=1,jump=i==0,held=true})
	}
	assert(g.mode==.Rewinding && g.lives==LIVES-2 && g.count==2 && g.rewinds==2)
	assert(g.bodies[0]==first && g.bodies[1].box==g.hero.body)
	assert(g.bodies[1].box.x>first.box.x && past_clear(&g,g.preview))
	settle_rewind(&g)
	assert(g.mode==.Play && past_clear(&g,g.hero))
	fmt.println("PASS: consecutive real spike deaths each debit one life, leave exact solid echo, and retrace")
}

verify_terminal_rewind :: proc() {
	g:Game
	restart(&g)
	g.lives=1
	run_into_thorns(&g)
	assert(g.mode==.Rewinding && g.lives==0 && g.count==1 && terminal_rewind(&g) && rewind_transfer(&g)==0)
	last:=g.hero.body
	kill(&g)
	assert(g.lives==0 && g.count==1)
	settle_rewind(&g)
	assert(g.mode==.Over && g.hero.body==last && g.lives==0)
	fmt.println("PASS: final death animates once and never resurrects")
}

settle_rewind :: proc(g:^Game) {
	budget:=(REWIND_TIME+REWIND_TRANSFER)/STEP
	for _ in 0..<int(budget)+4 {
		if g.mode!=.Rewinding { return }
		step(g,{})
	}
	assert(g.mode!=.Rewinding)
}

run_into_thorns :: proc(g:^Game) {
	for _ in 0..<250 {
		if g.mode!=.Play { break }
		step(g,{axis=1})
	}
}
