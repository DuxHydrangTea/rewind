package game

import "core:fmt"
import rl "vendor:raylib"

// 600-frame fixture with two turns and a jump. The 720-entry ring wraps
// while building it. We compare with coordinates of the precomputed route,
// not with the replayer's own history indexing.
path_fixture :: proc(g:^Game) {
	load_room(g,4)
	for i in 0..<981 {
		g.ticks=i
		g.hero=path_expected(i)
		add_past(g)
	}
	g.hero=path_expected(981)
	g.ticks=981
	g.scroll=550
	kill(g)
	assert(g.preview_exact && g.preview_ago==599)
	assert(g.mode==.Rewinding)
}

path_expected :: proc(tick:int) -> Player {
	// All the samples used in the test are clear of terrain on this route.
	t:=clamp(f32(tick-381)/600,0,1)
	x:=472+420*t
	if t>=0.25 && t<0.5 { x=577+680*(t-0.25) }
	if t>=0.5 && t<0.75 { x=747-360*(t-0.5) }
	if t>=0.75 { x=657+760*(t-0.75) }
	y:=f32(250)
	if t>0.25 && t<0.75 { y-=90*(1-abs(t-0.5)*4) }
	return {body={x,y,PW,PH},ground=GROUND_AIR,face=1}
}

verify_rewind_path :: proc() {
	g:Game
	path_fixture(&g)
	assert(g.history_count==PAST_CAP && g.history_at!=0)
	assert(rewind_actor(&g,0).body==path_expected(981).body)
	assert(rewind_actor(&g,0.25).body==path_expected(831).body)
	assert(rewind_actor(&g,0.5).body==path_expected(681).body)
	assert(rewind_actor(&g,0.75).body==path_expected(531).body)
	assert(rewind_actor(&g,1).body==path_expected(381).body)
	p:=rewind_actor(&g,150.5/600)
	a,b:=path_expected(831),path_expected(830)
	assert(abs(p.body.x-(a.body.x+b.body.x)/2)<0.003)
	assert(abs(p.body.y-(a.body.y+b.body.y)/2)<0.003)
	for _ in 0..<70 {
		step(&g,{axis=1,jump=true,held=true})
		p=rewind_actor(&g,rewind_progress(&g))
		assert(g.mode==.Rewinding && g.hero.body==path_expected(981).body)
		assert(p.body.x+PW/2>=g.scroll && p.body.x+PW/2<g.scroll+W)
	}
	finish_rewind(&g)
	assert(g.hero.body==path_expected(381).body && g.history_count==0)
	fmt.println("PASS: reverse avatar follows turns and jump, adjacent interpolation, ring wrap")
}

// Checks the actual framebuffer, not just the math used to choose a frame.
// The opaque hero has a wide gold belt below its light padded torso.
// The stationary destination/teal trail cannot yield this paired signature.
verify_rewind_framebuffer :: proc() {
	g:Game
	path_fixture(&g)
	ages:=[4]int{0,150,300,450}
	for age in ages {
		t:=f32(age)/REWIND_TICKS
		g.timer=rewind_duration(&g)*(1-t)
		g.scroll=500 if age<300 else 400
		expected:=path_expected(981-age).body
		paint(&g,false)
		paint(&g,false)
		i:=rl.LoadImageFromScreen()
		x:=i32(expected.x+PW/2-g.scroll)
		y:=i32(expected.y)
		belt,torso:=0,0
		for offset in i32(-4)..=4 {
			belt+=int(rl.GetImageColor(i,x+offset,y+32)==GOLD)
			torso+=int(rl.GetImageColor(i,x+offset,y+26)==LIGHT)
		}
		rl.UnloadImage(i)
		if belt<7 || torso<4 { fmt.println("Expected solid avatar at age",age,"gold belt / light torso",belt,torso) }
		assert(belt>=7 && torso>=4)
	}
	fmt.println("PASS: four hidden framebuffer checkpoints show the solid actor retracing the route")
}

verify_input_rewind_path :: proc() {
	g:Game
	restart(&g)
	for _ in 0..<730 { step(&g,{}) }
	for _ in 0..<80 { step(&g,{axis=1}) }
	last_right,last_right_tick:=g.hero.body,g.ticks
	for i in 0..<43 { step(&g,{axis=-1,jump=i==0,held=true}) }
	apex,apex_tick:=g.hero.body,g.ticks
	assert(apex.x<last_right.x-90 && apex.y<last_right.y-100)
	for _ in 0..<100 { if g.mode!=.Play { break }; step(&g,{axis=1,held=true}) }
	assert(g.mode==.Rewinding && g.hero.body.x>last_right.x && g.preview_exact)
	forward_turn:=rewind_pose_at_tick(&g,last_right_tick).body
	jump_top:=rewind_pose_at_tick(&g,apex_tick).body
	assert(abs(forward_turn.x-last_right.x)<0.005 && abs(forward_turn.y-last_right.y)<0.005)
	assert(abs(jump_top.x-apex.x)<0.005 && abs(jump_top.y-apex.y)<0.005)
	assert(g.rewind_count<300) // Old idle frames no longer stall the bright actor.
	fmt.println("PASS: real input reversed through turn and jump apex; idle poses collapsed")
}

// All snapshots can become invalid in the current world even if the hero
// genuinely traveled: this ferry carried the player before moving elsewhere.
verify_blocked_route_animation :: proc() {
	g:Game
	load_room(&g,2)
	g.hero.ground=1
	g.hero.body.y=g.level.tiles[1].box.y-PH
	for i in 0..<95 {
		g.ticks=i
		g.hero.body.x=321+f32(i)*0.5
		add_past(&g)
	}
	g.ticks=95
	g.hero.body.x=368.5
	g.time=1.92
	move_ferry(&g)
	// Reproduce the fatal old trajectory separately from the current ferry.
	g.hero.body.x=368.5
	kill(&g)
	assert(g.mode==.Rewinding && g.preview_ago==-1)
	assert(rewind_actor(&g,0).body.x==368.5)
	assert(abs(rewind_actor(&g,0.5).body.x-344.75)<0.001)
	assert(rewind_actor(&g,1).body.x==321)
}

rewind_pose_at_tick :: proc(g:^Game,tick:int) -> Player {
	for i in 1..<g.rewind_count {
		if past_frame(g,int(g.rewind_route[i])).tick==tick {
			return rewind_actor(g,f32(i)/f32(g.rewind_count-1))
		}
	}
	panic("Expected route point missing")
}
