package game

import "core:fmt"
import chapters "../chapters"
import ui "../ui"
import rl "vendor:raylib"

TRACE_HUB_RECT :: Rect{573,22,155,57}
TRACE_PICKER_COUNT :: TRACE_ROOMS
TRACE_PICKER_BACK :: Rect{986,645,230,47}
TRACE_DECK_ART :: Rect{86,244,349,177}

trace_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,TRACE_HUB_RECT)
}

draw_trace_hub_link :: proc() {
	r:=TRACE_HUB_RECT
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else TEAL
	rw_card(r,c,249)
	if hover { ui_card_focus(r) }
	ui_secondary("Afterimage Hall","Dấu Vọng",r.x+12,r.y+9,131,1.67,LIGHT)
	ui_secondary("CTRL+F10","CTRL+F10",r.x+12,r.y+35,94,1.30,c)
	ui.Draw_Trace_Channel(0,{r.x+116,r.y+39},8.8,LIGHT)
	ui.Draw_Trace_Channel(1,{r.x+137,r.y+39},8.8,LIGHT)
}

trace_picker_rect :: proc(i:int) -> Rect {
	return {502,158+f32(clamp(i,1,TRACE_PICKER_COUNT)-1)*64,714,55}
}
trace_picker_hit :: proc(p:Vec) -> int {
	for i in 1..=TRACE_PICKER_COUNT { if rl.CheckCollisionPointRec(p,trace_picker_rect(i)) { return i } }
	return 0
}
trace_picker_click :: proc() -> int {
	if !rl.IsMouseButtonPressed(.LEFT) { return 0 }
	p,ok:=ui_pointer()
	return trace_picker_hit(p) if ok else 0
}
trace_picker_back :: proc(b:UI_Buttons) -> bool {
	if b.back { return true }
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,TRACE_PICKER_BACK)
}
trace_picker_move :: proc(selected:int,b:UI_Buttons) -> int {
	i:=clamp(selected,1,TRACE_PICKER_COUNT)
	d:=int(b.down)-int(b.up)
	if d==0 { d=int(b.right)-int(b.left) }
	return 1+(i-1+d+TRACE_PICKER_COUNT)%TRACE_PICKER_COUNT
}

trace_title_vi :: proc(id:int) -> string { return chapters.Trace_Title(id,true) }

TRACE_HINTS_EN :: [TRACE_PICKER_COUNT]string{
	"Separate the moving trace from the solid step.",
	"A sensor can pick up a trace in midair.",
	"Watch when the gate is open and how long it stays open.",
	"Circle and square identify independent channels.",
	"A solid echo and an animated trace serve different jobs.",
	"Compare two routes at different heights.",
	"A new recording can replace a wrong take.",
}
TRACE_HINTS_VI :: [TRACE_PICKER_COUNT]string{
	"Phân biệt dấu vọng chuyển động với bóng rắn làm bậc.",
	"Cảm biến có thể nhận dấu vọng ngay trên không.",
	"Quan sát lúc cửa mở và thời gian còn lại.",
	"Vòng tròn và hình vuông là hai kênh độc lập.",
	"Bóng rắn và dấu vọng làm hai việc khác nhau.",
	"Quan sát hai lối ở độ cao khác nhau trước khi chọn.",
	"Nếu ghi sai, bạn có thể ghi một dấu vọng khác.",
}

trace_cover_illustration :: proc() {
	r:=TRACE_DECK_ART
	block(r.x,r.y,r.width,r.height,rl.Color{19,35,50,255})
	line(r.x+r.width/2,r.y+17,r.x+r.width/2,r.y+r.height-15,1.1,alpha(LIGHT,88))
	// Left actual echo surface convention, right absent support convention.
	e:=Rect{r.x+67,r.y+50,36,48}
	rl.DrawRectangleRounded(e,0.36,4,alpha(TEAL,120))
	block(e.x,e.y,e.width,2,TEAL)
	draw_echo_top(e,1)
	block(e.x+8,e.y+12,e.width-16,8,INK)
	ui.Draw_Trace_Pose({r.x+263,r.y+44},56,1,LIGHT,INK)
	ui_face_center("Solid echo","Bóng rắn",r.x+85,r.y+115,1.84,LIGHT)
	ui_face_center("Trace","Dấu vọng",r.x+263,r.y+115,1.84,LIGHT)
	ui_face_center("Stand on it","Đứng lên được",r.x+85,r.y+145,1.35,TEAL)
	ui_face_center("Sensors only","Chỉ chạm cảm biến",r.x+263,r.y+145,1.35,TEAL)
}

