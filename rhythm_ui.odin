package main

import "core:fmt"
import rl "vendor:raylib"

RHYTHM_HUB_RECT :: Rect{551,605,117,48}
RHYTHM_BACK_RECT :: Rect{983,636,230,48}
RHYTHM_NAMES_VI :: [7]string{"Đợi Cửa Mở","Hai Bục Lệch Nhịp","Phanh Bằng Bóng","Đổi Nửa Nhịp",
	"Hai Lối Qua Cửa","Lượt Quay Lại","Tiếp Sức Đồng Hồ"}
RHYTHM_TAG_EN :: [7]string{"WAIT","TWO PHASES","BRAKE","PHASE SWITCH","TWO ROUTES","RETURN","RELAY"}
RHYTHM_TAG_VI :: [7]string{"CHỜ","HAI PHA","PHANH","ĐỔI PHA","HAI LỐI","QUAY LẠI","TIẾP SỨC"}
RHYTHM_HINT_EN :: [7]string{
	"Wait on the safe floor. Cross when the bars retract.",
	"The two platforms do not appear together. Watch each solid window.",
	"Leave an echo on the brake. It pauses its clock, not the next gate.",
	"Use the switch to move the floor half a beat before jumping.",
	"Wait at the low gate or climb the separate high shelves.",
	"If you miss the floor, try using the echo left by the fall as a step.",
	"The brake holds the floor clock. The separate gate still cycles.",
}
RHYTHM_HINT_VI :: [7]string{
	"Chờ trên nền an toàn. Qua cửa khi các thanh chắn rút lại.",
	"Hai bục không hiện cùng lúc. Xem khi nào từng bục có mặt.",
	"Để bóng giữ phanh. Chỉ đồng hồ nối với phanh dừng lại.",
	"Bấm công tắc để dời pha của bục nửa nhịp trước khi nhảy.",
	"Chờ cửa dưới hoặc leo theo các bục riêng phía trên.",
	"Nếu hụt bục, thử đứng lên bóng để lại sau cú ngã.",
	"Phanh giữ nhịp của bục. Cửa riêng vẫn tiếp tục đổi pha.",
}

rhythm_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,RHYTHM_HUB_RECT)
}
draw_rhythm_hub_link :: proc() {
	r:=RHYTHM_HUB_RECT
	p,ok:=ui_pointer()
	c:=LIGHT if ok && rl.CheckCollisionPointRec(p,r) else TEAL
	rw_card(r,c,245)
	ui_label("RHYTHM","ĐÀI NHỊP",r.x+8,r.y+11,1.1,LIGHT)
	ui_label("CTRL+F7","CTRL+F7",r.x+8,r.y+30,1.03,c)
	rhythm_clock_face({r.x+96,r.y+23},11,c)
}
rhythm_picker_move :: proc(selected:int,b:UI_Buttons) -> int { return station_picker_move(selected,b) }
rhythm_picker_hit :: proc(pos:Vec) -> int { return station_picker_hit(pos) }
rhythm_picker_click :: proc() -> int {
	if !rl.IsMouseButtonPressed(.LEFT) { return 0 }
	pos,ok:=ui_pointer()
	return rhythm_picker_hit(pos) if ok else 0
}
rhythm_picker_back :: proc(b:UI_Buttons) -> bool {
	if b.back { return true }
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	pos,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(pos,RHYTHM_BACK_RECT)
}

