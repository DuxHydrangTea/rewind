package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

UI_Action :: enum {Left, Right, Jump, Action, Push, Pause, Confirm, Practice, Back, Hint, Reset}
UI_Bindings :: struct {
	keys: [UI_Action]rl.KeyboardKey,
	pad: [UI_Action]rl.GamepadButton,
	dead_zone: f32,
	quality:Perf_Quality,
	master_volume,menu_volume,game_volume:u8,
	compact_hud,no_flashes:bool,
	render_scale:u8,
	render_adaptive:bool,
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
		dead_zone=0.24,quality=perf_default_quality(),render_scale=100,jump_guide=true,aliases=true,vietnamese=true,master_volume=100,menu_volume=100,game_volume=100,
	}
}

ui_one_hand_settings :: proc(s:UI_Bindings) -> UI_Bindings {
	r:=s
	r.keys={.Left=.A,.Right=.D,.Jump=.W,.Action=.E,.Push=.LEFT_SHIFT,.Pause=.Q,.Confirm=.F,.Practice=.TAB,.Back=.X,.Hint=.B,.Reset=.R}
	r.aliases=false
	return r
}

ui_key_legacy :: proc(key:rl.KeyboardKey) -> bool {
	if key==.KEY_NULL || key==.ESCAPE || key==.F1 || key==.F2 || key==.F3 || key==.F4 || key==.F5 ||
	   key==.F6 || key==.F7 || key==.F8 || key==.K || key==.M || key==.G || key==.V || key==.N || key==.C || key==.F11 { return false }
	for k in rl.KeyboardKey { if k==key { return true } }
	return false
}

ui_key_assignable :: proc(key:rl.KeyboardKey) -> bool { return key!=.F9 && key!=.F10 && key!=.F12 && ui_key_legacy(key) }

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
ui_compact_hud :: proc() -> bool { return ui_settings().compact_hud }
ui_flash_enabled :: proc() -> bool { return !ui_settings().no_flashes }

ui_key_held :: proc(s:^UI_Bindings, action:UI_Action, pad:i32, pressed:bool=false) -> bool {
	if pressed {
		if rl.IsKeyPressed(s.keys[action]) || (pad>=0 && rl.IsGamepadButtonPressed(pad,s.pad[action])) { return true }
	} else if rl.IsKeyDown(s.keys[action]) || (pad>=0 && rl.IsGamepadButtonDown(pad,s.pad[action])) { return true }
	if !s.aliases { return false }
	key:=ui_alias_key(action)
	return key!=.KEY_NULL && (rl.IsKeyPressed(key) if pressed else rl.IsKeyDown(key))
}

ui_alias_key :: proc(action:UI_Action) -> rl.KeyboardKey {
	#partial switch action {
	case .Left: return .LEFT
	case .Right: return .RIGHT
	case .Jump: return .W
	case .Push: return .RIGHT_SHIFT
	}
	return .KEY_NULL
}

ui_net_runner_axis :: proc(left,right:bool) -> int { return int(right)-int(left) }

