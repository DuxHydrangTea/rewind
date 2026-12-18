package main

import "core:fmt"

verify_device_rules :: proc() {
	verify_device_wind()
	verify_device_crumble()
	verify_device_belts()
}

device_test_room :: proc(g:^Game) {
	load_room(g,0)
	g.practice=true
	g.level=Level{high_ferry=-1}
	build(&g.level, []Row{{0,562,510,0,0,1},{584,562,330,0,0,0},{995,562,300,0,0,0}})
	g.level.portal={-100,-100}
	spawn(g)
}

verify_device_wind :: proc() {
	g:=new(Game)
	defer free(g)
	device_test_room(g)
	g.devices.layout.winds[0]={box={20,200,450,362},dir=.Right}
	g.devices.layout.wind_count=1
	assert(device_check(&g.level,&g.devices.layout))
	x:=g.hero.body.x
	for _ in 0..<24 { step(g,{}) }
	assert(g.hero.body.x==x)
	g.hero.body.y-=120
	g.hero.ground=GROUND_AIR
	step(g,{held=true})
	weak:=g.hero.body.x-x
	assert(weak>0.45 && weak<0.60)
	g.devices.layout.winds[0].strong=true
	x=g.hero.body.x
	step(g,{held=true})
	assert(g.hero.body.x-x>1.15 && g.hero.body.x-x<1.3)
	g.devices.layout.winds[0].dir=.Left
	x=g.hero.body.x
	step(g,{held=true})
	assert(g.hero.body.x<x)
	g.devices.layout.winds[0].dir=.Up
	vy:=g.hero.vy
	step(g,{held=true})
	up:=g.hero.vy-vy
	assert(up>0 && up<6)
	g.devices.layout.winds[0].dir=.Down
	vy=g.hero.vy
	step(g,{held=true})
	assert(g.hero.vy-vy>20 && g.hero.body.x==x-148*STEP)
	fmt.println("PASS L3 #1-2: real airborne steps drift both directions; strength, upward/downward influence and grounded baseline")
}

verify_device_crumble :: proc() {
	g:=new(Game)
	defer free(g)
	device_test_room(g)
	g.devices.layout.crumble_count=1
	g.devices.layout.crumbles[0]={tile=1,duration=12}
	assert(device_check(&g.level,&g.devices.layout))
	b:=g.level.tiles[1].box
	g.hero.body={b.x+24,b.y-PH,PW,PH}
	g.hero.ground=1
	past:=g.hero
	assert(!device_crumble_used(g,0) && device_crumble_remaining(g,0)==12)
	step(g,{})
	assert(device_crumble_used(g,0) && device_crumble_remaining(g,0)==12)
	for _ in 0..<11 { step(g,{}) }
	assert(tile_active(g,1) && device_crumble_remaining(g,0)==1)
	step(g,{})
	assert(!tile_active(g,1) && g.hero.ground==GROUND_AIR && device_crumble_remaining(g,0)==0)
	e,ok:=device_event(g,1)
	assert(ok && e.kind==.Collapse && e.index==0 && e.value==1 && e.tick==g.ticks)
	assert(!past_clear(g,past))
	kill(g,.Void)
	t:=g.ticks
	settle_rewind(g)
	assert(g.mode==.Play && !tile_active(g,1) && g.ticks==t && g.devices.event_seq==1)
	device_test_room(g)
	g.devices.layout.crumbles[0]={tile=1,duration=12}
	g.devices.layout.crumble_count=1
	assert(tile_active(g,1) && !device_crumble_used(g,0) && g.devices.event_seq==0 && g.count==0)
	fmt.println("PASS L3 #3/#5: exact 12-tick warning and collapse; lost support rejected; rewind preserves, restart clears")
}

verify_device_belts :: proc() {
	g:=new(Game)
	defer free(g)
	device_test_room(g)
	g.devices.layout.belt_count=2
	g.devices.layout.belts[0]={tile=0,speed=120,carry=false}
	g.devices.layout.belts[1]={tile=1,speed=-96,carry=true}
	assert(device_check(&g.level,&g.devices.layout))
	x:=g.hero.body.x
	for _ in 0..<12 { step(g,{}) }
	assert(abs(g.hero.body.x-x-12)<0.001)
	leave_echo(g)
	still:=g.bodies[0].box
	t:=g.level.tiles[1].box
	g.hero.body={t.x+170,t.y-PH,PW,PH}
	g.hero.ground=1
	step(g,{action=true})
	assert(g.count==2 && g.bodies[1].box.x==t.x+170 && g.mode==.Rewinding)
	settle_rewind(g)
	x=g.bodies[1].box.x
	for _ in 0..<60 { step(g,{}) }
	assert(g.bodies[0].box==still && abs(g.bodies[1].box.x-x+48)<0.01)
	e,ok:=device_event(g,1)
	assert(ok && e.kind==.First_Carry && e.index==1 && e.value==g.bodies[1].number && g.devices.event_seq==1)
	for _ in 0..<260 { step(g,{}) }
	assert(g.bodies[1].box.x==t.x && g.devices.event_seq==1)
	fmt.println("PASS L3 #4: solid belt movement; ordinary echo stationary, marked one moves 48px and stops, one event per echo")
}
