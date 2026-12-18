package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

RENDER_QUALITY_LINK :: Rect{900,500,228,39}
RENDER_QUALITY_ROW :: len(UI_Action)+23
FONT_SIZE_ROW :: len(UI_Action)+2
RENDER_QUALITY_CHIP :: Rect{756,213,137,45}
RENDER_QUALITY_AUTO :: Rect{756,277,437,37}
RENDER_QUALITY_APPLY :: Rect{756,362,211,48}
RENDER_QUALITY_CANCEL :: Rect{981,362,212,48}
RENDER_QUALITY_STATUS :: Rect{514,5,252,29}

Render_Quality_Focus :: enum {Scale,Adaptive,Apply,Cancel}
Render_Quality_Draft :: struct {
	open,return_settings,adaptive:bool,
	scale:u8,
	focus:Render_Quality_Focus,
}
render_quality_draft:Render_Quality_Draft

render_quality_open :: proc() {
	s:=ui_settings()
	render_quality_draft={open=true,return_settings=ui_settings_open,adaptive=s.render_adaptive,scale=ui_safe_render_scale(s.render_scale)}
	ui_settings_open=false
	world_scale_preview=render_quality_draft.scale
}

render_quality_end :: proc(apply:bool) {
	if !render_quality_draft.open { return }
	d:=render_quality_draft
	render_quality_draft={}
	world_scale_preview=0
	ui_settings_open=d.return_settings
	if apply {
		s:=ui_settings()
		if d.scale!=s.render_scale || d.adaptive!=s.render_adaptive {
			s.render_scale,s.render_adaptive=d.scale,d.adaptive
			ui_settings_publish()
		}
	}
}

render_quality_index :: proc(s:u8) -> int { return int((ui_safe_render_scale(s)-50)/25) }
render_quality_percent :: proc(i:int) -> u8 { return u8(50+25*clamp(i,0,2)) }
render_quality_chip :: proc(i:int) -> Rect {
	r:=RENDER_QUALITY_CHIP
	r.x+=f32(clamp(i,0,2)*150)
	return r
}
render_quality_choose :: proc(i:int) {
	render_quality_draft.focus=.Scale
	render_quality_draft.scale=render_quality_percent(i)
	world_scale_preview=render_quality_draft.scale
}

// Reuse the same navigation for physical/rebound arrows and the controller
// edges. No input reaches the room while a comparison is open.
render_quality_step :: proc(x,y:int,confirm,cancel:bool) {
	if !render_quality_draft.open { return }
	if cancel { render_quality_end(false); return }
	d:=&render_quality_draft
	d.focus=Render_Quality_Focus(clamp(int(d.focus)+clamp(y,-1,1),0,3))
	if x!=0 {
		switch d.focus {
		case .Scale: render_quality_choose(render_quality_index(d.scale)+clamp(x,-1,1))
		case .Adaptive: d.adaptive=x>0
		case .Apply,.Cancel: d.focus=.Apply if x<0 else .Cancel
		}
	}
	if !confirm { return }
	switch d.focus {
	case .Scale: d.focus=.Apply
	case .Adaptive: d.adaptive=!d.adaptive
	case .Apply: render_quality_end(true)
	case .Cancel: render_quality_end(false)
	}
}

render_quality_click :: proc(p:Vec) {
	for i in 0..<3 {
		if perf_inside(p,render_quality_chip(i)) { render_quality_choose(i); return }
	}
	if perf_inside(p,RENDER_QUALITY_AUTO) {
		render_quality_draft.focus=.Adaptive
		render_quality_draft.adaptive=!render_quality_draft.adaptive
		return
	}
	if perf_inside(p,RENDER_QUALITY_CANCEL) { render_quality_end(false); return }
	if perf_inside(p,RENDER_QUALITY_APPLY) { render_quality_end(true) }
}

