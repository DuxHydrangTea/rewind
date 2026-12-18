package main

import rl "vendor:raylib"

// Unlike a spike, gate or ferry, the rest mark is an open arch with a
// seated ledge and dawn notch. All parts remain recognizable in monochrome.
// This helper draws only; it never creates a floor or changes a player pose.
draw_rest_beacon :: proc(x,y:f32,active:bool,bench_dir:f32=1) {
	c:=LIGHT if active || ui_high_contrast() else alpha(LIGHT,165)
	stone:=SLATE
	recess:=INK
	faint_shadow(x,y+3,17)
	// The stone profile replaces the old glowing cloth, at the old anchor.
	p:=Vec{x,y-49}
	rl.DrawRing(p,11,17,180,360,26,stone)
	rl.DrawRing(p,15,17,180,360,26,c)
	for d in ([2]f32{-1,1}) {
		s:=x+d*14
		block(s-3,y-50,6,44,stone)
		block(s-2,y-48,2,42,c)
		block(s-2,y-28,5,2,recess)
		block(s-2,y-16,5,2,recess)
	}
	block(x-19,y-6,38,6,stone)
	block(x-17,y-5,34,1,c)
	block(x-6,y-26,12,2,c)
	block(x-4,y-22,8,2,c)
	block(x-1,y-39,2,8,c)
	rl.DrawRing({x,y-47},3,4,0,360,16,c)
	// Furniture silhouette, not another collision ledge: it sits flush at the
	// same world floor, on whichever side has a little horizontal room.
	if bench_dir!=0 {
		a:=x+bench_dir*31
		block(a-10,y-13,20,5,stone)
		block(a-9,y-13,18,1,c)
		block(a-8,y-8,3,6,stone)
		block(a+5,y-8,3,6,stone)
	}
}

beacon_rest_near_box :: proc(b,t:Rect,anchor:f32) -> bool {
	return abs(b.x+b.width/2-anchor)<=58 && abs(b.y+b.height-t.y)<=1
}

// Narrow campaign scope shared by the checkpoint drawing and no new runtime
// capability. Actual save permission still belongs exclusively to preflight.
suspend_ui_campaign :: proc(g:^Game) -> bool {
	return g.pack==nil && g.annex_id==0 && g.editor_room==0 && g.remix_id==0 &&
	       g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.challenge.id==0 &&
	       !g.practice && !g.checkpoint_drill
}

beacon_rest_index :: proc(g:^Game) -> int {
	if !suspend_ui_campaign(g) || (g.mode!=.Play && g.mode!=.Pause && g.mode!=.Rewinding) { return -1 }
	i:=g.level.checkpoint
	if i<0 || i>=g.level.count { return -1 }
	t:=g.level.tiles[i]
	if !t.flag || t.travel!=0 || t.box.width<PW || t.box.height<=0 { return -1 }
	return i
}

hero_at_rest_beacon :: proc(g:^Game,index:int) -> bool {
	if index<0 || g.hero.ground!=index || (g.mode!=.Play && g.mode!=.Pause) { return false }
	t:=g.level.tiles[index]
	return beacon_rest_near_box(g.hero.body,t.box,beacon(t)) && hazard_kind(g,g.hero.body)==.None
}
