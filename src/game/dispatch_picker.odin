package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

DISPATCH_HUB_RECT :: Rect{455,537,385,28}
DISPATCH_BACK :: Rect{986,638,223,48}
DISPATCH_TITLE_EN :: "Switching Station"
DISPATCH_TITLE_VI :: "Ga Đổi Bến"

ferry_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,DISPATCH_HUB_RECT)
}

draw_dispatch_hub_link :: proc() {
	r:=DISPATCH_HUB_RECT
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else TEAL
	rw_card(r,c,249)
	if hover { ui_card_focus(r) }
	ui.Draw_Dispatch_Dock(1,{r.x+18,r.y+15},7,c)
	ui_copy_fit(DISPATCH_TITLE_EN,DISPATCH_TITLE_VI,i32(r.x)+34,i32(r.y)+3,20,LIGHT,201)
	ui_secondary("CTRL+SHIFT+F4","CTRL+SHIFT+F4",r.x+241,r.y+7,130,1.43,c)
}

ferry_picker_rect :: proc(i:int) -> Rect { return {493,159+f32(clamp(i,1,FERRY_COUNT)-1)*102,716,78} }
ferry_pick_mode_rect :: proc(mode:Ferry_Play_Mode) -> Rect { return {85,159+f32(int(mode))*77,366,61} }

ferry_picker_hit :: proc(p:Vec) -> int {
	for i in 1..=FERRY_COUNT { if rl.CheckCollisionPointRec(p,ferry_picker_rect(i)) { return i } }
	return 0
}
ferry_picker_click :: proc() -> int {
	if !rl.IsMouseButtonPressed(.LEFT) { return 0 }
	p,ok:=ui_pointer()
	return ferry_picker_hit(p) if ok else 0
}
ferry_picker_back :: proc(b:UI_Buttons) -> bool {
	if b.back { return true }
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,DISPATCH_BACK)
}
ferry_picker_mode_click :: proc() -> (Ferry_Play_Mode,bool) {
	if rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		if ok {
			for mode in Ferry_Play_Mode { if rl.CheckCollisionPointRec(p,ferry_pick_mode_rect(mode)) { return mode,true } }
		}
	}
	return .Solo,false
}
ferry_picker_move :: proc(selected:int,b:UI_Buttons) -> int {
	i:=clamp(selected,1,FERRY_COUNT)
	d:=int(b.down)-int(b.up)
	if d==0 { d=int(b.right)-int(b.left) }
	return 1+(i-1+d+FERRY_COUNT)%FERRY_COUNT
}

dispatch_hint :: proc(index:int,vi:bool) -> string {
	en:=[FERRY_COUNT]string{
		"Call the ferry, then ride A to B to open the exit.",
		"Compare the middle dock with the higher shelf.",
		"The ferry and solid echoes stay with the room when you rewind.",
		"Two docks lead to two landings. Read the signs before you jump.",
	}
	vn:=[FERRY_COUNT]string{
		"Gọi phà, rồi đi từ bến A đến bến B để mở lối.",
		"So sánh bến giữa với bục ở tầng cao hơn.",
		"Khi tua ngược, phà và bóng rắn vẫn ở lại trong phòng.",
		"Hai bến có hai chỗ đáp. Hãy đọc dấu trước khi nhảy.",
	}
	i:=clamp(index,1,FERRY_COUNT)-1
	return vn[i] if vi else en[i]
}

dispatch_conflict_text :: proc(out:[]u8) -> string {
	key,action,conflict:=ferry_key_conflict(ui_settings())
	if !conflict { return "" }
	english,vietnamese:=UI_ACTIONS,UI_ACTIONS_VI
	k:[22]u8
	return fmt.bprintf(out,"%s / %s %s",ui_key_name(key,k[:]),ui_words("Taken by","Trùng"),ui_words(english[action],vietnamese[action]))
}

