package main

import rl "vendor:raylib"

UI_Focus_State :: struct {waiting:bool}
UI_Focus_Action :: struct {block,pause:bool}

ui_focus_step :: proc(s:^UI_Focus_State, focused, neutral:bool) -> UI_Focus_Action {
	if !focused { s.waiting=true; return {true,true} }
	if s.waiting {
		if neutral { s.waiting=false }
		return {true,false}
	}
	return {}
}

UI_Pad_Link :: struct {
	id:int,
	armed:bool,
	nav_x,nav_y,edge_x,edge_y:int,
}

ui_pad_step :: proc(link:^UI_Pad_Link,id:int,neutral:bool,x,y:int) -> bool {
	lost:=link.id>=0 && (id<0 || id!=link.id)
	if id!=link.id { link^={id=id} }
	link.edge_x,link.edge_y=0,0
	if id<0 { return lost }
	if !link.armed {
		if neutral { link.armed=true }
		return lost
	}
	if x!=link.nav_x { link.edge_x=x }
	if y!=link.nav_y { link.edge_y=y }
	link.nav_x,link.nav_y=x,y
	return lost
}

ui_focus: UI_Focus_State
ui_pad_link: UI_Pad_Link={id=-1}
ui_device_pad: bool
ui_pad_lost_time: f32

ui_find_pad :: proc() -> int {
	for id in 0..<4 { if rl.IsGamepadAvailable(i32(id)) { return id } }
	return -1
}

ui_pad_neutral :: proc(id:i32,zone:f32) -> bool {
	if id<0 { return true }
	for b in rl.GamepadButton {
		if b!=.UNKNOWN && rl.IsGamepadButtonDown(id,b) { return false }
	}
	axes:=[?]rl.GamepadAxis{.LEFT_X,.LEFT_Y,.RIGHT_X,.RIGHT_Y}
	for axis in axes {
		if abs(rl.GetGamepadAxisMovement(id,axis))>zone { return false }
	}
	return true
}

ui_sign :: proc(x:f32) -> int { return int(x>0)-int(x<0) }

ui_poll_pad :: proc() -> bool {
	id:=ui_pad_link.id
	if id<0 || !rl.IsGamepadAvailable(i32(id)) { id=ui_find_pad() }
	zone:=ui_settings().dead_zone
	if id<0 { return ui_pad_step(&ui_pad_link,-1,true,0,0) }
	x:=ui_sign(ui_dead_zone(rl.GetGamepadAxisMovement(i32(id),.LEFT_X),max(0.40,zone)))
	y:=ui_sign(ui_dead_zone(rl.GetGamepadAxisMovement(i32(id),.LEFT_Y),max(0.40,zone)))
	return ui_pad_step(&ui_pad_link,id,ui_pad_neutral(i32(id),zone),x,y)
}

ui_active_pad :: proc() -> i32 {
	return i32(ui_pad_link.id) if ui_pad_link.armed && ui_pad_link.id>=0 else -1
}

ui_controls_neutral :: proc() -> bool {
	for k in rl.KeyboardKey {
		if k!=.KEY_NULL && rl.IsKeyDown(k) { return false }
	}
	if rl.IsMouseButtonDown(.LEFT) || rl.IsMouseButtonDown(.RIGHT) || rl.IsMouseButtonDown(.MIDDLE) { return false }
	return ui_pad_neutral(i32(ui_pad_link.id),ui_settings().dead_zone)
}

ui_focus_gate :: proc(g:^Game) -> bool {
	focused:=rl.IsWindowFocused()
	if ui_poll_pad() {
		if ui_settings_capture==2 { ui_settings_capture=0 }
		if ui_device_pad {
			ui_device_pad=false
			ui_pad_lost_time=3
			if g.mode==.Play { g.mode=.Pause }
		}
	}
	ui_pad_lost_time=max(0,ui_pad_lost_time-min(rl.GetFrameTime(),0.1))
	res:=ui_focus_step(&ui_focus,focused,ui_controls_neutral() if focused && ui_focus.waiting else false)
	if res.pause {
		if g.mode==.Play { g.mode=.Pause }
		ui_sound_stop()
	}
	if res.block { for rl.GetKeyPressed()!=.KEY_NULL {} }
	return res.block
}

ui_input_label :: proc(action:UI_Action,buf:[]u8) -> string {
	s:=ui_settings()
	return ui_pad_name(s.pad[action]) if ui_device_pad && ui_active_pad()>=0 else ui_key_name(s.keys[action],buf)
}

ui_pressed_pad_button :: proc(pad:i32) -> rl.GamepadButton {
	if pad>=0 {
		for b in rl.GamepadButton { if b!=.UNKNOWN && rl.IsGamepadButtonPressed(pad,b) { return b } }
	}
	return .UNKNOWN
}
