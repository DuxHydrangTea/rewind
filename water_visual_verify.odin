package main

import "core:fmt"

// No window, profile, textures or timers. The visual helpers must not mutate
// the fixed collision body, and the seven-card selectors preserve old controls.
verify_water_visual :: proc() {
	p:=Player{body={51,500,PW,PH},face=1,ground=0}
	assert(hero_pose(p,false)==.Idle && hero_pose(p,true)==.Run)
	idle:=hero_silhouette(p,.Idle)
	p.stride=0.83
	run:=hero_silhouette(p,.Run)
	assert(idle.foot_front!=run.foot_front && idle.hand_rear!=run.hand_rear)
	assert(idle.foot_front.y==p.body.y+p.body.height)
	p.face=-1
	mirror:=hero_silhouette(p,.Run)
	assert(mirror.center==run.center && mirror.hand_front.x+run.hand_front.x==2*run.center)
	assert(mirror.knee_front.x+run.knee_front.x==2*run.center)
	p.squash=0.19
	assert(hero_pose(p,true)==.Land && hero_silhouette(p,.Land).head>idle.head)
	p.ground=-1
	p.vy=-180
	assert(hero_pose(p,false)==.Rise)
	p.vy=230
	assert(hero_pose(p,false)==.Fall)
	assert(hero_silhouette(p,.Rise).hand_front.y<hero_silhouette(p,.Fall).hand_front.y)
	assert(p.body==(Rect{51,500,PW,PH}))

	assert(water_draw_strength({0,0})==0 && water_draw_strength({-52,0})==1 &&
	       water_draw_strength({78,0})==2 && water_draw_strength({0,-700})==3)
	assert(water_draw_air(0)==.Critical && water_draw_air(WATER_AIR_TICKS)==.Clear &&
	       water_draw_air(WATER_AIR_TICKS/3)==.Warning)
	r:=ui_hub_card_rect(UI_HUB_WATER)
	assert(ui_hub_hit({r.x+10,r.y+10})==UI_HUB_WATER && ui_hub_hit({1030,160})==UI_HUB_WIND)
	assert(ui_hub_step(UI_HUB_WIND,-1)==UI_HUB_WATER &&
	       ui_hub_step(UI_HUB_WATER,1)==UI_HUB_WIND &&
	       ui_hub_step(UI_HUB_WIND,1)==0)
	vn,hints:=WATER_ROOM_VI,WATER_ROOM_HINT_VI
	for i in 1..=WATER_COUNT {
		box:=station_card_rect(i)
		assert(water_picker_hit({box.x+14,box.y+14})==i)
		assert(water_title(i)!="" && vn[i-1]!="" && hints[i-1]!="")
	}
	assert(water_picker_move(7,{right=true})==1 && water_picker_move(1,{left=true})==7)
	assert(water_picker_move(1,{down=true})==5 && water_picker_hit({12,12})==0)
	fmt.println("PASS Tide visuals #14–17: humanoid poses and unchanged collider, distinct current/breath cues, chapter hub and seven-room navigation")
}