draw_trace_picker :: proc(g:^Game,selected:int) {
	j:=clamp(selected,1,TRACE_PICKER_COUNT)
	block(0,0,W,H,alpha(INK,246))
	ui_label("AFTERIMAGE HALL","DẤU VỌNG",72,63,5.05,LIGHT)
	ui_copy("Optional chapter / Seven rooms","Chương tùy chọn / Bảy phòng",74,117,23,TEAL)
	p,ok:=ui_pointer()
	rw_card({70,158,381,447},TEAL,247)
	ui_label("ECHO OR TRACE?","BÓNG HAY DẤU?",87,178,2.34,LIGHT)
	ui_copy_fit("Two silhouettes, two different purposes.","Hai hình dáng, hai vai trò khác nhau.",87,214,19,LIGHT,343)
	trace_cover_illustration()
	ui.Draw_Trace_Channel(0,{98,451},10,LIGHT)
	ui.Draw_Trace_Channel(1,{130,451},10,LIGHT)
	ui_secondary("Signal channels","Kênh tín hiệu",154,445,260,1.61,LIGHT)
	tip,local:=TRACE_HINTS_EN,TRACE_HINTS_VI
	f:=ui_label_scale(1.69,10.1)
	wrapped:=ui.Wrap_Two(ui_words(tip[j-1],local[j-1]),f,333)
	ui.Draw(wrapped.first,88,489,wrapped.scale,LIGHT,333)
	if wrapped.second!="" { ui.Draw(wrapped.second,88,509,wrapped.scale,LIGHT,333) }
	ui_secondary("No route shown","Không hiện đường giải",88,566,325,1.61,TEAL)
	for k in 1..=TRACE_PICKER_COUNT {
		r:=trace_picker_rect(k)
		on:=k==j
		tint:=GOLD if on else (LIGHT if ui_high_contrast() || (ok && rl.CheckCollisionPointRec(p,r)) else TEAL)
		rw_card(r,tint,249)
		if on { ui_card_focus(r) }
		number(k,r.x+21,r.y+18,1.75,LIGHT)
		ui_room_title({r.x+56,r.y+9},426,trace_title(k),trace_title_vi(k),LIGHT)
		ui.Draw_Icon(.Continue,{r.x+547,r.y+28},8,LIGHT)
		ui_secondary("Ready","Có thể vào",r.x+564,r.y+20,132,1.56,LIGHT)
	}
	a,b,c,key:[24]u8
	msg:[130]u8
	choose:=fmt.bprintf(msg[:],"%s / %s: %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Choose room","Chọn phòng"))
	ui_secondary(choose,choose,74,653,393,1.63,LIGHT)
	confirm:=fmt.bprintf(msg[:],"%s: %s  |  %s: %s",ui_input_label(.Confirm,key[:]),ui_words("Enter","Vào"),ui_input_label(.Practice,c[:]),ui_words("Practice","Luyện tập"))
	ui_secondary(confirm,confirm,502,657,467,1.71,LIGHT)
	r:=TRACE_PICKER_BACK
	rw_card(r,LIGHT if ok && rl.CheckCollisionPointRec(p,r) else TEAL,249)
	ui.Draw_Icon(.Back,{r.x+25,r.y+24},8,LIGHT)
	back:=fmt.bprintf(msg[:],"%s / %s",ui_input_label(.Back,key[:]),ui_words("Back","Quay lại"))
	ui_copy_fit(back,back,i32(r.x+48),i32(r.y+9),21,LIGHT,166)
}
