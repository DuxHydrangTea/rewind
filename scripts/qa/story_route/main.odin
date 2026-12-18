// Test-only executable. Copy to the root of a disposable source tree;
// this is not a game mode, runtime command, or room-unlock mechanism.
package main

import g "./src/game"
import "core:fmt"

// Every move comes from the ordinary campaign navigator's Controls.
// This harness never changes hero/world/door positions or calls load_room.
in_reach :: proc(world:^g.Game,a:g.Story_Anchor) -> bool {
	p:=world.hero
	return p.ground>=0 && abs(p.body.x+p.body.width/2-a.pos.x)<=47 &&
		abs(p.body.y+p.body.height-a.pos.y)<=8
}

close_lines :: proc(world:^g.Game) -> int {
	n:=0
	for g.story_session.modal && n<32 {
		g.story_advance(world)
		n+=1
	}
	assert(!g.story_session.modal && n>0)
	return n
}

native_step :: proc(world:^g.Game,c:g.Controls) {
	g.story_step(world,c)
	assert(world.rec==nil && world.unlocked==0,"Story may not create a recorder or change campaign unlock.")
}

near_actor :: proc(world:^g.Game,optional:bool) {
	for _ in 0..<4800 {
		if a,has:=g.story_anchor(world); has && a.optional==optional && in_reach(world,a) {
			assert(!a.used && !a.latch, "Previously completed conversation was offered as new.")
			assert(a.speaker==(.Kha if world.stage==g.ROOM_COUNT-1 else .Mai))
			before,tick,time,history:=world.hero,world.ticks,world.time,world.history_count
			native_step(world,{action=true,axis=1,jump=true,held=true})
			assert(g.story_session.modal && world.hero==before && world.ticks==tick)
			for _ in 0..<72 { native_step(world,{action=true,axis=1,jump=true,held=true}) }
			assert(g.story_session.modal && world.hero==before && world.ticks==tick &&
				world.time==time && world.history_count==history)
			n:=close_lines(world)
			assert(world.hero==before && world.ticks==tick && !g.story_session.ended)
			// This is the production frame adapter's input-release guard, not
			// a race with the navigator's story_step clock below.
			g.story_frame(world,{axis=1,jump=true,held=true,action=true},{},g.STEP*12)
			assert(world.hero==before && world.ticks==tick && !g.story_session.modal)
			_,opened:=g.story_gate(world)
			assert(opened==(!optional && world.stage<g.ROOM_COUNT-1),
				"Optional notes and Kha's final talk alone must not open a gate.")
			if world.stage!=g.ROOM_COUNT-1 { native_step(world,{action=true}) }
			assert(!g.story_session.modal, "Same physical E or Npc prompt must not reopen a spent scene.")
			fmt.printf("STORY_CONTACT room=%d optional=%v at=%.0f,%.0f lines=%d active=%d\n",
				world.stage+1,optional,a.pos.x,a.pos.y,n,world.ticks)
			return
		}
		native_step(world,g.navigator(world))
		assert(world.mode==.Play || world.mode==.Rewinding)
	}
	assert(false,"Navigator did not reach the physical dialogue actor.")
}

final_latch :: proc(world:^g.Game) {
	assert(world.stage==g.ROOM_COUNT-1)
	// Walk into the closed final physical barrier without touching E.
	stalled:=0
	for _ in 0..<300 {
		x:=world.hero.body.x
		native_step(world,{axis=1})
		box,open:=g.story_gate(world)
		assert(!open && !g.story_session.ended && !g.story_session.modal && !world.finished_run)
		if world.hero.body.x+world.hero.body.width>=box.x-2 &&
		   abs(world.hero.body.x-x)<0.05 { stalled+=1 }
		if stalled==8 { break }
	}
	assert(stalled==8,"Kha's conversation alone may not bypass the real final latch.")
	anchor,ready:=g.story_anchor(world)
	assert(ready && anchor.latch && in_reach(world,anchor))
	native_step(world,{action=true})
	_,open:=g.story_gate(world)
	assert(open && !g.story_session.modal && !g.story_session.ended && !world.finished_run)
	fmt.println("STORY_LATCH physical Kha release blocked until a fresh native E; opening is not the ending")
}