render_quality_control :: proc() -> bool {
	if !render_quality_draft.open { return false }
	pad:=ui_active_pad()
	s:=ui_settings()
	left:=rl.IsKeyPressed(.LEFT) || ui_pad_link.edge_x<0 || ui_key_held(s,.Left,pad,true) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_LEFT))
	right:=rl.IsKeyPressed(.RIGHT) || ui_pad_link.edge_x>0 || ui_key_held(s,.Right,pad,true) || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_RIGHT))
	up:=rl.IsKeyPressed(.UP) || ui_pad_link.edge_y<0 || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_UP))
	down:=rl.IsKeyPressed(.DOWN) || ui_pad_link.edge_y>0 || (pad>=0 && rl.IsGamepadButtonPressed(pad,.LEFT_FACE_DOWN))
	confirm:=rl.IsKeyPressed(.ENTER) || ui_key_held(s,.Confirm,pad,true)
	combo:=pad>=0 && rl.IsGamepadButtonDown(pad,.MIDDLE_RIGHT) && rl.IsGamepadButtonPressed(pad,.MIDDLE_LEFT)
	cancel:=rl.IsKeyPressed(.F1) || rl.IsKeyPressed(.BACKSPACE) || ui_key_held(s,.Back,pad,true) ||
		combo || (pad>=0 && rl.IsGamepadButtonPressed(pad,.MIDDLE))
	render_quality_step(int(right)-int(left),int(down)-int(up),confirm,cancel)
	if render_quality_draft.open && rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		if ok { render_quality_click(p) }
	}
	return true
}

render_quality_setting_hit :: proc(p:Vec,first:int) -> bool {
	if perf_inside(p,RENDER_QUALITY_LINK) {
		ui_settings_selected=RENDER_QUALITY_ROW
		render_quality_open()
		return true
	}
	items:=[2]int{FONT_SIZE_ROW,RENDER_QUALITY_ROW}
	for item in items {
		row:=item-first
		if row<0 || row>=UI_SETTINGS_VISIBLE_ROWS { continue }
		if !perf_inside(p,{177,f32(129+row*22),675,22}) { continue }
		ui_settings_selected=item
		if item==RENDER_QUALITY_ROW { render_quality_open() }
		else { ui_settings().large_hud=!ui_settings().large_hud }
		return true
	}
	return false
}

render_quality_link :: proc() {
	r:=RENDER_QUALITY_LINK
	rw_card(r,TEAL,250)
	ui.Draw_Setting_Icon(.World,{r.x+19,r.y+r.height/2},9,LIGHT)
	ui_copy_fit("World quality","Chất lượng cảnh",i32(r.x+38),i32(r.y+6),19,LIGHT,183)
}

render_quality_label :: proc(buf:[]u8,scale:u8) -> string {
	return fmt.bprintf(buf,"%s %d%%",ui_words("World scale","Tỷ lệ cảnh"),scale)
}

render_quality_button :: proc(r:Rect,en,vi:string,kind:ui.Action_Icon,focused:bool) {
	c:=LIGHT if ui_high_contrast() else TEAL
	rw_card(r,c,247)
	if focused { ui_card_focus(r) }
	ui.Draw_Icon(kind,{r.x+26,r.y+23},9,c)
	ui_copy_fit(en,vi,i32(r.x+48),i32(r.y+10),22,LIGHT,i32(r.width)-65)
}

