package game

// The joined walkthrough uses the same input boundary as a keyboard run.
// Calling E is Solo input, never a disguised operator command.
ferry_walkthrough :: proc(g:^Game,id:int,alternate:=false) -> bool {
	if g.ferry_id!=id || g.mode!=.Play || g.ticks!=0 { return false }
	switch id-FERRY_FIRST {
	case 0:
		return ferry_route_board(g) && ferry_route_call(g,2) &&
		       ferry_route_jump(g,868,1) && ferry_route_portal(g)
	case 1: return ferry_route_waiting_ledge(g)
	case 2: return ferry_route_echo(g)
	case 3: return ferry_route_two_landings(g,alternate)
	}
	return false
}

ferry_route_x :: proc(g:^Game) -> f32 { return g.hero.body.x+PW*0.5 }
ferry_route_deck :: proc(g:^Game) -> Rect { return g.level.tiles[g.ferry.layout.tile].box }
ferry_route_axis :: proc(g:^Game,x:f32) -> f32 {
	return 0 if abs(x-ferry_route_x(g))<=1.21 else 1 if x>ferry_route_x(g) else -1
}

ferry_route_walk :: proc(g:^Game,x:f32) -> bool {
	start,serial:=g.hero.ground,g.serial
	for _ in 0..<600 {
		if g.mode!=.Play || g.serial!=serial || start<0 || g.hero.ground!=start { return false }
		d:=ferry_route_axis(g,x)
		if d==0 { return true }
		step(g,{axis=d})
	}
	return false
}

// From beside an overhanging shelf, rise vertically before steering onto it.
ferry_route_jump :: proc(g:^Game,x:f32,landing:int,rise_before:=false) -> bool {
	if g.mode!=.Play || g.hero.ground==GROUND_AIR { return false }
	serial:=g.serial
	step(g,{axis=0 if rise_before else ferry_route_axis(g,x),jump=true,held=true})
	if g.hero.ground!=GROUND_AIR { return false }
	clear:=!rise_before
	for _ in 0..<140 {
		if g.mode!=.Play || g.serial!=serial { return false }
		if g.hero.ground!=GROUND_AIR { return g.hero.ground==landing }
		clear=clear || g.hero.body.y+PH<=g.level.tiles[landing].box.y-1
		step(g,{axis=ferry_route_axis(g,x) if clear else 0,held=true})
	}
	return false
}

ferry_route_wait :: proc(g:^Game,n:int) -> bool {
	old,serial:=g.hero.body,g.serial
	for _ in 0..<n {
		if g.mode!=.Play || g.serial!=serial { return false }
		step(g,{})
	}
	return g.mode==.Play && g.serial==serial && g.hero.body==old
}

ferry_route_call :: proc(g:^Game,dock:int) -> bool {
	if g.mode!=.Play || dock<1 || dock>g.ferry.layout.count { return false }
	x:=g.ferry.layout.docks[dock-1]
	if ferry_route_deck(g).x==x && g.ferry.target==dock { return true }
	serial,ground:=g.serial,g.hero.ground
	if g.ferry_mode==.Solo { step(g,{action=true}) }
	else { step(g,{dock=u8(dock)}) }
	if g.ferry.target!=dock { return false }
	for _ in 0..<1080 {
		if g.mode!=.Play || g.serial!=serial || g.hero.ground!=ground { return false }
		if g.ferry.current==dock && ferry_route_deck(g).x==x && g.ferry.speed==0 { return true }
		step(g,{})
	}
	return false
}

ferry_route_board :: proc(g:^Game) -> bool {
	return ferry_route_walk(g,208) && ferry_route_call(g,1) &&
	       ferry_route_jump(g,g.ferry.layout.docks[0]+59,g.ferry.layout.tile)
}

ferry_route_portal :: proc(g:^Game) -> bool {
	deaths:=g.serial
	for _ in 0..<720 {
		if g.finished_run { return g.serial==deaths && (g.mode==.Review || g.mode==.Won) }
		if g.serial!=deaths || g.mode!=.Play { return false }
		step(g,{axis=1})
	}
	return false
}