// Schematic on purpose: it illustrates the idea, not a misleading
// miniature route or a timing value independent of the real room clock.
rhythm_preview :: proc(r:Rect,id:int) {
	x,y,w,h:=r.x,r.y,r.width,r.height
	block(x,y,w,h,RHYTHM_WALL)
	c:=TEAL
	if ui_high_contrast() { c=LIGHT }
	floor_y:=y+h*0.78
	block(x+6,floor_y,w*0.19,3,LIGHT)
	block(x+w*0.82,floor_y,w*0.16,3,LIGHT)
	gate:=id==1 || id==3 || id==5 || id==7
	if gate {
		pX:=x+w*0.53
		rl.DrawRectangleLinesEx({pX,y+h*0.18,w*0.13,h*0.59},1.5,c)
		for i in 0..<3 { block(pX+2,y+h*(0.30+f32(i)*0.14),w*0.13-4,1,c) }
		if id==5 {
			block(x+w*0.23,y+h*0.44,w*0.21,2,LIGHT)
			block(x+w*0.43,y+h*0.17,w*0.31,2,LIGHT)
		}
	}
	if id==2 || id==4 || id==6 || id==7 {
		pX:=x+w*0.28
		block(pX,y+h*0.60,w*0.20,3,c)
		for i in 0..<4 { block(x+w*(0.56+f32(i)*0.05),y+h*0.56,w*0.027,2,c) }
	}
	if id==3 || id==7 {
		p:=Vec{x+w*0.27,y+h*0.48}
		line(p.x-3,p.y-5,p.x-3,p.y+5,2,c)
		line(p.x+3,p.y-5,p.x+3,p.y+5,2,c)
	} else if id==4 {
		rhythm_clock_face({x+w*0.47,y+h*0.33},max(4,h*0.12),c)
	} else if id==6 {
		p:=Vec{x+w*0.50,y+h*0.36}
		line(p.x+4,p.y-4,p.x,p.y,1.5,c)
		line(p.x,p.y,p.x+4,p.y+4,1.5,c)
	}
}

draw_rhythm_picker :: proc(g:^Game,selected:int) {
	s:=clamp(selected,1,RHYTHM_COUNT)
	block(0,0,W,H,alpha(INK,241))
	ui_label("REWIND / CHAPTER FOUR","REWIND / CHƯƠNG BỐN",70,60,2.15,TEAL)
	ui_label("RHYTHM OBSERVATORY","ĐÀI NHỊP",70,106,4.65,LIGHT)
	ui_copy("Seven rooms. Read the mechanism before you move.",
		"Bảy phòng. Đọc cơ chế trước khi di chuyển.",72,186,23 if ui_large_hud() else 21,LIGHT)
	rw_card({853,63,359,145},TEAL)
	rhythm_preview({870,81,325,78},s)
	ui_copy("Mechanism preview","Minh họa cơ chế",871,173,21,LIGHT)
	p,ok:=ui_pointer()
	at:=rhythm_picker_hit(p) if ok else 0
	vn,en_tags,vi_tags:=RHYTHM_NAMES_VI,RHYTHM_TAG_EN,RHYTHM_TAG_VI
	for i in 1..=RHYTHM_COUNT {
		r:=station_card_rect(i)
		c:=GOLD if i==s else (LIGHT if i==at || ui_high_contrast() else TEAL)
		rw_card(r,c)
		if i==s {
			rl.DrawRectangleRoundedLinesEx({r.x+4,r.y+4,r.width-8,r.height-8},0.13,6,2,LIGHT if ui_high_contrast() else GOLD)
			block(r.x+5,r.y+12,3,r.height-24,c)
		}
		number(i,r.x+19,r.y+17,2.08,c)
		rhythm_preview({r.x+165,r.y+16,89,29},i)
		ui_copy(rhythm_title(i),vn[i-1],i32(r.x)+16,i32(r.y)+59,22 if ui_large_hud() else 19,LIGHT)
		ui_label(en_tags[i-1],vi_tags[i-1],r.x+17,r.y+98,1.3,c)
	}
	en,vi:=RHYTHM_HINT_EN,RHYTHM_HINT_VI
	rw_card({68,536,1144,71},TEAL,249)
	ui_copy(en[s-1],vi[s-1],88,559,23 if ui_large_hud() else 21,LIGHT)
	a,b,c,d:[27]u8
	out:[128]u8
	m:=fmt.bprintf(out[:],"%s / %s: %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Choose room","Chọn phòng"))
	ui_copy(m,m,72,652,19,LIGHT)
	rw_key(ui_input_label(.Confirm,c[:]),537,642,100,GOLD)
	ui_label("ENTER ROOM","VÀO PHÒNG",651,652,1.39,LIGHT)
	tint:=LIGHT if ok && rl.CheckCollisionPointRec(p,RHYTHM_BACK_RECT) else TEAL
	rw_card(RHYTHM_BACK_RECT,tint)
	rw_key(ui_input_label(.Back,d[:]),995,646,96,tint)
	ui_label("BACK","QUAY LẠI",1111,655,1.39,tint)
}
