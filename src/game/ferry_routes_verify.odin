package game

import "core:fmt"

// Each mode must win from a fresh launch, using only production Controls.
verify_ferry_rooms :: proc() {
	for mode in Ferry_Play_Mode {
		for id in FERRY_FIRST..<FERRY_FIRST+FERRY_COUNT {
			g:Game
			assert(launch_ferry(&g,id,mode,true))
			assert(ferry_walkthrough(&g,id) && g.finished_run, fmt.tprintf("room %d %v",id,mode))
			if id==FERRY_FIRST {
				assert(g.level.checkpoint==1 && g.ferry.ride_approved && g.ferry.gate_tile<0)
			}
			fmt.printf("Ferry %d %v main: %d ticks, %d echoes\n",id,mode,g.ticks,g.serial)
			if id==FERRY_FIRST+3 {
				h:Game
				assert(launch_ferry(&h,id,mode,true))
				assert(ferry_walkthrough(&h,id,true) && h.finished_run)
				assert(h.level.portal==g.level.portal && g.serial==0 && h.serial==0 && h.ticks<g.ticks)
				fmt.printf("Ferry %d %v direct: %d ticks\n",id,mode,h.ticks)
			}
		}
	}
	assert(ferry_route_no_operator())
	ferry_verify_neutral_echo_gate()
}

// A stationary far deck may be reached through ordinary solid echoes. That
// traversal does not qualify as a passenger ride or open the arrival gate.
ferry_verify_neutral_echo_gate :: proc() {
	for mode in Ferry_Play_Mode {
		g:Game
		assert(launch_ferry(&g,FERRY_FIRST,mode,true))
		assert(ferry_route_wait(&g,610) && ferry_route_walk(&g,208))
		parked:=ferry_route_deck(&g)
		gate:=g.ferry.layout.exit_gate
		assert(g.ferry.gate_tile>=0 && gate.width>0 && gate.height>0)
		for _ in 0..<150 {
			if g.mode!=.Play { break }
			step(&g,{axis=1})
		}
		assert(g.mode==.Rewinding && g.death_kind==.Void && g.serial==1)
		assert(ferry_verify_neutral_settle(&g) && ferry_route_walk(&g,245))
		for n in 0..<150 {
			if g.mode!=.Play { break }
			step(&g,{axis=1,jump=n==0,held=true})
		}
		assert(g.mode==.Rewinding && g.death_kind==.Void && g.serial==2)
		assert(ferry_verify_neutral_settle(&g) && ferry_verify_neutral_mount(&g,1))
		lead:=g.bodies[1].box
		assert(ferry_route_walk(&g,lead.x+PW+16))
		car:=g.ferry.layout.tile
		if !ferry_route_jump(&g,741,car) {
			assert(g.mode==.Rewinding && g.death_kind==.Void && g.serial==3)
			assert(ferry_verify_neutral_settle(&g) && ferry_verify_neutral_mount(&g,1))
			assert(ferry_route_walk(&g,lead.x+PW+16) &&
			       ferry_route_jump(&g,g.bodies[2].box.x+PW*0.5,ECHO_BASE+2))
			start:=min(parked.x-PW*0.5-1,g.bodies[2].box.x+PW+16)
			assert(ferry_route_walk(&g,start) && ferry_route_jump(&g,741,car,true))
		}
		assert(ferry_route_deck(&g)==parked && ferry_route_jump(&g,868,1))
		for _ in 0..<400 { step(&g,{axis=1}) }
		assert(g.mode==.Play && g.ferry.accepted==0 && !g.ferry.ride_approved &&
		       g.ferry.gate_tile>=0 && !g.finished_run && ferry_route_deck(&g)==parked)
		assert(abs(g.hero.body.x+PW-gate.x)<0.05)
		fmt.printf("Ferry 801 %v: %d void echoes reached the far deck, but no ride left the exit locked\n",mode,g.serial)
	}
}

ferry_verify_neutral_settle :: proc(g:^Game) -> bool {
	for _ in 0..<130 {
		if g.mode!=.Rewinding { return g.mode==.Play }
		step(g,{})
	}
	return false
}

ferry_verify_neutral_mount :: proc(g:^Game,i:int) -> bool {
	return ferry_route_walk(g,245) && ferry_route_jump(g,g.bodies[i].box.x+PW*0.5,ECHO_BASE+i)
}
