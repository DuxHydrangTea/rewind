package game

import "core:fmt"
import "core:math"

trip_verify_tick :: proc(g:^Game,o:^Trip_Observer,c:Controls={}) -> Trip_Evidence {
	before:=trip_sample(g,c.axis==0,c.jump)
	step(g,c)
	return trip_decide(o,before,g)
}

trip_verify_jump :: proc() {
	g:Game
	o:Trip_Observer
	assert(launch_ferry(&g,801,.Duo,true))
	for _ in 0..<650 {
		e:=trip_verify_tick(&g,&o,{axis=1})
		if g.mode==.Rewinding {
			assert(g.death_kind==.Void && e.kind==.No_Jump && !e.jump_edge && !e.late_press)
			break
		}
		assert(e.kind==.None)
	}
	assert(g.mode==.Rewinding)

	o={}
	assert(launch_ferry(&g,801,.Duo,true))
	for _ in 0..<200 {
		if g.hero.ground==GROUND_AIR && g.hero.grace<=STEP { break }
		assert(trip_verify_tick(&g,&o,{axis=1}).kind==.None)
	}
	assert(g.hero.ground==GROUND_AIR && g.hero.grace<=STEP)
	assert(trip_verify_tick(&g,&o,{axis=1,jump=true,held=true}).kind==.None)
	for _ in 0..<200 {
		e:=trip_verify_tick(&g,&o,{axis=1})
		if g.mode==.Rewinding {
			assert(g.death_kind==.Void && e.kind==.No_Jump && e.jump_edge && e.late_press)
			break
		}
	}
	assert(g.mode==.Rewinding)

	// A real jump during grace is not evidence that a late press failed,
	// even when that successful jump cannot bridge the entire first gap.
	o={}
	assert(launch_ferry(&g,801,.Duo,true))
	for _ in 0..<200 {
		if g.hero.ground==GROUND_AIR { break }
		assert(trip_verify_tick(&g,&o,{axis=1}).kind==.None)
	}
	assert(g.hero.ground==GROUND_AIR && g.hero.grace>STEP)
	assert(trip_verify_tick(&g,&o,{axis=1,jump=true,held=true}).kind==.None)
	assert(g.hero.vy< -400)
	for _ in 0..<200 {
		e:=trip_verify_tick(&g,&o,{axis=1,held=true})
		assert(e.kind==.None)
		if g.mode==.Rewinding { break }
	}
	assert(g.mode==.Rewinding && g.death_kind==.Void)
}

verify_trip_evidence :: proc() {
	assert(size_of(Trip_Observer)<=64)
	trip_verify_jump()
	trip_verify_ferry()
	trip_verify_slick(1)
	trip_verify_slick(-1)
	trip_verify_beam(true)
	trip_verify_beam(false)
	fmt.println("PASS Trip observation: real void with absent, late or successful jump; supported ferry left or still present; signed measured held-off Slick; actual beam contact, warning phase not blamed")
}

trip_verify_ferry :: proc() {
	states:=[2]bool{true,false}
	for left in states {
		g:Game
		o:Trip_Observer
		assert(launch_ferry(&g,803,.Duo,true) && ferry_route_board(&g))
		if left {
			assert(ferry_route_wait(&g,300) && ferry_route_call(&g,2))
		} else { assert(ferry_route_wait(&g,610)) }
		for _ in 0..<230 {
			e:=trip_verify_tick(&g,&o,{axis=-1 if left else 1})
			if g.mode==.Rewinding {
				assert(g.death_kind==.Void && g.rewind_ago>=0 &&
				       past_frame(&g,g.rewind_ago).player.ground==g.ferry.layout.tile)
				if left {
					assert(e.kind==.Departed_Ferry &&
					       e.current_deck==ferry_route_deck(&g) &&
					       !trip_feet_on(e.pose,e.current_deck) &&
					       e.former_deck.x==e.pose.x &&
					       e.former_deck.y==e.pose.y+PH &&
					       e.former_deck.width==PW && g.preview_ago!=g.rewind_ago)
				} else { assert(e.kind==.No_Jump && g.preview_ago==g.rewind_ago) }
				break
			}
			assert(e.kind==.None)
		}
		assert(g.mode==.Rewinding)
	}
}

trip_verify_slick :: proc(dir:f32) {
	g:Game
	o:Trip_Observer
	states:=[2]bool{true,false}
	for neutral in states {
		o={}
		assert(launch_momentum(&g,702,true))
		// Mirror the isolated fixture for signed coast proof. The same native
		// movement/terrain/rewind runs, without changing the built-in level.
		tile,lead:=0,f32(399)
		if dir<0 {
			g.level=Level{high_ferry=-1}
			build(&g.level,[]Row{{0,580,606,0,0,0},{812,580,468,0,0,1}})
			g.level.checkpoint=1
			tile,lead=1,858
			g.momentum={count=1,strips={0={tile=1,left=812,right=1120,material=.Slick}}}
			spawn(&g)
		}
		for _ in 0..<220 {
			if (ferry_route_x(&g)-lead)*dir>=0 { break }
			assert(trip_verify_tick(&g,&o,{axis=dir}).kind==.None)
		}
		assert(g.hero.ground==tile && momentum_material(&g)==.Slick)
		x,last:=g.hero.body.x,g.hero.body.x
		for _ in 0..<300 {
			e:=trip_verify_tick(&g,&o,{axis=0 if neutral else dir})
			if g.mode==.Rewinding {
				assert(g.death_kind==.Void)
				if neutral {
					assert(e.kind==.Slick_Coast && e.distance==math.round(last-x) && e.distance*dir>12)
				} else { assert(e.kind==.No_Jump) }
				break
			}
			assert(e.kind==.None)
			if g.hero.ground==tile { last=g.hero.body.x }
		}
		assert(g.mode==.Rewinding)
	}
}

trip_verify_beam :: proc(live:bool) {
	g:Game
	o:Trip_Observer
	load_room(&g,4)
	// Seed an ordinary airborne approach at the beam's coordinates; no
	// synthetic death call. Native gravity, hit order, and echo commit run.
	g.hero={body={1500,354,PW,PH},ground=GROUND_AIR,vy=50}
	g.time=0.20 if live else 2.08
	for _ in 0..<36 {
		e:=trip_verify_tick(&g,&o)
		if g.serial==1 {
			if live {
				assert(g.death_kind==.Laser && e.kind==.Beam_Shutter && e.laser &&
				       overlap(e.pose,e.support) && beam_footprint(&g).x>e.support.x)
			} else { assert(g.death_kind==.Thorns && e.kind==.None) }
			break
		}
		assert(e.kind==.None)
	}
	assert(g.serial==1)
}
