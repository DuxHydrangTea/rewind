package main

import "core:fmt"
import rl "vendor:raylib"

UI_Action :: enum {Left, Right, Jump, Action, Push, Pause, Confirm, Practice, Back, Hint, Reset}
UI_Bindings :: struct {
	keys: [UI_Action]rl.KeyboardKey,
	pad: [UI_Action]rl.GamepadButton,
	dead_zone: f32,
	reduce_motion, large_hud, contrast, jump_guide, aliases, vietnamese: bool,
}

UI_Buttons :: struct {
	confirm, pause, back, rewind, practice, left, right, up, down, skip, hint, reset, last: bool,
}

UI_ACTIONS :: [UI_Action]string{
	.Left="Move left",.Right="Move right",.Jump="Jump / skip",.Action="Interact",.Push="Nudge",.Pause="Pause",.Confirm="Confirm / skip",.Practice="Practice",.Back="Back",.Hint="Hint",.Reset="Restart",
}

ui_default_settings :: proc() -> UI_Bindings {
	return {
		keys={.Left=.A,.Right=.D,.Jump=.SPACE,.Action=.E,.Push=.LEFT_SHIFT,.Pause=.P,.Confirm=.ENTER,.Practice=.TAB,.Back=.BACKSPACE,.Hint=.H,.Reset=.R},
		pad={.Left=.LEFT_FACE_LEFT,.Right=.LEFT_FACE_RIGHT,.Jump=.RIGHT_FACE_DOWN,.Action=.RIGHT_FACE_LEFT,.Push=.RIGHT_TRIGGER_1,.Pause=.MIDDLE_RIGHT,.Confirm=.RIGHT_FACE_RIGHT,.Practice=.RIGHT_FACE_UP,.Back=.MIDDLE_LEFT,.Hint=.LEFT_TRIGGER_1,.Reset=.LEFT_THUMB},
		dead_zone=0.24,jump_guide=true,aliases=true,
	}
}

ui_one_hand_settings :: proc(s:UI_Bindings) -> UI_Bindings {
	r:=s
	r.keys={.Left=.A,.Right=.D,.Jump=.W,.Action=.E,.Push=.LEFT_SHIFT,.Pause=.Q,.Confirm=.F,.Practice=.TAB,.Back=.X,.Hint=.B,.Reset=.R}
	r.aliases=false
	return r
}

ui_key_assignable :: proc(key:rl.KeyboardKey) -> bool {
	if key==.KEY_NULL || key==.ESCAPE || key==.F1 || key==.F2 || key==.F3 || key==.F4 || key==.F5 ||
	   key==.F6 || key==.F7 || key==.F8 || key==.K || key==.M || key==.G || key==.V || key==.N || key==.C || key==.F11 { return false }
	for k in rl.KeyboardKey { if k==key { return true } }
	return false
}

ui_bind_key :: proc(s:^UI_Bindings, action:UI_Action, key:rl.KeyboardKey) -> bool {
	if !ui_key_assignable(key) { return false }
	for i in UI_Action { if s.keys[i]==key { s.keys[i]=s.keys[action]; break } }
	s.keys[action]=key
	s.aliases=false
	return true
}

ui_bind_pad :: proc(s:^UI_Bindings, action:UI_Action, button:rl.GamepadButton) -> bool {
	if button==.UNKNOWN || button==.MIDDLE { return false }
	for i in UI_Action { if s.pad[i]==button { s.pad[i]=s.pad[action]; break } }
	s.pad[action]=button
	return true
}

ui_dead_zone :: proc(x, threshold:f32) -> f32 {
	d:=clamp(threshold,0.10,0.65)
	if abs(x)<=d { return 0 }
	magnitude:=clamp((abs(x)-d)/(1-d),0,1)
	return -magnitude if x<0 else magnitude
}

ui_settings_state: UI_Bindings
ui_settings_loaded: bool
ui_settings_open: bool
ui_settings_selected: int
ui_settings_capture: int  // 0 = none, 1 = keyboard, 2 = gamepad
ui_settings_pad_mode: bool

