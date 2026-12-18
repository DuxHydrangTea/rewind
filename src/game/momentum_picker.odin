package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

MOMENTUM_ROOM_CARD_COUNT :: MOMENTUM_COUNT
MOMENTUM_HUB_RECT :: Rect{76,537,367,28}
MOMENTUM_PICKER_BACK :: Rect{986,638,223,48}

momentum_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,MOMENTUM_HUB_RECT)
}

draw_momentum_hub_link :: proc() {
	r:=MOMENTUM_HUB_RECT
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else GOLD
	rw_card(r,c,249)
	if hover { ui_card_focus(r) }
	ui.Draw_Momentum_Mark(.Slick,{r.x+18,r.y+15},8,c)
	ui_copy_fit("Momentum Works","Xưởng Quán Tính",i32(r.x)+34,i32(r.y)+3,20,LIGHT,201)
	ui_secondary("CTRL+SHIFT+F5","CTRL+SHIFT+F5",r.x+241,r.y+7,114,1.43,c)
}

momentum_picker_rect :: proc(i:int) -> Rect {
	return {499,159+f32(clamp(i,1,MOMENTUM_ROOM_CARD_COUNT)-1)*80,710,64}
}

momentum_picker_hit :: proc(p:Vec) -> int {
	for i in 1..=MOMENTUM_ROOM_CARD_COUNT {
		if rl.CheckCollisionPointRec(p,momentum_picker_rect(i)) { return i }
	}
	return 0
}

momentum_picker_click :: proc() -> int {
	if !rl.IsMouseButtonPressed(.LEFT) { return 0 }
	p,ok:=ui_pointer()
	return momentum_picker_hit(p) if ok else 0
}

momentum_picker_back :: proc(b:UI_Buttons) -> bool {
	if b.back { return true }
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,MOMENTUM_PICKER_BACK)
}

momentum_picker_move :: proc(selected:int,b:UI_Buttons) -> int {
	i:=clamp(selected,1,MOMENTUM_ROOM_CARD_COUNT)
	d:=int(b.down)-int(b.up)
	if d==0 { d=int(b.right)-int(b.left) }
	return 1+(i-1+d+MOMENTUM_ROOM_CARD_COUNT)%MOMENTUM_ROOM_CARD_COUNT
}

momentum_tip :: proc(index:int,vi:bool) -> string {
	en:=[MOMENTUM_ROOM_CARD_COUNT]string{
		"On slick rails, your boots keep moving after you release. Brake before the edge.",
		"Your takeoff speed carries into the air. Watch it before you jump.",
		"Compare the slow, sure route with the faster one.",
		"A solid echo is a place to land, not a moving ramp.",
		"Read the next material before you change direction.",
	}
	vn:=[MOMENTUM_ROOM_CARD_COUNT]string{
		"Trên nền trơn, buông phím vẫn còn trượt. Hãm trước mép.",
		"Đà lúc bật nhảy theo bạn lên không. Quan sát trước khi nhảy.",
		"So sánh lối chậm nhưng chắc với lối nhanh hơn.",
		"Bóng rắn là chỗ đáp, không phải dốc chuyển động.",
		"Nhìn chất sàn phía trước trước khi đổi hướng.",
	}
	i:=clamp(index,1,MOMENTUM_ROOM_CARD_COUNT)-1
	return vn[i] if vi else en[i]
}

momentum_legend :: proc() {
	for m,i in ([3]Momentum_Material{.Grip,.Slick,.Rough}) {
		y:=243+57*f32(i)
		c:=momentum_ink(m)
		r:=Rect{96,y,95,40}
		block(r.x,r.y,r.width,r.height,MOMENTUM_IRON)
		block(r.x,r.y,r.width,3,LIGHT)
		for k in 0..<3 { ui.Draw_Momentum_Mark(momentum_mark(m),{r.x+18+29*f32(k),y+22},9,c) }
		en,vi:=momentum_words(m)
		ui_secondary(en,vi,207,y+4,229,1.88,LIGHT)
		switch m {
		case .Grip: ui_secondary("Predictable footing","Bám ổn định",207,y+24,229,1.45,c)
		case .Slick: ui_secondary("Carries speed farther","Giữ đà lâu hơn",207,y+24,229,1.45,c)
		case .Rough: ui_secondary("Slows you sooner","Hãm lại sớm hơn",207,y+24,229,1.45,c)
		}
	}
}

