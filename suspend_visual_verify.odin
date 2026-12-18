package main

import "core:fmt"

verify_suspend_visual :: proc() {
	state:Suspend_UI_Control
	assert(suspend_ui_step(&state,.None,true,false,false,0,-1)==.None && state.phase==.Closed)
	assert(suspend_ui_step(&state,.Ready,true,false,false,0,-1)==.Continue && state.phase==.Closed)
	assert(suspend_ui_step(&state,.Mismatch,true,true,false,0,-1)==.None && state.phase==.Problem && !state.yes)
	assert(suspend_ui_step(&state,.Mismatch,false,true,false,0,-1)==.Cancel && state.phase==.Closed)
	assert(suspend_ui_step(&state,.Mismatch,true,false,false,0,-1)==.None)
	assert(suspend_ui_step(&state,.Mismatch,false,false,false,0,1)==.None && state.phase==.Fresh_Confirm && !state.yes)
	assert(suspend_ui_step(&state,.Mismatch,false,true,false,0,-1)==.Cancel)
	assert(suspend_ui_step(&state,.Mismatch,true,false,false,0,-1)==.None)
	assert(suspend_ui_step(&state,.Mismatch,false,false,false,0,1)==.None && state.phase==.Fresh_Confirm)
	assert(suspend_ui_step(&state,.Mismatch,false,false,false,0,1)==.Fresh && state.phase==.Closed)
	assert(suspend_ui_step(&state,.Corrupt,true,false,false,0,-1)==.None)
	assert(suspend_ui_step(&state,.Corrupt,false,false,true,0,1)==.Cancel && state.phase==.Closed)
	assert(suspend_ui_step(&state,.Mismatch,false,false,false,0,-1,discard=true)==.None && state.phase==.Closed)
	assert(suspend_ui_step(&state,.Ready,false,false,false,0,-1,discard=true,difficulty=.Hard)==.None &&
	       state.phase==.Discard_Confirm && !state.yes && state.discard_mode==.Hard)
	assert(suspend_ui_step(&state,.Ready,false,true,false,0,-1,discard=true,difficulty=.Hard)==.Cancel)
	assert(suspend_ui_step(&state,.Ready,false,false,false,0,-1,discard=true,difficulty=.Hard)==.None)
	assert(suspend_ui_step(&state,.Ready,false,true,false,1,-1,difficulty=.Assist)==.Cancel)
	assert(suspend_ui_step(&state,.Ready,false,false,false,0,-1,discard=true,difficulty=.Hard)==.None)
	assert(suspend_ui_step(&state,.Ready,false,true,false,1,-1,difficulty=.Hard)==.Discard)
	save:=suspend_ui_control
	suspend_ui_control={phase=.Fresh_Confirm,yes=true}
	suspend_ui_focus_lost()
	assert(suspend_ui_control.phase==.Problem && !suspend_ui_control.yes)
	suspend_ui_control=save
	assert(suspend_ui_kind({status=.Ready,meta={stage=2,lives=3,difficulty=.Standard}})==.Ready)
	assert(suspend_ui_kind({status=.Ready,meta={stage=ROOM_COUNT,lives=3,difficulty=.Standard}})==.Corrupt)

	p:=Player{body={58,500,PW,PH},face=1,ground=0}
	t:=Rect{0,500+PH,330,130}
	assert(beacon_rest_near_box(p.body,t,76) && !beacon_rest_near_box(p.body,t,135))
	assert(hero_rest_breath(p,0,false,true,false)>0 && hero_rest_breath(p,0,false,false,false)==0)
	assert(hero_rest_breath(p,0,true,true,false)==0 && hero_rest_breath(p,0,false,true,true)==0)
	a:=hero_silhouette(p,.Idle,false,0,0)
	b:=hero_silhouette(p,.Idle,false,0,1)
	assert(b.coat_width>a.coat_width && b.collar<a.collar && b.head==a.head &&
	       b.foot_front==a.foot_front && b.foot_rear==a.foot_rear && a.center==b.center)
	assert(hero_silhouette(p,.Idle,true,0,1)==hero_silhouette(p,.Idle,true,0,0))
	assert(suspend_save_requested(true,false,false,true) && !suspend_save_requested(false,true,true,true))
	fmt.println("PASS Suspend visuals #14–17: anchored idle breath, beacon support bounds, verified-only Continue and focus/cancel-safe fresh modal")
}