draw_render_scale_preview :: proc() -> bool {
	d:=render_quality_draft
	if !d.open { return false }
	rw_card({736,131,476,351},LIGHT,251)
	ui.Draw_Setting_Icon(.World,{770,160},12,LIGHT)
	ui_label("WORLD QUALITY","CHẤT LƯỢNG CẢNH",797,148,2.35,LIGHT)
	ui_copy_fit("Same frozen scene. Text stays sharp.","Cùng một cảnh đứng yên. Chữ vẫn sắc nét.",756,180,19,LIGHT,436)
	for i in 0..<3 {
		r:=render_quality_chip(i)
		picked:=render_quality_index(d.scale)==i
		c:=LIGHT if picked || ui_high_contrast() else TEAL
		rw_card(r,c,245)
		if picked && d.focus==.Scale { ui_card_focus(r) }
		if picked { block(r.x+35,r.y+35,r.width-70,3,c) }
		b:[16]u8
		label:=fmt.bprintf(b[:],"%d%%",render_quality_percent(i))
		ui_face_center(label,label,r.x+r.width/2,r.y+9,1.75,c)
	}
	c:=LIGHT if ui_high_contrast() else TEAL
	rw_card(RENDER_QUALITY_AUTO,c,248)
	if d.focus==.Adaptive { ui_card_focus(RENDER_QUALITY_AUTO) }
	r:=RENDER_QUALITY_AUTO
	rl.DrawRectangleLinesEx({r.x+20,r.y+10,17,17},2.15,c)
	if d.adaptive {
		line(r.x+22,r.y+18,r.x+27,r.y+23,2.45,LIGHT)
		line(r.x+27,r.y+23,r.x+34,r.y+13,2.45,LIGHT)
	}
	ui_copy("Adapt in play (when available)","Tự điều chỉnh khi chơi (nếu hỗ trợ)",i32(r.x+48),i32(r.y+6),19,LIGHT)
	a,b:[96]u8
	value:=render_quality_label(a[:],world_scale_actual())
	if world_scale_actual()!=d.scale {
		ui.Draw_Icon(.Warning,{767,333},8,GOLD)
		text:=fmt.bprintf(b[:],"%s · %s",value,ui_words("Fallback","Dự phòng"))
		ui_copy_fit(text,text,786,320,18,GOLD,400)
	} else { ui_copy(value,value,759,320,18,c) }
	render_quality_button(RENDER_QUALITY_APPLY,"Apply","Áp dụng",.Save,d.focus==.Apply)
	render_quality_button(RENDER_QUALITY_CANCEL,"Cancel","Hủy",.Back,d.focus==.Cancel)
	key,back:[24]u8
	msg:=fmt.bprintf(b[:],"%s: %s  |  %s: %s",ui_input_label(.Confirm,key[:]),ui_words("Choose","Chọn"),
		ui_input_label(.Back,back[:]),ui_words("Cancel","Hủy"))
	ui_copy_fit(msg,msg,757,429,18,LIGHT,436)
	return true
}

draw_render_scale_hud :: proc(g:^Game,demo:bool) {
	if demo || (g.mode!=.Play && g.mode!=.Rewinding) || ui_settings_open || render_quality_draft.open ||
	   editor_open || profile_help_open || journey_view.open || ui_restart_modal.open || perf_preview.choice!=.Off { return }
	s:=ui_settings()
	scale:=world_scale_actual()
	if !s.render_adaptive && ui_safe_render_scale(s.render_scale)==100 && scale==100 { return }
	r:=RENDER_QUALITY_STATUS
	c:=TEAL if !ui_high_contrast() else LIGHT
	a,b:[96]u8
	value:=render_quality_label(a[:],scale)
	text:=value
	// A requested adaptive policy is not evidence that any GPU time is known.
	if world_scale_limited() {
		text=fmt.bprintf(b[:],"%s · %s",value,ui_words("Fallback","Dự phòng"))
	} else if s.render_adaptive && world_scale_measure_ready() {
		text=fmt.bprintf(b[:],"%s · %s",value,ui_words("Auto","Tự động"))
	} else if s.render_adaptive {
		text=fmt.bprintf(b[:],"%s · %s",value,ui_words("Fixed","Cố định"))
	}
	rw_card(r,c,246)
	ui.Draw_Setting_Icon(.World,{r.x+18,r.y+15},7,c)
	ui_copy_fit(text,text,i32(r.x+35),i32(r.y+2),19 if ui_large_hud() else 17,LIGHT,i32(r.width-45))
}
