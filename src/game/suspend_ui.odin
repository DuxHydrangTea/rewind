package game

import "core:fmt"
import rl "vendor:raylib"

Suspend_UI_View :: struct {
	status:Suspend_Status,
	meta:Suspend_Meta,
	previous,eligible,autosave,confirm_fresh:bool,
	notice,legacy_build:string,
}
Suspend_UI_Action :: enum {None,Save_Exit,Continue,Toggle_Auto,Fresh,Cancel,Discard}
Suspend_UI_Phase :: enum {Closed,Problem,Fresh_Confirm,Discard_Confirm}
Suspend_UI_Control :: struct {phase:Suspend_UI_Phase,yes,external_seen:bool,discard_mode:Difficulty}

suspend_ui_control:Suspend_UI_Control
SUSPEND_HUB_BOX :: Rect{76,224,636,80}
SUSPEND_DISCARD_LINK :: Rect{579,270,123,28}
SUSPEND_SAVE_BOX :: Rect{48,166,199,36}
SUSPEND_AUTO_BOX :: Rect{258,166,203,36}
SUSPEND_KEEP_BOX :: Rect{309,429,302,56}
SUSPEND_FRESH_BOX :: Rect{667,429,302,56}

suspend_ui_modal_open :: proc() -> bool { return suspend_ui_control.phase!=.Closed }

suspend_ui_focus_lost :: proc() {
	// No keyboard repeat, held trigger or lost focus may leave the
	// deliberate new-run decision armed after the window returns.
	if suspend_ui_control.phase==.Fresh_Confirm { suspend_ui_control.phase=.Problem }
	else if suspend_ui_control.phase==.Discard_Confirm { suspend_ui_control.phase=.Closed }
	suspend_ui_control.yes=false
}

suspend_ui_kind :: proc(v:Suspend_UI_View) -> Suspend_Status {
	if v.status!=.Ready { return v.status }
	if v.meta.stage<0 || v.meta.stage>=ROOM_COUNT || v.meta.lives<1 ||
	   int(v.meta.difficulty)<int(Difficulty.Standard) || int(v.meta.difficulty)>int(Difficulty.Hard) ||
	   v.meta.lives>life_limit(v.meta.difficulty) { return .Corrupt }
	return .Ready
}

suspend_ui_step :: proc(s:^Suspend_UI_Control,status:Suspend_Status,open,confirm,back:bool,
                        nav,click:int,external:bool=false,discard:bool=false,difficulty:Difficulty=.Standard) -> Suspend_UI_Action {
	if !external { s.external_seen=false }
	if external && !s.external_seen && s.phase==.Closed {
		s.external_seen=true
		s.phase,s.yes=.Fresh_Confirm,false
		return .None
	}
	if s.phase==.Closed {
		if discard && status==.Ready {
			s.phase,s.yes,s.discard_mode=.Discard_Confirm,false,difficulty
			return .None
		}
		if !open || status==.None { return .None }
		if status==.Ready { return .Continue }
		s.phase,s.yes=.Problem,false
		return .None
	}
	if back || (s.phase==.Discard_Confirm && (difficulty!=s.discard_mode || status!=.Ready)) {
		s.phase,s.yes=.Closed,false
		return .Cancel
	}
	if click>=0 { s.yes=click==1 }
	else if nav!=0 { s.yes=nav>0 }
	if !confirm && click<0 { return .None }
	if !s.yes { s.phase=.Closed; return .Cancel }
	if s.phase==.Problem {
		s.phase,s.yes=.Fresh_Confirm,false
		return .None
	}
	decision:=.Discard if s.phase==.Discard_Confirm else Suspend_UI_Action.Fresh
	s.phase,s.yes=.Closed,false
	return decision
}

suspend_save_requested :: proc(eligible,hotkey,clicked,bound_pad:bool) -> bool {
	return eligible && (hotkey || clicked || bound_pad)
}

suspend_ui_input :: proc(g:^Game,buttons:UI_Buttons,v:Suspend_UI_View) -> Suspend_UI_Action {
	if g.mode!=.Menu && g.mode!=.Pause {
		suspend_ui_control={}
		return .None
	}
	if !rl.IsWindowFocused() { suspend_ui_focus_lost(); return .None }
	p,ok:=ui_pointer()
	clicked:=ok && rl.IsMouseButtonPressed(.LEFT)
	if g.mode==.Pause {
		if !suspend_campaign(g) { return .None }
		if (rl.IsKeyPressed(.F8) && !cable_shortcut()) || (clicked && rl.CheckCollisionPointRec(p,SUSPEND_AUTO_BOX)) { return .Toggle_Auto }
		pad_save:=buttons.practice && ui_device_pad && ui_active_pad()>=0
		if suspend_save_requested(v.eligible,rl.IsKeyPressed(.F10) && !trace_or_echo_links_shortcut(),clicked && rl.CheckCollisionPointRec(p,SUSPEND_SAVE_BOX),pad_save) { return .Save_Exit }
		return .None
	}
	status:=suspend_ui_kind(v)
	click:=-1
	if suspend_ui_modal_open() && clicked {
		if rl.CheckCollisionPointRec(p,SUSPEND_KEEP_BOX) { click=0 }
		else if rl.CheckCollisionPointRec(p,SUSPEND_FRESH_BOX) { click=1 }
	}
	discard_click:=status==.Ready && clicked && rl.CheckCollisionPointRec(p,SUSPEND_DISCARD_LINK)
	open:=(rl.IsKeyPressed(.F10) && !trace_or_echo_links_shortcut()) || buttons.pause || (clicked && !discard_click && rl.CheckCollisionPointRec(p,SUSPEND_HUB_BOX))
	delta:=int(buttons.right || buttons.down)-int(buttons.left || buttons.up)
	discard:=(rl.IsKeyPressed(.F9) && !lien_khu_shortcut()) || discard_click
	return suspend_ui_step(&suspend_ui_control,status,open,buttons.confirm,buttons.back,delta,click,v.confirm_fresh,discard,g.difficulty)
}