draw_dispatch_picker :: proc(g:^Game,selected:int) {
	j:=clamp(selected,1,FERRY_COUNT)
	mode:=ferry_menu_mode(g)
	limit:=ferry_unlocked(g,mode)
	block(0,0,W,H,DISPATCH_PAPER)
	ui_label(DISPATCH_TITLE_EN,DISPATCH_TITLE_VI,72,65,5.35,LIGHT)
	ui_copy("Local chapter / Four rooms","Chương chơi tại máy / Bốn phòng",74,117,23,TEAL)
	p,ok:=ui_pointer()
	for m in Ferry_Play_Mode {
		r:=ferry_pick_mode_rect(m)
		ink:=GOLD if m==mode else (LIGHT if ui_high_contrast() || (ok && rl.CheckCollisionPointRec(p,r)) else TEAL)
		rw_card(r,ink,249)
		if m==mode { ui_card_focus(r) }
		if m==.Solo {
			ui.Draw_Dispatch_Dock(0,{r.x+25,r.y+28},8,LIGHT)
			ui_secondary("SOLO / ONE RUNNER","MỘT NGƯỜI / NGƯỜI CHẠY",r.x+47,r.y+10,301,1.77,LIGHT)
			k:[22]u8
			msg:[96]u8
			x:=fmt.bprintf(msg[:],"%s / %s",ui_input_label(.Action,k[:]),ui_words("Call a dock in reach","Gọi bến trong tầm"))
			ui_secondary(x,x,r.x+47,r.y+34,301,1.57,ink)
		} else {
			ui.Draw_Dispatch_Dock(1,{r.x+25,r.y+28},8,LIGHT)
			ui_secondary("DUO / RUNNER + DISPATCHER","HAI NGƯỜI / CHẠY + ĐIỀU ĐỘ",r.x+47,r.y+10,301,1.73,LIGHT)
			ui_secondary("1 / 2 / 3 · Control the ferry","1 / 2 / 3 · Điều phà",r.x+47,r.y+34,301,1.57,ink)
		}
	}
	rw_card({85,317,366,304},TEAL,249)
	ui_secondary("F7 / Switch control mode","F7 / Đổi cách điều khiển",101,333,335,1.63,LIGHT)
	w:[103]u8
	if mode==.Duo {
		if msg:=dispatch_conflict_text(w[:]); msg!="" {
			ui.Draw_Icon(.Warning,{112,373},7,LIGHT)
			ui_secondary(msg,msg,129,365,301,1.53,LIGHT)
			ui_secondary("F1 / Remap runner keys","F1 / Đổi phím người chạy",101,389,330,1.57,GOLD if !ui_high_contrast() else LIGHT)
		} else { ui_secondary("Shared screen, separate keys","Chung màn hình, phím riêng",101,367,330,1.56,TEAL) }
	} else { ui_secondary("Solo progress is independent","Tiến độ một người lưu riêng",101,367,330,1.56,TEAL) }
	r:=Rect{111,408,165,29}
	ui.Draw_Dispatch_Ferry(r,DISPATCH_PAPER,DISPATCH_STEEL,DISPATCH_CABIN,LIGHT)
	for i in 0..<3 { ui.Draw_Dispatch_Dock(i,{305+f32(i)*40,423},9,LIGHT) }
	ui_secondary("Read the dock shapes, not the color.","Nhìn hình bến, không chỉ nhìn màu.",101,457,334,1.55,TEAL)
	wrap:=ui.Wrap_Two(dispatch_hint(j,ui_settings().vietnamese),ui_label_scale(1.74,10.2),334)
	ui.Draw(wrap.first,101,509,wrap.scale,LIGHT,334)
	if wrap.second!="" { ui.Draw(wrap.second,101,530,wrap.scale,LIGHT,334) }
	if ferry_has_storage(g) { ui_secondary("Progress stays separate by mode.","Mỗi chế độ lưu tiến độ riêng.",101,579,334,1.56,TEAL) }
	else { ui_secondary("Saving off for this visit.","Lượt này không ghi tiến độ.",101,579,334,1.54,TEAL) }
	for k in 1..=FERRY_COUNT {
		rm:=ferry_picker_rect(k)
		on:=k==j
		tint:=GOLD if on else (LIGHT if ui_high_contrast() || (ok && rl.CheckCollisionPointRec(p,rm)) else TEAL)
		rw_card(rm,tint,249)
		if on { ui_card_focus(rm) }
		number(k,rm.x+23,rm.y+29,1.82,LIGHT)
		ui_room_title({rm.x+57,rm.y+15},463,ferry_title(FERRY_FIRST+k-1),ferry_title_vi(FERRY_FIRST+k-1),LIGHT)
		if k<=limit {
			ui.Draw_Icon(.Continue,{rm.x+540,rm.y+37},8,LIGHT)
			ui_secondary("Ready","Có thể vào",rm.x+560,rm.y+29,138,1.58,LIGHT)
		} else {
			n:=Vec{rm.x+540,rm.y+37}
			rl.DrawRectangleLinesEx({n.x-6,n.y-2,12,10},2,LIGHT)
			rl.DrawRing(n-Vec{0,2},3,5,180,360,12,LIGHT)
			ui_secondary("Locked","Chưa mở",rm.x+560,rm.y+29,138,1.58,LIGHT)
		}
	}
	a,b,c,d:[27]u8
	out:[134]u8
	choice:=fmt.bprintf(out[:],"%s / %s: %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Choose room","Chọn phòng"))
	ui_secondary(choice,choice,498,579,494,1.65,LIGHT)
	confirm:=fmt.bprintf(out[:],"%s / %s  |  %s / %s",ui_input_label(.Confirm,a[:]),ui_words("Enter","Vào"),ui_input_label(.Practice,c[:]),ui_words("Practice","Luyện tập"))
	ui_secondary(confirm,confirm,498,650,490,1.62,LIGHT)
	rb:=DISPATCH_BACK
	rw_card(rb,LIGHT if ok && rl.CheckCollisionPointRec(p,rb) else TEAL,249)
	ui.Draw_Icon(.Back,{rb.x+25,rb.y+23},8,LIGHT)
	back:=fmt.bprintf(out[:],"%s / %s",ui_input_label(.Back,d[:]),ui_words("Back","Quay lại"))
	ui_copy_fit(back,back,i32(rb.x+46),i32(rb.y+9),20,LIGHT,168)
}