ui_settings :: proc() -> ^UI_Bindings {
	if !ui_settings_loaded {
		ui_settings_state=ui_default_settings()
		ui_settings_loaded=true
		dir:=rec_directory()
		defer delete(dir)
		_=ui_settings_load_from(dir,&ui_settings_state)
	}
	return &ui_settings_state
}

ui_reduce_motion :: proc() -> bool { return ui_settings().reduce_motion }
ui_high_contrast :: proc() -> bool { return ui_settings().contrast }
ui_large_hud :: proc() -> bool { return ui_settings().large_hud }

ui_key_held :: proc(s:^UI_Bindings, action:UI_Action, pad:i32, pressed:bool=false) -> bool {
	if pressed {
		if rl.IsKeyPressed(s.keys[action]) || (pad>=0 && rl.IsGamepadButtonPressed(pad,s.pad[action])) { return true }
	} else if rl.IsKeyDown(s.keys[action]) || (pad>=0 && rl.IsGamepadButtonDown(pad,s.pad[action])) { return true }
	if !s.aliases { return false }
	#partial switch action {
	case .Left: return rl.IsKeyPressed(.LEFT) if pressed else rl.IsKeyDown(.LEFT)
	case .Right: return rl.IsKeyPressed(.RIGHT) if pressed else rl.IsKeyDown(.RIGHT)
	case .Jump: return rl.IsKeyPressed(.W) if pressed else rl.IsKeyDown(.W)
	case .Push: return rl.IsKeyPressed(.RIGHT_SHIFT) if pressed else rl.IsKeyDown(.RIGHT_SHIFT)
	case: return false
	}
	return false
}

ui_controls :: proc(g:^Game, demo:bool) -> (Controls,UI_Buttons) {
	s:=ui_settings()
	pad:=ui_active_pad()
	left:=ui_key_held(s,.Left,pad)
	right:=ui_key_held(s,.Right,pad)
	axis:=f32(int(right)-int(left))
	if !left && !right && pad>=0 {
		v:=ui_dead_zone(rl.GetGamepadAxisMovement(pad,.LEFT_X),s.dead_zone)
		// The deterministic replay format stores only the movement direction.
		axis=f32(int(v>0)-int(v<0))
	}
	jump:=ui_key_held(s,.Jump,pad,true)
	enter:=ui_key_held(s,.Confirm,pad,true)
	reset:=ui_key_held(s,.Reset,pad,true)
	if pad>=0 && (ui_pad_link.edge_x!=0 || ui_pad_link.edge_y!=0) { ui_device_pad=true }
	for a in UI_Action {
		if pad>=0 && rl.IsGamepadButtonPressed(pad,s.pad[a]) { ui_device_pad=true }
		if ui_key_held(s,a,-1,true) { ui_device_pad=false; break }
	}
	return {
		axis=axis, jump=jump, held=ui_key_held(s,.Jump,pad),
		action=ui_key_held(s,.Action,pad,true), push=ui_key_held(s,.Push,pad),
	},{
		confirm=enter, skip=enter || jump, practice=ui_key_held(s,.Practice,pad,true),
		pause=ui_key_held(s,.Pause,pad,true), back=ui_key_held(s,.Back,pad,true),
		left=ui_key_held(s,.Left,pad,true) || ui_pad_link.edge_x<0, right=ui_key_held(s,.Right,pad,true) || ui_pad_link.edge_x>0,
		up=ui_pad_link.edge_y<0 || rl.IsKeyPressed(.UP) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_UP)),
		down=ui_pad_link.edge_y>0 || rl.IsKeyPressed(.DOWN) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_DOWN)),
		hint=ui_key_held(s,.Hint,pad,true), reset=reset,last=reset,
	}
}