portal :: proc(world:^g.Game,stage:int) -> int {
	deaths:=0
	for _ in 0..<4800 {
		before:=world.serial
		native_step(world,g.navigator(world))
		if world.serial!=before {
			assert(world.mode==.Rewinding && !g.story_session.modal)
			_,open:=g.story_gate(world)
			assert(open, "A real death must not reset the completed conversation.")
			deaths+=1
		}
		if g.story_session.modal {
			assert(world.mode==.Review && world.finished_run && world.stage==stage)
			p:=world.level.portal
			assert(g.overlap(world.hero.body,{p.x-26,p.y-40,52,90}) &&
				g.hazard_kind(world,world.hero.body)==.None, "A story clear must be a real, safe native portal.")
			break
		}
		assert(!g.story_session.ended && (world.mode==.Play || world.mode==.Rewinding))
	}
	assert(g.story_session.modal && world.serial>=1 && (stage!=0 || deaths>=1))
	return deaths
}

closed_route :: proc() {
	world:=new(g.Game)
	defer free(world)
	g.story_start(world)
	assert(g.story_session.active && world.stage==0 && world.mode==.Play && world.rec==nil)
	assert(close_lines(world)>1)
	_,open:=g.story_gate(world)
	assert(!open)
	native_step(world,{action=true})
	assert(!g.story_session.modal && !g.story_session.ended, "E far from the actor cannot open a dialogue or ending.")
	stalled:=0
	for _ in 0..<4800 {
		before:=world.hero.body.x
		native_step(world,g.navigator(world))
		assert(world.stage==0 && !world.finished_run && !g.story_session.modal && !g.story_session.ended)
		door,opened:=g.story_gate(world)
		if !opened && world.hero.body.x+world.hero.body.width>=door.x-4 &&
		   abs(world.hero.body.x-before)<0.05 { stalled+=1 }
		if stalled>18 { break }
	}
	assert(stalled>18,"Real inputs must meet a closed physical barrier before an unordered portal.")
	g.story_leave(world)
	assert(!g.story_session.active)
	fmt.println("STORY_NEGATIVE missing required contact blocks native route; no clear or ending")
}

main :: proc() {
	g.ui_settings_state,g.ui_settings_loaded=g.ui_default_settings(),true
	closed_route()
	world:=new(g.Game)
	defer free(world)
	prior:=g.Game{mode=.Menu,unlocked=2,difficulty=.Hard,time=37}
	world^=prior
	g.story_start(world)
	assert(close_lines(world)>1)
	for i in 0..<g.ROOM_COUNT {
		assert(g.story_session.active && world.stage==i && world.mode==.Play && !g.story_session.modal && !g.story_session.ended)
		_,open:=g.story_gate(world)
		assert(!open && !g.story_advance(world),"Every room opens in an independent story state; no free advance.")
		for clear,j in g.story_session.cleared { assert(clear==(j<i)) }
		if i==1 || i==3 { near_actor(world,true) }
		near_actor(world,false)
		assert(!g.story_session.ended && !world.finished_run, "Conversation alone must not trigger a native clear.")
		if i==g.ROOM_COUNT-1 { final_latch(world) }
		deaths:=portal(world,i)
		ticks:=world.ticks
		replies:=close_lines(world)
		fmt.printf("STORY_PORTAL room=%d ticks=%d deaths_after_contact=%d response_lines=%d\n",i+1,ticks,deaths,replies)
		if i<g.ROOM_COUNT-1 {
			assert(world.stage==i+1 && world.mode==.Play && !g.story_session.ended)
		} else {
			assert(g.story_session.ended && world.stage==i)
		}
	}
	for _ in 0..<120 { native_step(world,{action=true,axis=1,jump=true,held=true}) }
	assert(g.story_session.ended && !g.story_session.modal && world.stage==g.ROOM_COUNT-1,
		"Ending stays a one-shot result, not a gameplay action or an automatic restart.")
	g.story_frame(world,{}, {confirm=true},g.STEP)
	assert(!g.story_session.active && world.mode==prior.mode && world.unlocked==prior.unlocked &&
		world.difficulty==prior.difficulty && world.time==prior.time)
	fmt.println("PASS STORY: five actual native portals, Kha dialogue, no second ending, exact return to prior Hub")
}