suspend_state_copy :: proc(status:Suspend_Status) -> (string,string) {
	switch status {
	case .None: return "No saved run","Chưa có lượt lưu"
	case .Ready: return "Continue","Tiếp tục"
	case .Mismatch: return "Saved run does not match this build.","Lượt lưu không khớp bản game này."
	case .Corrupt: return "The saved run could not be verified.","Không xác minh được lượt lưu."
	case .Unavailable: return "The saved run could not be opened.","Không mở được lượt lưu."
	}
	return "Saved run unavailable","Không mở được lượt lưu"
}

suspend_gate_key :: proc(key:UI_Action,b:[]u8) -> string {
	return ui_input_label(key,b)
}

draw_suspend_hub :: proc(v:Suspend_UI_View) {
	status:=suspend_ui_kind(v)
	if status==.None { return }
	r:=SUSPEND_HUB_BOX
	ready:=status==.Ready
	c:=TEAL if ready else GOLD
	// Cover just the old Hub question while a save is offered; with no
	// candidate, the original campaign menu is left exactly as before.
	block(74,221,643,86,INK)
	rw_card(r,c,255)
	if ready {
		ui_action_icon(.Continue,{99,250},9,c)
		ui_label("Continue","Tiếp tục",118,240,2.55,c)
		ui_resume_thumbnail({487,238,79,52},c)
		if v.previous { profile_help_copy("Verified backup","Bản sao đã kiểm",321,240,16,18,LIGHT,231) }
		n,e:=ROOMS,JOURNEY_CAMPAIGN_VI
		ix:=v.meta.stage
		// The verified room number is the stable identifier even in a
		// translated UI; display the actual stored difficulty and lives.
		buf:[154]u8
		s:=fmt.bprintf(buf[:],"%s %d / %s / %s %d %s",ui_words("Room","Màn"),ix+1,ui_words(n[ix],e[ix]),
			ui_words(rw_difficulty(v.meta.difficulty),ui_difficulty_vi(v.meta.difficulty)),
			v.meta.lives,ui_words("lives","mạng"))
		profile_help_copy(s,s,99,274,18,20,LIGHT,375)
	} else {
		ui_action_icon(.Warning,{99,249},9,c)
		ui_label("Saved run","Lượt đã lưu",118,240,2.5,c)
		a,b:=suspend_state_copy(status)
		profile_help_copy(a,b,99,274,18,20,LIGHT,476)
	}
	key:[32]u8
	code:=suspend_gate_key(.Pause,key[:]) if ui_device_pad else "F10"
	rw_key(code,583,237,112,c)
	if ready {
		profile_help_copy("F9 / Discard","F9 / Xóa lưu",588,275,15,16,LIGHT,106)
	} else { profile_help_copy("Review","Xem",597,276,15,16,LIGHT,95) }
}

draw_suspend_pause :: proc(v:Suspend_UI_View) {
	rw_card({36,123,437,95},TEAL,251)
	ui_label("CAMPAIGN / SUSPEND","CHIẾN DỊCH / TẠM LƯU",49,139,1.45,TEAL)
	c:=GOLD if v.eligible else SLATE
	rw_card(SUSPEND_SAVE_BOX,c,253)
	rw_card(SUSPEND_AUTO_BOX,TEAL,253)
	key:[32]u8
	cap:[80]u8
	save_key:=suspend_gate_key(.Practice,key[:]) if ui_device_pad else "F10"
	save_text:=fmt.bprintf(cap[:],"%s / %s",save_key,ui_words("Save & Exit","Lưu và thoát"))
	ui_action_icon(.Save,{63,185},7,LIGHT)
	profile_help_copy(save_text,save_text,77,174,17,19,LIGHT,160)
	profile_help_copy("F8 / Auto on" if v.autosave else "F8 / Auto off",
		"F8 / Tự lưu bật" if v.autosave else "F8 / Tự lưu tắt",267,176,16,18,LIGHT,183)
	if v.notice!="" {
		n:=v.notice
		vi:=n
		if n=="Save could not be written; still paused." { vi="Không ghi được bản lưu. Game vẫn đang tạm dừng." }
		profile_help_copy(n,vi,48,227,17,19,TEAL,489)
	} else if !v.eligible {
		profile_help_copy("No resumable run at this point.","Chưa thể lưu để tiếp tục từ đây.",48,227,17,19,LIGHT,433)
	}
}