ui_controls :: proc(g:^Game, demo:bool) -> (Controls,UI_Buttons) {
	s:=ui_settings()
	pad:=ui_active_pad()
	left:=ui_key_held(s,.Left,pad)
	right:=ui_key_held(s,.Right,pad)
	axis:=f32(ui_net_runner_axis(left,right))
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

ui_setting_names :: [?]string {"Stick dead zone","Reduced motion","HUD font size","High contrast","Assist jump guide","One-hand preset","Language","Reset keyboard","Reset controller","Reset accessibility","Reset language","Compact HUD","Disable flashes","Master volume","UI volume","Game SFX volume","Reset audio","Frame-time chart","Compare low / full","Window FPS cap","Particle density","Background parallax","Export local frame report","World quality"}
UI_SETTING_ROWS :: len(UI_Action)+len(ui_setting_names)
UI_SETTINGS_VISIBLE_ROWS :: 21
UI_LANGUAGE_ROW :: len(UI_Action)+6
ui_settings_first_row :: proc() -> int {
	return clamp(ui_settings_selected-11,0,max(0,UI_SETTING_ROWS-UI_SETTINGS_VISIBLE_ROWS))
}
ui_language_click :: proc(p:Vec,first:int)->int {
	row:=UI_LANGUAGE_ROW-first
	if row<0 || row>=UI_SETTINGS_VISIBLE_ROWS { return -1 }
	y:=f32(132+row*22)
	if p.y<y-3 || p.y>=y+19 || p.x<609 || p.x>=818 { return -1 }
	return 0 if p.x<716 else 1
}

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
	defer {
		if before!=s^ {
			if before.quality.cap!=s.quality.cap { perf_apply_cap() }
			ui_sound_apply_mix(); ui_sound_click(); ui_settings_publish()
		}
	}
	if ui_settings_capture>0 {
		i:=UI_Action(ui_settings_selected)
		if ui_settings_capture==1 && ui_bind_key(s,i,rl.GetKeyPressed()) { ui_settings_capture=0 }
		else if ui_settings_capture==2 && pad>=0 && ui_bind_pad(s,i,ui_pressed_pad_button(pad)) { ui_settings_capture=0 }
		return true
	}
	if rl.IsMouseButtonPressed(.LEFT) {
		pointer,ok:=ui_pointer()
		if ok {
			first:=ui_settings_first_row()
			if render_quality_setting_hit(pointer,first) { return true }
			choice:=ui_language_click(pointer,first)
			if choice>=0 { s.vietnamese=choice==0; ui_settings_selected=UI_LANGUAGE_ROW; return true }
		}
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
	activate:=rl.IsKeyPressed(.ENTER) || ui_key_held(s,.Confirm,pad,true) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.RIGHT_FACE_DOWN))
	i:=ui_settings_selected
	if i<len(UI_Action) {
		if adjust!=0 { ui_settings_pad_mode=!ui_settings_pad_mode }
		if activate {
			ui_settings_capture=2 if ui_settings_pad_mode && pad>=0 else 1
			for rl.GetKeyPressed()!=.KEY_NULL {}
		}
		return
	}
	j:=i-len(UI_Action)
	if j==6 {
		if adjust!=0 { s.vietnamese=adjust<0 }
		else if activate { s.vietnamese=!s.vietnamese }
		return
	}
	if j==0 && adjust!=0 { s.dead_zone=clamp(s.dead_zone+f32(adjust)*0.05,0.10,0.65) }
	if adjust!=0 {
		switch j {
		case 13: s.master_volume=ui_volume_adjust(s.master_volume,adjust)
		case 14: s.menu_volume=ui_volume_adjust(s.menu_volume,adjust)
		case 15: s.game_volume=ui_volume_adjust(s.game_volume,adjust)
		case 19: s.quality.cap=perf_cap_delta(s.quality.cap,adjust)
		case 20: s.quality.particles=u8(clamp(int(s.quality.particles)+adjust*25,0,100))
		}
	}
	if !activate { return }
	switch i-len(UI_Action) {
	case 0: s.dead_zone=0.24
	case 1: s.reduce_motion=!s.reduce_motion
	case 2: s.large_hud=!s.large_hud
	case 3: s.contrast=!s.contrast
	case 4: s.jump_guide=!s.jump_guide
	case 5: s^=ui_one_hand_settings(s^)
	case 7: ui_reset_category(s,.Keyboard)
	case 8: ui_reset_category(s,.Controller)
	case 9: ui_reset_category(s,.Accessibility)
	case 10: ui_reset_category(s,.Language)
	case 11: s.compact_hud=!s.compact_hud
	case 12: s.no_flashes=!s.no_flashes
	case 13: s.master_volume=100
	case 14: s.menu_volume=100
	case 15: s.game_volume=100
	case 16: ui_reset_category(s,.Audio)
	case 17: perf_toggle_chart()
	case 18: perf_preview_start()
	case 19: s.quality.cap=60
	case 20: s.quality.particles=100
	case 21: s.quality.parallax=!s.quality.parallax
	case 22: perf_export_request()
	case 23: render_quality_open()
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
	rw_card({103,36,1074,647},TEAL)
	ui_label("SETTINGS","CÀI ĐẶT",182,58,4.0,LIGHT)
	ui_copy("Up / Down: select  |  Left / Right: adjust  |  Enter: change  |  F1: close","Lên / xuống: chọn | Trái / phải: chỉnh | Enter: đổi | F1: đóng",184,102,17,LIGHT)
	s:=ui_settings()
	first:=ui_settings_first_row()
	for i in first..<min(first+UI_SETTINGS_VISIBLE_ROWS,UI_SETTING_ROWS) { ui_settings_row(s,i,i-first) }
	ui_settings_sample(s)
	msg:="Saved automatically. F1 / GUIDE or hold START then SELECT to close."
	vi:="Tự lưu. F1 / GUIDE hoặc giữ START rồi bấm SELECT để đóng."
	if ui_settings_capture==1 { msg,vi="Press a keyboard key. A duplicate swaps assignments.","Bấm một phím. Nếu trùng, hai phím sẽ đổi chỗ." }
	if ui_settings_capture==2 { msg,vi="Press a gamepad button. A duplicate swaps assignments.","Bấm một nút tay cầm. Nếu trùng, hai nút sẽ đổi chỗ." }
	if ui_disk_warning { msg,vi="Could not save settings. Changes apply this session.","Không lưu được. Thay đổi chỉ áp dụng trong phiên này." }
	pen,pvi:=perf_report_status()
	if pen!="" { msg,vi=pen,pvi }
	ui_copy(msg,vi,184,650,17,GOLD)
	if perf_file_count>0 { rw_text(string(perf_file[:perf_file_count]),470,650,17,LIGHT) }
}