draw_dispatch_pause :: proc(g:^Game) {
	rw_card({22,21,1236,87},TEAL,250)
	ui_label("PAUSED","TẠM DỪNG",42,37,2.35,LIGHT)
	ui_secondary(DISPATCH_TITLE_EN,DISPATCH_TITLE_VI,42,70,333,1.52,TEAL)
	a,b,c,d:[26]u8
	buf:[120]u8
	go:=fmt.bprintf(buf[:],"%s / %s · %s",ui_input_label(.Pause,a[:]),ui_input_label(.Confirm,b[:]),ui_words("Resume","Tiếp tục"))
	ui_copy_fit(go,go,335,34,21,LIGHT,397)
	retry:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Reset,c[:]),ui_words("Retry room","Thử lại phòng"))
	ui_copy_fit(retry,retry,335,65,19,LIGHT,397)
	back:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Back,d[:]),ui_words("Rooms","Chọn phòng"))
	ui_copy_fit(back,back,753,34,21,LIGHT,477)
	if g.ferry_mode==.Duo {
		if warn:=dispatch_conflict_text(buf[:]); warn!="" {
			ui.Draw_Icon(.Warning,{764,79},7,LIGHT)
			ui_secondary(warn,warn,782,71,207,1.54,LIGHT)
			ui_secondary("F1 / Remap runner keys","F1 / Đổi phím người chạy",998,71,226,1.52,GOLD if !ui_high_contrast() else LIGHT)
		} else if !rl.IsWindowFocused() {
			ui_secondary("Refocus and release dispatcher keys","Lấy lại tiêu điểm và nhả phím điều phà",753,72,442,1.53,LIGHT)
		} else { ui_secondary("Dispatcher paused","Người điều độ đang tạm dừng",753,72,442,1.53,TEAL) }
	}
}

draw_dispatch_over :: proc() {
	a,b,c:[26]u8
	buf:[127]u8
	text:=fmt.bprintf(buf[:],"%s / %s · %s    %s / %s",ui_input_label(.Confirm,a[:]),ui_input_label(.Reset,b[:]),ui_words("Retry","Thử lại"),ui_input_label(.Back,c[:]),ui_words("Rooms","Chọn phòng"))
	overlay(DISPATCH_TITLE_EN,"",HOT,DISPATCH_TITLE_VI,"")
	ui_face_center("No lives left","Hết mạng",W/2,339,2.3,LIGHT)
	ui_face_center(text,text,640,386,1.7,LIGHT)
}

draw_dispatch_review :: proc(g:^Game) {
	rw_card({191,522,898,169},TEAL,251)
	if ferry_all_clear(g) { ui_face_center("Station cleared","Đã qua cả Ga",640,540,2.6,LIGHT) }
	else { ui_face_center("Room cleared","Qua phòng",640,540,2.6,LIGHT) }
	ui_face_center(ferry_title(g.ferry_id),ferry_title_vi(g.ferry_id),640,573,1.85,TEAL)
	if g.ferry_practice { ui_face_center("Practice doesn't unlock the next room.","Luyện tập không mở phòng kế tiếp.",640,605,1.58,LIGHT) }
	else {
		notice:=ferry_result_notice(g)
		if notice>0 { ui_face_center("Replay exported","Đã xuất bản phát lại",640,605,1.58,LIGHT) }
		else if notice<0 { ui_face_center("Couldn't export replay","Không xuất được bản phát lại",640,605,1.58,LIGHT) }
		else { ui_face_center("F6 / Export replay","F6 / Xuất bản phát lại",640,605,1.58,LIGHT) }
	}
	a,b:[26]u8
	buf:[130]u8
	text:=fmt.bprintf(buf[:],"%s / %s · %s",ui_input_label(.Confirm,a[:]),ui_input_label(.Back,b[:]),ui_words("Rooms","Chọn phòng"))
	ui_face_center(text,text,640,648,1.65,LIGHT)
}
