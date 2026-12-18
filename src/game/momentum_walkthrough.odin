package game

import "core:fmt"

// The walkthrough only steps real Controls. The optional buffer contains the
// active-tick words; the native recorder can observe exactly the same session.
Momentum_Route_Run :: struct {g:^Game,proof:^Editor_Proof}
momentum_route_tick :: proc(r:Momentum_Route_Run,c:Controls) {
	g:=r.g
	assert(g.mode==.Play)
	if p:=r.proof; p!=nil {
		assert(p.len<len(p.tape))
		p.tape[p.len]=editor_encode(c)
		p.len+=1
	}
	step(g,c)
	if g.mode==.Rewinding { finish_rewind(g) } // cosmetic frames do not advance the run
}
momentum_route_x :: proc(g:^Game) -> f32 { return g.hero.body.x+PW*0.5 }
momentum_route_walk :: proc(r:Momentum_Route_Run,x:f32) -> bool {
	g:=r.g
	serial:=g.serial
	for _ in 0..<950 {
		if g.serial!=serial || g.mode!=.Play { return false }
		if momentum_route_x(g)>=x { return true }
		momentum_route_tick(r,{axis=1})
	}
	return false
}
momentum_route_rough_stop :: proc(r:Momentum_Route_Run,min_x,target_tile:int) -> bool {
	g:=r.g
	for _ in 0..<130 {
		if g.mode!=.Play { return false }
		if g.hero.ground==target_tile && abs(g.hero.vx)<0.01 {
			return momentum_material(g)==.Rough && momentum_route_x(g)>=f32(min_x)
		}
		momentum_route_tick(r,{})
	}
	return false
}
momentum_route_carry :: proc(r:Momentum_Route_Run,launch:f32,target_tile:int) -> bool {
	g:=r.g
	if !momentum_route_walk(r,launch) || momentum_material(g)!=.Slick || g.hero.vx<SPEED-12 { return false }
	serial:=g.serial
	momentum_route_tick(r,{jump=true,held=true})
	if g.hero.ground!=GROUND_AIR || g.hero.vx<SPEED-12 { return false }
	vx:=g.hero.vx
	begin:=momentum_route_x(g)
	for _ in 0..<140 {
		if g.serial!=serial || g.mode!=.Play { return false }
		if g.hero.ground==target_tile {
			return momentum_route_x(g)-begin>150 && g.hero.vx>=vx-12
		}
		if g.hero.ground!=GROUND_AIR || abs(g.hero.vx-vx)>0.002 { return false }
		momentum_route_tick(r,{held=true}) // no horizontal input after takeoff
	}
	return false
}

// Grip takeoffs keep the ordinary direct control. Rise clear beside a shelf,
// then steer while above it. Every ledge is wide enough to land and wait.
momentum_route_grip_jump :: proc(r:Momentum_Route_Run,target_x,target_y:f32,target_tile:int) -> bool {
	g:=r.g
	if g.mode!=.Play || g.hero.ground==GROUND_AIR || momentum_material(g)!=.Grip { return false }
	serial:=g.serial
	momentum_route_tick(r,{jump=true,held=true})
	if g.hero.ground!=GROUND_AIR { return false }
	above:=false
	for _ in 0..<140 {
		if g.serial!=serial || g.mode!=.Play { return false }
		if g.hero.ground!=GROUND_AIR { return g.hero.ground==target_tile }
		above=above || g.hero.body.y+PH<=target_y-1
		axis:=f32(1) if above && momentum_route_x(g)<target_x else 0
		momentum_route_tick(r,{axis=axis,held=true})
	}
	return false
}
momentum_portal_run :: proc(r:Momentum_Route_Run) -> bool {
	g:=r.g
	serial:=g.serial
	for _ in 0..<1000 {
		if g.finished_run { return g.mode==.Review || g.mode==.Won }
		if g.mode!=.Play || g.serial!=serial { return false }
		momentum_route_tick(r,{axis=1})
	}
	return false
}

momentum_route_brake :: proc(r:Momentum_Route_Run) -> bool {
	g:=r.g
	if !momentum_route_walk(r,522) || momentum_material(g)!=.Slick || g.hero.vx<SPEED-12 { return false }
	initial:=momentum_route_x(g)
	for _ in 0..<10 {
		if momentum_material(g)!=.Slick || g.hero.vx<=0 { return false }
		momentum_route_tick(r,{})
	}
	if momentum_route_x(g)<initial+16 || !momentum_route_rough_stop(r,566,0) { return false }
	at:=g.hero.body.x
	for _ in 0..<16 { momentum_route_tick(r,{}) }
	return g.hero.body.x==at && g.hero.vx==0
}

momentum_route_stairs :: proc(r:Momentum_Route_Run) -> bool {
	for target,i in ([6]f32{173,276,410,588,788,973}) {
		starts:=[6]f32{76,193,318,475,650,850}
		if !momentum_route_walk(r,starts[i]) ||
		   !momentum_route_grip_jump(r,target,r.g.level.tiles[i+2].box.y,i+2) { return false }
	}
	return true
}