draw_suspend_issue :: proc(v:Suspend_UI_View) {
	fresh:=suspend_ui_control.phase==.Fresh_Confirm
	discard:=suspend_ui_control.phase==.Discard_Confirm
	block(0,0,W,H,alpha(INK,235))
	rw_card({241,127,798,430},GOLD)
	if discard {
		ui_label("DISCARD THIS SAVED RUN?","XÓA LƯỢT ĐÃ LƯU?",309,171,3.15,GOLD)
		mode:=suspend_ui_control.discard_mode
		en,vi:[108]u8
		a:=fmt.bprintf(en[:],"Difficulty: %s",rw_difficulty(mode))
		b:=fmt.bprintf(vi[:],"Độ khó: %s",ui_difficulty_vi(mode))
		profile_help_copy(a,b,309,245,22,24,LIGHT,680)
		profile_help_copy("Removes latest, previous and automatic saves for this difficulty.",
			"Xóa bản mới nhất, bản trước và bản tự lưu của độ khó này.",309,287,20,22,LIGHT,680)
		profile_help_copy("Personal bests and other difficulties stay untouched.",
			"Kỷ lục và các độ khó khác không thay đổi.",309,317,20,22,LIGHT,680)
	} else if fresh {
		ui_label("START A NEW RUN?","BẮT ĐẦU LƯỢT MỚI?",309,171,3.4,GOLD)
		profile_help_copy("Start at the first room with fresh lives.","Bắt đầu từ màn đầu với số mạng mới.",309,245,22,25,LIGHT,680)
		profile_help_copy("This does not overwrite or delete the saved run.","Thao tác này không ghi đè hay xóa lượt đã lưu.",309,287,22,24,LIGHT,680)
	} else {
		ui_action_icon(.Warning,{322,181},12,GOLD)
		ui_label("Cannot continue","Không thể tiếp tục",346,171,3.7,GOLD)
		en,vi:=suspend_state_copy(suspend_ui_kind(v))
		profile_help_copy(en,vi,309,245,22,25,LIGHT,680)
		if v.legacy_build!="" {
			buf:[166]u8
			src:=fmt.bprintf(buf[:],"%s %s  /  %s %s",ui_words("Saved from:","Bản nguồn:"),v.legacy_build,
				ui_words("Target build:","Bản đích:"),profile_help_build())
			profile_help_copy(src,src,309,282,18,20,TEAL,680)
			profile_help_copy("Read only. No destination profile is selected.","Chỉ xem. Chưa chọn hồ sơ đích.",309,314,20,22,LIGHT,680)
			profile_help_copy("Preview with migrate-campaign before copying.","Xem trước bằng migrate-campaign rồi mới sao chép.",309,374,18,20,LIGHT,680)
		} else {
			profile_help_copy("The saved file has not changed.","Dữ liệu lưu chưa thay đổi.",309,287,22,24,LIGHT,680)
			profile_help_copy("Keep it, or play a separate run.","Giữ bản lưu hoặc bắt đầu một lượt riêng.",309,317,20,22,LIGHT,680)
		}
	}
	buf:[106]u8
	ver:=fmt.bprintf(buf[:],"%s %s",ui_words("Running build:","Bản đang chạy:"),profile_help_build())
	profile_help_copy(ver,ver,309,350,18,21,TEAL)
	for i in 0..<2 {
		r:=SUSPEND_KEEP_BOX if i==0 else SUSPEND_FRESH_BOX
		selected:=suspend_ui_control.yes==(i==1)
		c:=GOLD if selected else TEAL
		rw_card(r,c)
		if selected {
			rw_brackets({r.x+5,r.y+5,r.width-10,r.height-10},LIGHT)
			block(r.x+5,r.y+9,3,r.height-18,c)
		}
		e,w:="",""
		if i==0 {
			e,w="Keep and go back","Giữ và quay lại"
			if fresh || discard { e,w="Cancel","Hủy" }
		} else if discard { e,w="Delete only these saves","Chỉ xóa lượt lưu này" }
		else { e,w="Start new","Bắt đầu lượt mới" }
		if i==0 { ui_action_icon(.Back,{r.x+23,r.y+28},8,LIGHT) }
		else { ui_action_icon(.Warning if discard else .Continue,{r.x+23,r.y+28},8,LIGHT) }
		profile_help_copy(e,w,i32(r.x)+43,i32(r.y)+18,20,22,LIGHT,239)
	}
	key:[32]u8
	s:=fmt.bprintf(buf[:],"%s / %s",suspend_gate_key(.Back,key[:]),ui_words("Cancel","Hủy"))
	profile_help_copy(s,s,309,515,16,19,TEAL)
}

draw_suspend_ui :: proc(g:^Game,v:Suspend_UI_View) {
	if g.mode==.Menu {
		draw_suspend_hub(v)
		if suspend_ui_modal_open() { draw_suspend_issue(v) }
	} else if g.mode==.Pause && suspend_campaign(g) {
		draw_suspend_pause(v)
	}
}
