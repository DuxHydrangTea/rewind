package main

import "core:fmt"
import "core:strings"

verify_cable_picker_visual :: proc() {
	assert(UI_HUB_COUNT==8)
	hub:=ui_hub_card_rect(UI_HUB_CABLE)
	assert(ui_hub_hit(rw_box_center(hub))==UI_HUB_CABLE)
	assert(ui_hub_step(4,1)==UI_HUB_CABLE && ui_hub_step(UI_HUB_CABLE,1)==UI_HUB_WATER)
	assert(ui_hub_step(0,-1)==UI_HUB_WIND && ui_hub_step(UI_HUB_WIND,1)==0)
	en,vi:=CABLE_HINT_EN,CABLE_HINT_VI
	for id in 1..=CABLE_UI_COUNT {
		r:=station_card_rect(id)
		assert(cable_picker_hit(rw_box_center(r))==id)
		assert(cable_picker_hit({r.x+r.width,r.y+4})==0)
		assert(len(strings.trim_space(en[id-1]))>20 && len(strings.trim_space(vi[id-1]))>20)
	}
	assert(cable_picker_hit(rw_box_center(CABLE_BACK_RECT))==0)
	assert(cable_picker_move(1,{left=true})==7 && cable_picker_move(7,{right=true})==1)
	assert(cable_picker_move(2,{down=true})==6 && cable_picker_move(6,{up=true})==2)
	assert(cable_picker_move(5,{})==5)
	// Feed the same edge detector used by the native pad and the actual
	// letterbox inverse used by pointer clicks; no hardware is implied.
	pad:=UI_Pad_Link{id=-1}
	assert(!ui_pad_step(&pad,2,true,0,0) && pad.armed)
	assert(!ui_pad_step(&pad,2,false,0,1) && cable_picker_move(2,{down=pad.edge_y>0})==6)
	assert(!ui_pad_step(&pad,2,false,0,1) && cable_picker_move(6,{down=pad.edge_y>0})==6)
	pos,ok:=ui_screen_point({581,302},960,680)
	assert(ok && cable_picker_hit(pos)==3)
	_,ok=ui_screen_point({581,30},960,680)
	assert(!ok)
}

verify_cable_visual :: proc() {
	verify_cable_picker_visual()
	rail:=Cable_Rail{start={100,400},primary={322,350},alternate={350,433},ticks=96,group=0}
	p:=Player{body={180,376,PW,PH},ground=-1,face=1}
	trip:=Cable_Trip{rail=0,progress=48,active=true}
	start:=cable_art_pose(p,rail,Cable_Trip{active=true},0,false)
	mid:=cable_art_pose(p,rail,trip,0,false)
	alt:=trip; alt.alternate=true
	branch:=cable_art_pose(p,rail,alt,0,false)
	released:=cable_art_pose(p,rail,trip,6,false)
	neutral:=cable_art_pose(p,rail,trip,0,true)
	assert(start.knee[0]!=mid.knee[0] && start.coat==mid.coat)
	assert(mid.hand[0].y<mid.head.y && mid.hand[1].y<mid.head.y)
	assert(mid.boot[0].y<p.body.y+p.body.height && mid.boot[1].y<p.body.y+p.body.height)
	assert(mid.hand[0].y!=branch.hand[0].y && mid.scarf.y!=branch.scarf.y)
	assert(released.hand[0].y>mid.hand[0].y && released.coat==mid.coat)
	assert(neutral==cable_art_pose(p,rail,Cable_Trip{active=true},0,true))
	assert(cable_art_end(rail,false)==rail.primary && cable_art_end(rail,true)==rail.alternate)
	assert(cable_route_active(false,false) && cable_route_active(true,true))
	assert(!cable_route_active(true,false) && !cable_route_active(false,true))
	assert(cable_rig_light(CABLE_STEEL)<cable_rig_light(CABLE_ROUTE_OFF))
	assert(cable_rig_light(CABLE_ROUTE_OFF)<cable_rig_light(TEAL))
	fmt.println("PASS Ga Cap visuals #14–17: grounded-in-collider rider, branch/direction luma, picker/letterbox and software pad focus")
}