ui_setting_names :: [?]string {"Stick dead zone","Reduced motion","Larger HUD","High contrast","Assist jump guide","One-hand preset","Language","Reset keyboard","Reset controller","Reset accessibility","Reset language"}
UI_SETTING_ROWS :: len(UI_Action)+len(ui_setting_names)
ui_settings_handle :: proc(g:^Game) -> bool {
	pad:=ui_active_pad()
	combo:=pad>=0 && rl.IsGamepadButtonDown(pad,.MIDDLE_RIGHT) && rl.IsGamepadButtonPressed(pad,.MIDDLE_LEFT)
	if rl.IsKeyPressed(.F1) || combo || (pad>=0 && rl.IsGamepadButtonPressed(pad,.MIDDLE)) {
		ui_settings_open=!ui_settings_open
		ui_settings_capture=0
		return true
	}
	if !ui_settings_open { return false }
	s:=ui_settings()
	before:=s^
	defer { if before!=s^ { ui_settings_publish() } }
	if ui_settings_capture>0 {
		i:=UI_Action(ui_settings_selected)
		if ui_settings_capture==1 && ui_bind_key(s,i,rl.GetKeyPressed()) { ui_settings_capture=0 }
		else if ui_settings_capture==2 && pad>=0 && ui_bind_pad(s,i,ui_pressed_pad_button(pad)) { ui_settings_capture=0 }
		return true
	}
	ui_settings_navigate(s,pad)
	return true
}

ui_settings_navigate :: proc(s:^UI_Bindings,pad:i32) {
	up:=ui_pad_link.edge_y<0 || rl.IsKeyPressed(.UP) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_UP))
	down:=ui_pad_link.edge_y>0 || rl.IsKeyPressed(.DOWN) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_DOWN))
	ui_settings_selected=clamp(ui_settings_selected+int(down)-int(up),0,UI_SETTING_ROWS-1)
	adjust:=int(ui_pad_link.edge_x>0 || rl.IsKeyPressed(.RIGHT) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_RIGHT)))-
		int(ui_pad_link.edge_x<0 || rl.IsKeyPressed(.LEFT) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_LEFT)))
	activate:=rl.IsKeyPressed(.ENTER) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.RIGHT_FACE_DOWN))
	i:=ui_settings_selected
	if i<len(UI_Action) {
		if adjust!=0 { ui_settings_pad_mode=!ui_settings_pad_mode }
		if activate {
			ui_settings_capture=2 if ui_settings_pad_mode && pad>=0 else 1
			for rl.GetKeyPressed()!=.KEY_NULL {}
		}
		return
	}
	if i==len(UI_Action) && adjust!=0 { s.dead_zone=clamp(s.dead_zone+f32(adjust)*0.05,0.10,0.65) }
	if !activate { return }
	switch i-len(UI_Action) {
	case 0: s.dead_zone=0.24
	case 1: s.reduce_motion=!s.reduce_motion
	case 2: s.large_hud=!s.large_hud
	case 3: s.contrast=!s.contrast
	case 4: s.jump_guide=!s.jump_guide
	case 5: s^=ui_one_hand_settings(s^)
	case 6: s.vietnamese=!s.vietnamese
	case 7: ui_reset_category(s,.Keyboard)
	case 8: ui_reset_category(s,.Controller)
	case 9: ui_reset_category(s,.Accessibility)
	case 10: ui_reset_category(s,.Language)
	}
}

ui_key_name :: proc(key:rl.KeyboardKey, buf:[]u8) -> string {
	if int(key)>=int(rl.KeyboardKey.A) && int(key)<=int(rl.KeyboardKey.Z) {
		buf[0]=u8(key)
		return string(buf[:1])
	}
	#partial switch key {
	case .SPACE:return "SPACE"
	case .ENTER:return "ENTER"
	case .TAB:return "TAB"
	case .LEFT_SHIFT,.RIGHT_SHIFT:return "SHIFT"
	case .LEFT_CONTROL,.RIGHT_CONTROL:return "CTRL"
	case .LEFT:return "LEFT"
	case .RIGHT:return "RIGHT"
	case .UP:return "UP"
	case .DOWN:return "DOWN"
	case .BACKSPACE:return "BACKSPACE"
	case: return fmt.bprintf(buf,"KEY %d",int(key))
	}
	return "-"
}