draw_momentum_picker :: proc(g:^Game,selected:int) {
	j:=clamp(selected,1,MOMENTUM_ROOM_CARD_COUNT)
	limit:=momentum_unlocked(g)
	block(0,0,W,H,MOMENTUM_DARK)
	ui_label("MOMENTUM WORKS","XƯỞNG QUÁN TÍNH",72,65,5.0,LIGHT)
	ui_copy("Optional chapter / Five rooms","Chương tùy chọn / Năm phòng",74,117,23,TEAL)
	p,ok:=ui_pointer()
	rw_card({73,159,382,506},TEAL,249)
	ui_label("READ THE FLOOR","NHÌN MẶT SÀN",96,185,2.33,LIGHT)
	momentum_legend()
	line(96,416,431,416,1,SLATE)
	wrap:=ui.Wrap_Two(momentum_tip(j,ui_settings().vietnamese),ui_label_scale(1.72,10.2),335)
	ui.Draw(wrap.first,96,449,wrap.scale,LIGHT,335)
	if wrap.second!="" { ui.Draw(wrap.second,96,470,wrap.scale,LIGHT,335) }
	if momentum_session.layout_key!=0 {
		ui_secondary("Progress stays in this chapter.","Tiến độ lưu riêng cho chương này.",96,607,333,1.64,TEAL)
	} else {
		ui_secondary("Saving off / progress lasts this visit.","Tắt lưu / chỉ giữ tiến độ lượt này.",96,607,333,1.64,TEAL)
	}
	for k in 1..=MOMENTUM_ROOM_CARD_COUNT {
		r:=momentum_picker_rect(k)
		on:=k==j
		tint:=GOLD if on else (LIGHT if ui_high_contrast() || (ok && rl.CheckCollisionPointRec(p,r)) else TEAL)
		rw_card(r,tint,249)
		if on { ui_card_focus(r) }
		number(k,r.x+23,r.y+26,1.76,LIGHT)
		ui_room_title({r.x+60,r.y+13},470,momentum_title(MOMENTUM_FIRST+k-1),momentum_title_vi(MOMENTUM_FIRST+k-1),LIGHT)
		pict:=Vec{r.x+546,r.y+31}
		if momentum_owned(g) && momentum_session.cleared[k-1] {
			line(pict.x-7,pict.y,pict.x-2,pict.y+5,2,LIGHT)
			line(pict.x-2,pict.y+5,pict.x+8,pict.y-6,2,LIGHT)
			ui_secondary("Cleared","Đã qua",r.x+566,r.y+25,131,1.58,LIGHT)
		} else if k<=limit {
			ui.Draw_Icon(.Continue,pict,8,LIGHT)
			ui_secondary("Ready","Có thể vào",r.x+566,r.y+25,131,1.58,LIGHT)
		} else {
			rl.DrawRectangleLinesEx({pict.x-6,pict.y-2,12,10},2,LIGHT)
			rl.DrawRing(pict-Vec{0,2},3,5,180,360,12,LIGHT)
			ui_secondary("Locked","Chưa mở",r.x+566,r.y+25,131,1.58,LIGHT)
		}
	}
	left,right,enter,practice,back:[26]u8
	out:[142]u8
	a:=fmt.bprintf(out[:],"%s / %s: %s",ui_input_label(.Left,left[:]),ui_input_label(.Right,right[:]),ui_words("Choose room","Chọn phòng"))
	ui_secondary(a,a,502,572,525,1.64,LIGHT)
	b:=fmt.bprintf(out[:],"%s / %s  |  %s / %s",ui_input_label(.Confirm,enter[:]),ui_words("Enter","Vào"),ui_input_label(.Practice,practice[:]),ui_words("Practice","Luyện tập"))
	ui_secondary(b,b,502,650,462,1.66,LIGHT)
	r:=MOMENTUM_PICKER_BACK
	rw_card(r,LIGHT if ok && rl.CheckCollisionPointRec(p,r) else TEAL,249)
	ui.Draw_Icon(.Back,{r.x+25,r.y+23},7,LIGHT)
	c:=fmt.bprintf(out[:],"%s / %s",ui_input_label(.Back,back[:]),ui_words("Back","Quay lại"))
	ui_copy_fit(c,c,i32(r.x+48),i32(r.y+9),20,LIGHT,163)
}

