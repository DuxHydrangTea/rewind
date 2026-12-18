package game

import rl "vendor:raylib"

trip_shortcut :: proc() -> bool {
	return rl.IsKeyPressed(.Y) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)) &&
	       (rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT))
}

trip_panel_free :: proc() -> bool {
	return !profile_help_open && !suspend_ui_modal_open() && !journey_view.open &&
	       !ui_restart_modal.open && !editor_open && !ui_settings_open &&
	       !render_quality_draft.open && perf_preview.choice==.Off
}

trip_toggle_available :: proc(g:^Game,demo:bool) -> bool {
	return !demo && !trip_practicing(g) && trip_panel_free() &&
	       (g.mode==.Menu || (g.mode==.Pause && trip_lane(g).chapter!=.None))
}

trip_neutral :: proc(c:Controls,b:UI_Buttons) -> bool {
	if c.axis!=0 || c.held || c.jump || c.action || c.push || b.pause || b.confirm || b.back ||
	   b.practice || b.reset || rl.IsMouseButtonDown(.LEFT) { return false }
	pad:=ui_active_pad()
	for a in ([5]UI_Action{.Action,.Practice,.Back,.Confirm,.Pause}) {
		if ui_key_held(ui_settings(),a,pad) { return false }
	}
	return true
}

trip_brake :: proc() {
	trip_state.neutral,trip_state.pending_jump,trip_state.pending_action,trip_state.accum=true,false,false,0
}

trip_control :: proc(g:^Game,t:^Training,demo:bool,selection:^int,dt:f32) -> bool {
	trip_sync(g)
	if trip_toggle_available(g,demo) && (trip_shortcut() || (g.mode==.Menu && trip_hub_click())) {
		trip_toggle(g)
		return true
	}
	if !trip_owns(g) { return false }
	s:=&trip_state
	fork:=trip_practicing(g)
	v:=trip_view(g)
	if !fork && !s.neutral && (!v.active || !trip_panel_free()) { return false }
	c,b:=ui_controls(g,false)
	if s.neutral {
		if trip_neutral(c,b) { s.neutral=false }
		return true
	}
	if fork {
		if b.back || trip_practice_return_click() {
			trip_leave(g,t)
			ui_sound_stop()
			return true
		}
		trip_exercise_frame(g,selection,c,b,dt)
		return true
	}
	click:=trip_offer_click()
	if b.back || click==.Dismiss {
		s.offer={}
		return true
	}
	if v.can_practice && (b.practice || click==.Practice) {
		trip_enter(g,t)
		return true
	}
	return false
}

trip_exercise_frame :: proc(g:^Game,selection:^int,c:Controls,b:UI_Buttons,dt:f32) {
	s:=&trip_state
	t:=&s.exercise
	if g.mode==.Pause || g.mode==.Won || g.mode==.Over {
		if b.reset || ((g.mode==.Won || g.mode==.Over) && b.confirm) {
			training_start(g,t,t.kind)
			trip_brake()
		} else if g.mode==.Pause && (b.pause || b.confirm) {
			g.mode=.Play
			trip_brake()
		}
		return
	}
	if g.mode==.Play && b.pause {
		g.mode=.Pause
		trip_brake()
		return
	}
	demo:=false
	if g.mode==.Play && training_input(g,t,selection,&demo,b) { return }
	t.notice_time=max(0,t.notice_time-dt)
	before:=g.mode
	resolve_overlay(g,dt,b.skip)
	sound_transition(before,g,b.skip || g.skip_fx)
	s.pending_jump=s.pending_jump || (before==.Play && g.mode==.Play && c.jump)
	s.pending_action=s.pending_action || (before==.Play && g.mode==.Play && c.action)
	s.accum+=training_frame_time(g,t,dt)
	for s.accum>=STEP {
		step_cmd:=c
		step_cmd.jump,step_cmd.action=s.pending_jump,s.pending_action
		s.pending_jump,s.pending_action=false,false
		s.accum-=STEP
		old:=g.mode
		training_step(g,t,step_cmd)
		sound_transition(old,g)
		if g.mode==.Won || g.mode==.Over { return }
	}
}
