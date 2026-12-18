package main

import "core:fmt"

verify_tuning :: proc() {
	tests:=[1]Rect{{100,450,52,20}}
	p:=Player{body={66,468,PW,PH},ground=GROUND_AIR,vy=-100}
	assert(corner_tweak(p,471,tests[:])==-2)
	p.body.x=110
	assert(corner_tweak(p,471,tests[:])==0)
	p.body.x=66
	blocked:=[2]Rect{tests[0],{48,469,17,35}}
	assert(corner_tweak(p,471,blocked[:])==0)
	p.vy=100
	assert(corner_tweak(p,467,tests[:])==0)
	g:Game
	restart(&g)
	g.hero.body.x=355
	g.return_axis,g.return_timer=1,0.20
	assert(return_command(&g,{axis=1}).axis==0)
	assert(return_command(&g,{axis=-1}).axis==-1)
	g.return_axis,g.return_timer=1,0.20
	assert(return_command(&g,{axis=1,jump=true}).axis==1)
	g.return_axis,g.return_timer=1,0.20
	g.hero.body.x=100
	assert(return_command(&g,{axis=1}).axis==1)
	load_room(&g,4)
	g.hero.body.x=1300
	g.camera_look=100
	right,_,_:=camera_view(&g)
	g.camera_look=-100
	left,_,_:=camera_view(&g)
	assert(right>left+190)
	path_fixture(&g)
	for _ in 0..<64 {
		step(&g,{})
		actor_x:=rewind_pose(&g).body.x+PW/2
		death_x:=g.hero.body.x+PW/2
		assert(actor_x>=g.scroll && actor_x<=g.scroll+W)
		assert(death_x>=g.scroll && death_x<=g.scroll+W)
	}
	verify_trap_bounds()
	fmt.println("PASS: corner nudge is tiny and midair-only; recovery redirects immediately; camera looks ahead")
}

verify_trap_bounds :: proc() {
	g:Game
	restart(&g)
	spike:=spike_rect(g.level.tiles[0])
	assert(hazard_kind(&g,{spike.x-1,spike.y,1,1})==.None)
	assert(hazard_kind(&g,{spike.x,spike.y,1,1})==.Thorns)
	assert(hazard_kind(&g,{spike.x,spike.y-1,1,1})==.None)
	assert(hazard_kind(&g,{0,H-12-SPIKE_H,1,1})==.Void)
	load_room(&g,4)
	g.time=2.12
	assert(beam_warning(&g) && beam_rect(&g).width==0)
	q:=beam_footprint(&g)
	assert(hazard_kind(&g,{q.x,q.y,1,1})==.None)
	g.time=2.36
	assert(!beam_warning(&g) && beam_footprint(&g)==beam_rect(&g))
	assert(hazard_kind(&g,{q.x,q.y,1,1})==.Laser)
	assert(hazard_kind(&g,{q.x,q.y-1,1,1})==.None)
	fmt.println("PASS: exact hazard edges and nonlethal beam telegraph before firing")
}
