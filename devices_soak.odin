package main

import "core:fmt"
import "core:time"

// Inputs only after the synthetic room is built: walk, jump, wait and
// deliberate echo imprints. No injection of holes, deaths, poses or timers.
verify_devices_soak :: proc() {
	start:=time.tick_now()
	hash_a,ticks,deaths,events:=device_soak()
	hash_b,ticks_b,deaths_b,events_b:=device_soak()
	assert(hash_a==hash_b && ticks==ticks_b && deaths==deaths_b && events==events_b)
	ms:=time.duration_milliseconds(time.tick_since(start))
	fmt.printf("PASS L3 #29: two identical %d-tick Ga Gió runs; %d real deaths, cap 12, %d device events, collapse forced valid beacon; digest %016x (%0.1f ms)\n",ticks,deaths,events,hash_a,ms)
}

device_soak :: proc() -> (u64,int,int,int) {
	g:=new(Game)
	defer free(g)
	device_test_room(g)
	g.level=Level{high_ferry=-1}
	build(&g.level, []Row{{0,548,215,0,0,1},{215,548,1180,0,0,0},{1520,530,140,0,0,0},
		{1510,550.08,166,166,0,0},{1760,560,340,0,0,0}})
	g.level.tiles[2].box.height=12
	g.level.portal={-125,-125}
	g.devices.layout={wind_count=1,belt_count=1,crumble_count=1}
	g.devices.layout.winds[0]={box={1310,310,360,220},dir=.Right}
	g.devices.layout.belts[0]={tile=1,speed=180,carry=true}
	g.devices.layout.crumbles[0]={tile=2,duration=900}
	assert(device_check(&g.level,&g.devices.layout))
	spawn(g)
	jumped:=false
	for _ in 0..<2100 {
		if g.serial>0 { break }
		p:=g.hero
		if p.ground==2 { step(g,{}); continue }
		jump:=!jumped && p.ground==1 && p.body.x>=1322
		if jump { jumped=true }
		axis:=f32(1) if p.body.x<1560 else 0
		step(g,{axis=axis,jump=jump,held=true})
	}
	if g.serial!=1 || g.beacon_returns!=1 {
		fmt.println("Soak landing trace",g.hero.body,g.hero.ground,g.ticks,g.serial,g.beacon_returns,device_crumble_remaining(g,0))
	}
	assert(jumped && g.serial==1 && g.death_kind==.Thorns && g.beacon_returns==1 && g.preview_ago==-1)
	assert(!device_tile_live(g,2) && g.devices.event_seq==1)
	settle_rewind(g)
	assert(g.mode==.Play && g.hero.ground==0 && past_clear(g,g.hero))
	for i in 0..<300 {
		before:=g.serial
		target:=f32(267+(i%9)*21)
		for _ in 0..<1000 {
			assert(g.mode==.Play && g.lives==LIVES && g.count<=MAX_BODIES)
			assert(g.hero.body.x>=0 && g.hero.body.x+PW<=g.level.width && !device_tile_live(g,2))
			for e in g.bodies[:g.count] {
				assert(e.box.x>=0 && e.box.x+PW<=g.level.width && e.box.y>=0 && e.box.y< H)
			}
			p:=g.hero
			step(g,{axis=1,action=p.ground==1 && p.body.x>=target})
			if g.serial>before { break }
		}
		assert(g.serial==before+1 && g.death_kind==.Belt && g.mode==.Rewinding)
		phase,sequence:=g.ticks,g.devices.event_seq
		settle_rewind(g)
		assert(g.mode==.Play && g.ticks==phase && g.devices.event_seq==sequence)
		assert(past_clear(g,g.hero) && g.count==min(i+2,MAX_BODIES))
	}
	for _ in 0..<36 { step(g,{}) }
	assert(g.devices.event_seq==301 && g.count==MAX_BODIES && g.devices.crumble_started[0]>0)
	first,ok:=device_event(g,g.devices.event_seq)
	assert(ok && first.kind==.First_Carry && first.value==g.serial && first.tick<=g.ticks)
	_,ok=device_event(g,1)
	assert(!ok) // a fixed ring, not a list that grows on each death
	return rt_state_hash(g) ~ u64(g.devices.event_seq),g.ticks,g.serial,g.devices.event_seq
}