momentum_route_echo :: proc(r:Momentum_Route_Run) -> bool {
	g:=r.g
	for _ in 0..<450 {
		if g.mode!=.Play { return false }
		if g.serial>0 { break }
		momentum_route_tick(r,{axis=1})
	}
	if g.serial!=1 || g.count!=1 || g.death_kind!=.Thorns { return false }
	echo:=g.bodies[0]
	if !momentum_route_walk(r,323) ||
	   !momentum_route_grip_jump(r,echo.box.x+PW/2,echo.box.y,ECHO_BASE) { return false }
	if momentum_material(g)!=.Grip || g.hero.ground!=ECHO_BASE { return false }
	x:=momentum_route_x(g)
	momentum_route_tick(r,{axis=-1})
	if g.hero.ground!=ECHO_BASE || g.hero.vx>=0 || momentum_route_x(g)>=x { return false }
	x=momentum_route_x(g)
	momentum_route_tick(r,{axis=1})
	if g.hero.ground!=ECHO_BASE || g.hero.vx<=0 || momentum_route_x(g)<=x || g.bodies[0]!=echo { return false }
	if !momentum_route_walk(r,echo.box.x+PW+9) || g.hero.ground!=ECHO_BASE { return false }
	return momentum_route_grip_jump(r,534,g.level.tiles[1].box.y,1)
}

momentum_walkthrough :: proc(g:^Game,id:int,alternate:=false,proof:^Editor_Proof=nil) -> bool {
	if g.mode!=.Play || g.momentum_id!=id || (alternate && id!=MOMENTUM_FIRST+2) { return false }
	if proof!=nil { proof^={} }
	r:=Momentum_Route_Run{g,proof}
	ok:=false
	switch id-MOMENTUM_FIRST {
	case 0: ok=momentum_route_brake(r)
	case 1: ok=momentum_route_carry(r,465,1) && momentum_route_rough_stop(r,674,1)
	case 2:
		if alternate { ok=momentum_route_stairs(r) }
		else { ok=momentum_route_carry(r,445,1) && momentum_route_rough_stop(r,656,1) }
	case 3: ok=momentum_route_echo(r)
	case 4:
		ok=momentum_route_carry(r,395,1) && momentum_route_rough_stop(r,590,1) &&
		   momentum_route_walk(r,834) && momentum_route_grip_jump(r,923,g.level.tiles[3].box.y,3) &&
		   momentum_route_walk(r,963) && momentum_route_grip_jump(r,1051,g.level.tiles[2].box.y,2)
	}
	return ok && momentum_portal_run(r)
}

// Independent proof runner uses the same decoder and game as a real player;
// no pose or world state is injected after the same native room launch.
momentum_check_route_words :: proc(g:^Game,id:int,expected:^Game,p:^Editor_Proof) -> bool {
	launch_momentum(g,id,true)
	for b in p.tape[:p.len] {
		if g.mode!=.Play || !editor_valid_word(b) { return false }
		step(g,editor_decode(b))
		if g.mode==.Rewinding { finish_rewind(g) }
	}
	return g.finished_run && g.mode==expected.mode && g.ticks==expected.ticks &&
	       g.hero==expected.hero && g.serial==expected.serial && g.count==expected.count &&
	       g.level==expected.level && g.bodies==expected.bodies
}

verify_momentum_rooms :: proc() {
	g,again:=new(Game),new(Game)
	defer free(g); defer free(again)
	tape:Editor_Proof
	fast:=0
	for id in MOMENTUM_FIRST..<MOMENTUM_FIRST+MOMENTUM_COUNT {
		for alternate in ([2]bool{false,true}) {
			if alternate && id!=MOMENTUM_FIRST+2 { continue }
			launch_momentum(g,id,true)
			if !momentum_walkthrough(g,id,alternate,&tape) {
				fmt.printf("Momentum author fixture %d alt=%v stalled at %v vx=%v ground=%d deaths=%d ticks=%d\n",
					id,alternate,g.hero.body,g.hero.vx,g.hero.ground,g.serial,g.ticks)
				assert(false)
			}
			assert(g.finished_run && tape.len>0 && momentum_check_route_words(again,id,g,&tape))
			if id==MOMENTUM_FIRST+2 {
				if !alternate { fast=g.ticks }
				else { assert(g.ticks>fast+30 && g.serial==0) }
			}
			if id==MOMENTUM_FIRST+3 { assert(g.serial==1 && g.count==1) }
			else { assert(g.serial==0) }
			fmt.printf("PASS Momentum room %d %s / alternate=%v / %d exact input ticks / deaths=%d\n",
				id,momentum_title_vi(id),alternate,tape.len,g.serial)
		}
	}
	// This room has only the low floor and the high lip before any echo.
	// Measure that no ordinary jump reaches the high ledge even at its apex.
	launch_momentum(g,MOMENTUM_FIRST+3,true)
	best:=g.hero.body.y+PH
	for tick in 0..<100 {
		step(g,{jump=tick==0,held=true})
		best=min(best,g.hero.body.y+PH)
	}
	assert(g.count==0 && best>g.level.tiles[1].box.y+12)
	fmt.println("PASS Momentum #26: both real routes reach one portal; the Echo Pivot ledge truly requires its solid body")
}