ui_pad_name :: proc(button:rl.GamepadButton) -> string {
	names:=[?]string{"-","D-UP","D-RIGHT","D-DOWN","D-LEFT","Y","B","A","X","LB","LT","RB","RT","SELECT","GUIDE","START","L3","R3"}
	return names[clamp(int(button),0,len(names)-1)]
}

ui_settings_draw :: proc(g:^Game) {
	if !ui_settings_open {
		if ui_pad_lost_time>0 {
			rw_card({443,137,394,34},GOLD,243)
			ui_copy("Controller disconnected. Keyboard ready.","Tay cầm đã ngắt. Có thể dùng bàn phím.",455,145,17,GOLD)
		}
		return
	}
	rl.DrawRectangle(0,0,W,H,alpha(INK,230))
	rw_card({156,36,968,647},TEAL)
	ui_label("SETTINGS","CÀI ĐẶT",182,58,4.0,LIGHT)
	ui_copy("Up / Down: select  |  Left / Right: adjust  |  Enter: change  |  F1: close","Lên / xuống: chọn | Trái / phải: chỉnh | Enter: đổi | F1: đóng",184,102,17,LIGHT)
	s:=ui_settings()
	for i in 0..<UI_SETTING_ROWS { ui_settings_row(s,i) }
	msg:="Saved automatically. F1 / GUIDE or hold START then SELECT to close."
	vi:="Tự lưu. F1 / GUIDE hoặc giữ START rồi bấm SELECT để đóng."
	if ui_settings_capture==1 { msg,vi="Press a keyboard key. A duplicate swaps assignments.","Bấm một phím. Nếu trùng, hai phím sẽ đổi chỗ." }
	if ui_settings_capture==2 { msg,vi="Press a gamepad button. A duplicate swaps assignments.","Bấm một nút tay cầm. Nếu trùng, hai nút sẽ đổi chỗ." }
	if ui_disk_warning { msg,vi="Could not save settings. Changes apply this session.","Không lưu được. Thay đổi chỉ áp dụng trong phiên này." }
	ui_copy(msg,vi,184,650,17,GOLD)
}

ui_settings_row :: proc(s:^UI_Bindings,i:int) {
	y:=f32(132+i*22)
	if i==ui_settings_selected { block(177,y-3,926,21,alpha(TEAL,37)) }
	c:=TEAL if i==ui_settings_selected else LIGHT
	buf:[36]u8
	if i<len(UI_Action) {
		names,vi:=UI_ACTIONS,UI_ACTIONS_VI
		a:=UI_Action(i)
		ui_copy(names[a],vi[a],190,i32(y),18,c)
		rw_text(ui_key_name(s.keys[a],buf[:]),613,i32(y),18,GOLD if !ui_settings_pad_mode else LIGHT)
		rw_text(ui_pad_name(s.pad[a]),853,i32(y),18,GOLD if ui_settings_pad_mode else LIGHT)
		return
	}
	j:=i-len(UI_Action)
	names,vi:=ui_setting_names,ui_setting_names_vi
	choice:="APPLY"
	switch j {
	case 0: choice=fmt.bprintf(buf[:],"%d %%",int(s.dead_zone*100+0.5))
	case 1: choice="ON" if s.reduce_motion else "OFF"
	case 2: choice="ON" if s.large_hud else "OFF"
	case 3: choice="ON" if s.contrast else "OFF"
	case 4: choice="ON" if s.jump_guide else "OFF"
	case 6: choice="TIẾNG VIỆT" if s.vietnamese else "ENGLISH"
	}
	ui_copy(names[j],vi[j],190,i32(y),18,c)
	local:=choice
	if choice=="ON" { local="BẬT" }
	else if choice=="OFF" { local="TẮT" }
	else if choice=="APPLY" { local="ÁP DỤNG" }
	ui_copy(choice,local,613,i32(y),18,GOLD)
}