draw_momentum_pause :: proc(g:^Game) {
	rw_card({22,21,1236,87},TEAL,251)
	ui_label("PAUSED","TẠM DỪNG",42,37,2.35,LIGHT)
	ui_secondary("Momentum Works","Xưởng Quán Tính",42,70,333,1.52,TEAL)
	a,b,c,d:[26]u8
	buf:[116]u8
	resume:=fmt.bprintf(buf[:],"%s / %s · %s",ui_input_label(.Pause,a[:]),ui_input_label(.Confirm,b[:]),ui_words("Resume","Tiếp tục"))
	ui_copy_fit(resume,resume,335,34,21,LIGHT,397)
	reset:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Reset,c[:]),ui_words("Retry room","Thử lại phòng"))
	ui_copy_fit(reset,reset,335,65,19,LIGHT,397)
	back:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Back,d[:]),ui_words("Rooms","Chọn phòng"))
	ui_copy_fit(back,back,753,34,21,LIGHT,477)
	draw_momentum_hud(g)
}

draw_momentum_over :: proc(g:^Game) {
	_ = g
	a,b,c:[26]u8
	buf:[127]u8
	text:=fmt.bprintf(buf[:],"%s / %s · %s    %s / %s",ui_input_label(.Confirm,a[:]),ui_input_label(.Reset,b[:]),ui_words("Retry","Thử lại"),ui_input_label(.Back,c[:]),ui_words("Rooms","Chọn phòng"))
	overlay("MOMENTUM WORKS","",HOT,"Xưởng Quán Tính","")
	ui_face_center("No lives left","Hết mạng",W/2,339,2.3,LIGHT)
	ui_face_center(text,text,W/2,386,1.7,LIGHT)
}

draw_momentum_review :: proc(g:^Game) {
	rw_card({191,522,898,169},TEAL,251)
	if momentum_all_clear(g) { ui_face_center("Workshop cleared","Đã qua cả Xưởng",640,540,2.6,LIGHT) }
	else { ui_face_center("Room cleared","Qua phòng",640,540,2.6,LIGHT) }
	ui_face_center(momentum_title(g.momentum_id),momentum_title_vi(g.momentum_id),640,573,1.85,TEAL)
	if g.momentum_practice { ui_face_center("Practice doesn't unlock the next room.","Luyện tập không mở phòng kế tiếp.",640,605,1.58,LIGHT) }
	else {
		notice:=momentum_result_notice(g)
		if notice>0 { ui_face_center("Replay exported","Đã xuất bản phát lại",640,605,1.58,LIGHT) }
		else if notice<0 { ui_face_center("Couldn't export replay","Không xuất được bản phát lại",640,605,1.58,LIGHT) }
		else { ui_face_center("F6 / Export replay","F6 / Xuất bản phát lại",640,605,1.58,LIGHT) }
	}
	a,b:[26]u8
	buf:[130]u8
	text:=fmt.bprintf(buf[:],"%s / %s · %s",ui_input_label(.Confirm,a[:]),ui_input_label(.Back,b[:]),ui_words("Rooms","Chọn phòng"))
	ui_face_center(text,text,640,648,1.65,LIGHT)
}