ui_settings_row :: proc(s:^UI_Bindings,i,row:int) {
	y:=f32(132+row*22)
	if i==ui_settings_selected { block(177,y-3,675,21,alpha(TEAL,37)) }
	c:=TEAL if i==ui_settings_selected else LIGHT
	buf:[36]u8
	if i<len(UI_Action) {
		names,vi:=UI_ACTIONS,UI_ACTIONS_VI
		a:=UI_Action(i)
		ui_copy(names[a],vi[a],190,i32(y),18,c)
		rw_text(ui_key_name(s.keys[a],buf[:]),613,i32(y),18,GOLD if !ui_settings_pad_mode else LIGHT)
		rw_text(ui_pad_name(s.pad[a]),738,i32(y),18,GOLD if ui_settings_pad_mode else LIGHT)
		return
	}
	j:=i-len(UI_Action)
	names,vi:=ui_setting_names,ui_setting_names_vi
	choice:="APPLY"
	switch j {
	case 0: choice=fmt.bprintf(buf[:],"%d %%",int(s.dead_zone*100+0.5))
	case 1: choice="ON" if s.reduce_motion else "OFF"
	case 2: choice="LARGE" if s.large_hud else "STANDARD"
	case 3: choice="ON" if s.contrast else "OFF"
	case 4: choice="ON" if s.jump_guide else "OFF"
	case 11: choice="ON" if s.compact_hud else "OFF"
	case 12: choice="ON" if s.no_flashes else "OFF"
	case 13: choice=fmt.bprintf(buf[:],"%d %%",s.master_volume)
	case 14: choice=fmt.bprintf(buf[:],"%d %%",s.menu_volume)
	case 15: choice=fmt.bprintf(buf[:],"%d %%",s.game_volume)
	case 17: choice="ON" if perf_chart else "OFF"
	case 18: choice="OPEN"
	case 19: choice=fmt.bprintf(buf[:],"%d FPS",s.quality.cap)
	case 20: choice=fmt.bprintf(buf[:],"%d %%",s.quality.particles)
	case 21: choice="ON" if s.quality.parallax else "OFF"
	case 22: choice="SAVE LOCAL"
	case 23: choice=fmt.bprintf(buf[:],"%d%% / %s",ui_safe_render_scale(s.render_scale),ui_words("OPEN","MỞ"))
	}
	label_x:=i32(190)
	if j==2 || j==23 {
		ui.Draw_Setting_Icon(.Text if j==2 else .World,{201,y+11},8,LIGHT)
		label_x=219
	}
	ui_copy(names[j],vi[j],label_x,i32(y),18,c)
	if j==6 {
		for k in 0..<2 {
			x:=f32(613+k*108)
			selected:=s.vietnamese==(k==0)
			tint:=GOLD if selected else TEAL
			if selected { rw_brackets({x-4,y-3,101,22},tint) }
			word:="Tiếng Việt" if k==0 else "English"
			ui_copy_fit(word,word,i32(x),i32(y),17, tint,94)
		}
		return
	}
	local:=choice
	if choice=="ON" { local="BẬT" }
	else if choice=="OFF" { local="TẮT" }
	else if choice=="APPLY" { local="ÁP DỤNG" }
	else if choice=="OPEN" { local="MỞ" }
	else if choice=="SAVE LOCAL" { local="LƯU CỤC BỘ" }
	else if choice=="LARGE" { local="LỚN" }
	else if choice=="STANDARD" { local="CHUẨN" }
	ui_copy(choice,local,613,i32(y),18,GOLD)
}

ui_volume_adjust :: proc(v:u8,delta:int) -> u8 { return u8(clamp(int(v)+clamp(delta,-1,1)*5,0,100)) }

ui_settings_sample :: proc(s:^UI_Bindings) {
	rw_card({881,134,268,421},GOLD,246)
	ui_copy("Live sample","Xem thử ngay",900,159,20,GOLD)
	ui_copy("Text and surfaces","Chữ và bề mặt",900,192,17,LIGHT)
	sz:=i32(25) if s.large_hud else 16
	ui_copy("LIVES 05","MẠNG 05",901,224,sz,LIGHT)
	ui_copy("ECHOES 02 / 12","BÓNG 02 / 12",901,261,sz,TEAL)
	ui_preview_surfaces({907,338},{1056,338},s.contrast)
	ui_copy("Echo","Bóng",903,366,16,TEAL)
	ui_copy("Trap","Bẫy",1050,366,16,HOT)
	ui_copy("Compact HUD","HUD gọn",901,426,18,LIGHT)
	ui_copy("ON" if s.compact_hud else "OFF","BẬT" if s.compact_hud else "TẮT",1049,426,18,GOLD)
	ui_copy("Flashes","Chớp sáng",901,460,18,LIGHT)
	ui_copy("OFF" if s.no_flashes else "ON","TẮT" if s.no_flashes else "BẬT",1049,460,18,GOLD)
	render_quality_link()
}