ferry_route_waiting_ledge :: proc(g:^Game) -> bool {
	if !ferry_route_board(g) || !ferry_route_call(g,2) || !ferry_route_walk(g,478) ||
	   !ferry_route_jump(g,554,2,true) { return false }
	runner,old:=g.hero.body,ferry_route_deck(g).x
	if !ferry_route_call(g,3) || g.hero.body!=runner || ferry_route_deck(g).x==old { return false }
	parked:=ferry_route_deck(g)
	if !ferry_route_wait(g,180) || ferry_route_deck(g)!=parked || !ferry_route_walk(g,633) ||
	   !ferry_route_jump(g,794,g.ferry.layout.tile) { return false }
	return ferry_route_jump(g,971,1) && ferry_route_portal(g)
}

ferry_route_echo :: proc(g:^Game) -> bool {
	if !ferry_route_wait(g,610) || !ferry_route_board(g) || !ferry_route_call(g,2) ||
	   !ferry_route_jump(g,868,1) { return false }
	for _ in 0..<170 {
		if g.mode!=.Play { break }
		step(g,{axis=1})
	}
	if g.mode!=.Rewinding || g.death_kind!=.Thorns || g.serial!=1 || g.count!=1 ||
	   g.rewind_count<3 || !g.preview_exact || g.ticks-past_frame(g,g.preview_ago).tick!=REWIND_TICKS ||
	   g.preview.ground!=0 || g.bodies[0].ferry!=-1 { return false }
	mark,deck,target,world_age:=g.bodies[0].box,ferry_route_deck(g),g.ferry.target,g.ticks
	for n in 0..<120 {
		if g.mode!=.Rewinding { break }
		// A command during cosmetic rewind must not change today's ferry.
		step(g,{dock=1 if n==0 && g.ferry_mode==.Duo else 0,action=n==0 && g.ferry_mode==.Solo})
		if ferry_route_deck(g)!=deck || g.ferry.target!=target || g.ticks!=world_age { return false }
	}
	if g.mode!=.Play || g.hero.ground!=0 || g.bodies[0].box!=mark ||
	   !ferry_route_wait(g,72) || ferry_route_deck(g)!=deck || !ferry_route_board(g) ||
	   !ferry_route_call(g,2) || !ferry_route_jump(g,868,1) { return false }
	return ferry_route_walk(g,mark.x-PW*0.65) && ferry_route_jump(g,mark.x+PW*0.52,ECHO_BASE) &&
	       g.bodies[0].box==mark && ferry_route_jump(g,1127,2) && ferry_route_portal(g)
}

ferry_route_two_landings :: proc(g:^Game,direct:bool) -> bool {
	if !ferry_route_board(g) || !ferry_route_call(g,2) { return false }
	if direct {
		return ferry_route_call(g,3) && ferry_route_walk(g,1092) &&
		       ferry_route_jump(g,1238,1) && ferry_route_portal(g)
	}
	starts:=[4]f32{596,721,893,1050}
	targets:=[4]f32{676,829,993,1145}
	for x,i in starts {
		if !ferry_route_walk(g,x) || !ferry_route_jump(g,targets[i],i+2,i==0) { return false }
	}
	return ferry_route_jump(g,1238,1) && ferry_route_portal(g)
}

ferry_route_no_operator :: proc() -> bool {
	g:Game
	if !launch_ferry(&g,FERRY_FIRST,.Duo,true) || !ferry_route_walk(&g,226) { return false }
	parked:=ferry_route_deck(&g)
	step(&g,{axis=1,jump=true,held=true,action=true})  // Solo call input is inert in Duo.
	for _ in 0..<180 {
		if g.mode!=.Play { break }
		step(&g,{axis=1,held=true,action=true})
	}
	if g.mode!=.Rewinding || g.death_kind!=.Void || g.finished_run ||
	   g.ferry.target!=2 || ferry_route_deck(&g)!=parked { return false }
	if !launch_ferry(&g,FERRY_FIRST,.Duo,true) { return false }
	return ferry_route_call(&g,1) && ferry_route_call(&g,2) &&
	       ferry_route_wait(&g,180) && g.hero.ground==0 && !g.finished_run
}
