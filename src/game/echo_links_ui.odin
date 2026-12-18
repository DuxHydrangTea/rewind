package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

ECHO_LINKS_HUB :: Rect{374,22,176,57}
ECHO_LINKS_SCHEMATIC :: Rect{91,226,315,128}
ECHO_LINKS_CARD_GLASS :: rl.Color{20,34,49,255}

echo_links_title_vi :: proc(i:int) -> string {
	rows:=ECHO_LINKS_VI
	return rows[clamp(i,0,len(rows)-1)]
}

echo_links_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,ECHO_LINKS_HUB)
}

draw_echo_links_hub_link :: proc() {
	r:=ECHO_LINKS_HUB
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else TEAL
	rw_card(r,c,247)
	if hover { ui_card_focus(r) }
	ui_copy_fit("Trace & Machinery","Vệt & Máy",i32(r.x)+12,i32(r.y)+6,20,LIGHT,150)
	ui_secondary("CTRL+SHIFT+F10","CTRL+SHIFT+F10",r.x+12,r.y+35,124,1.35,c)
	ui.Draw_Mechanism(.Trace,{r.x+153,r.y+40},9,c)
}

Echo_Links_Devices :: struct {kinds:[4]ui.Mechanism_Icon,n:int}

echo_links_device :: proc(a:^Echo_Links_Devices,k:ui.Mechanism_Icon) {
	for seen in a.kinds[:a.n] { if seen==k { return } }
	if a.n<len(a.kinds) { a.kinds[a.n]=k; a.n+=1 }
}

// Read the signed board, not a solver or its coordinates, for the preview.
echo_links_devices :: proc(b:^Editor_Room) -> (a:Echo_Links_Devices) {
	if editor_trace_present(b) { echo_links_device(&a,.Trace) }
	if editor_cable_present(b) { echo_links_device(&a,.Cable) }
	if editor_tide_present(b) {
		echo_links_device(&a,.Water)
		for v in b.valves { if v.cell!=0 { echo_links_device(&a,.Valve); break } }
	}
	if editor_beat_present(b) { echo_links_device(&a,.Rhythm) }
	for c in b.cells { if c==.Wind { echo_links_device(&a,.Wind); break } }
	for c in b.cells { if c==.Belt { echo_links_device(&a,.Belt); break } }
	return
}

echo_links_device_words :: proc(k:ui.Mechanism_Icon) -> (string,string) {
	switch k {
	case .Trace: return "Trace","Dấu vọng"
	case .Cable: return "Cable","Dây cáp"
	case .Water: return "Water","Nước"
	case .Valve: return "Valve","Van nước"
	case .Rhythm: return "Timing","Nhịp"
	case .Wind: return "Wind","Gió"
	case .Belt: return "Conveyor","Băng tải"
	case .Switch: return "Lever","Cần gạt"
	case .Brake: return "Brake","Phanh"
	case .Plate: return "Plate","Bàn đạp"
	}
	return "",""
}

echo_links_cover_art :: proc(s:^Pack_Session,i:int) {
	c:=LIGHT if ui_high_contrast() else TEAL
	rw_card({72,145,351,425},c,249)
	ui_label("DEVICE KEY","KÝ HIỆU THIẾT BỊ",91,170,2.18,LIGHT)
	ui_copy_fit("Only the devices, not the route.","Chỉ xem thiết bị, không lộ đường giải.",91,202,18,LIGHT,309)
	r:=ECHO_LINKS_SCHEMATIC
	block(r.x,r.y,r.width,r.height,ECHO_LINKS_CARD_GLASS)
	line(r.x+24,r.y+59,r.x+135,r.y+27,4,c)
	rl.DrawRing({r.x+77,r.y+44},6,9,0,360,22,LIGHT)
	line(r.x+77,r.y+51,r.x+77,r.y+64,2,LIGHT)
	ui.Draw_Trace_Pose({r.x+231,r.y+15},65,1,LIGHT,INK,true)
	ui_face_center("Cable","Dây cáp",r.x+80,r.y+91,1.71,LIGHT)
	ui_face_center("Trace","Dấu vọng",r.x+236,r.y+91,1.71,LIGHT)
	list:=echo_links_devices(&s.layout.rooms[i].board)
	for k in 0..<list.n {
		x,y:=r.x+f32(k%2*155),371+f32(k/2*59)
		rw_card({x,y,146,45},c,247)
		ui.Draw_Mechanism(list.kinds[k],{x+21,y+23},10,LIGHT)
		en,vi:=echo_links_device_words(list.kinds[k])
		ui_secondary(en,vi,x+44,y+16,92,1.52,LIGHT)
	}
	ui_secondary("A trace is not a step.","Không đứng lên dấu vọng.",r.x,512,307,1.65,TEAL)
}

draw_echo_links_cover :: proc(g:^Game,selected:int) {
	s:=g.pack
	n:=pack_picker_count(s)
	if n<=0 { return }
	i:=clamp(selected,0,n-1)
	block(0,0,W,H,alpha(INK,246))
	ui_label("TRACE & MACHINERY","VỆT & MÁY",72,62,4.65,LIGHT)
	ui_copy_fit("Optional pack / Seven mixed-mechanism rooms","Chùm tùy chọn / Bảy phòng phối hợp thiết bị",74,111,22,TEAL,621)
	echo_links_cover_art(s,i)
	p,ok:=ui_pointer()
	hover:=pack_picker_hit(s,p) if ok else -1
	for k in 0..<n {
		r:=pack_room_row(k)
		st:=pack_ui_state(s,k)
		c:=GOLD if k==i else (LIGHT if k==hover || ui_high_contrast() else TEAL)
		rw_card(r,c,248)
		if k==i { ui_card_focus(r) }
		number(k+1,r.x+22,r.y+17,1.65,LIGHT)
		list:=echo_links_devices(&s.layout.rooms[k].board)
		for j in 0..<list.n { ui.Draw_Mechanism(list.kinds[j],{r.x+56+f32(j*24),r.y+24},9.6,LIGHT) }
		ui_copy_fit(pack_room_name(&s.layout.rooms[k]),echo_links_title_vi(k),i32(r.x)+155,i32(r.y)+11,23 if ui_large_hud() else 21,LIGHT,379)
		pack_state_icon({r.x+563,r.y+23},st,LIGHT)
		en,vi:=lien_khu_state_copy(st)
		ui_secondary(en,vi,r.x+586,r.y+16,154,1.56,LIGHT)
	}
	state:=pack_ui_state(s,i)
	switch state {
	case .Locked: ui_secondary("Clear the previous room to unlock.","Vượt phòng trước để mở khóa.",445,591,747,1.70,LIGHT)
	case .Cleared: ui_secondary("Cleared. You can replay or practice.","Đã qua. Có thể chơi lại hoặc luyện tập.",445,591,747,1.70,LIGHT)
	case .Ready: ui_secondary("Ready to enter.","Có thể vào phòng.",445,591,747,1.70,LIGHT)
	}
	a,b,key:[26]u8
	out:[128]u8
	move:=fmt.bprintf(out[:],"%s / %s  %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Choose room","Chọn phòng"))
	ui_secondary(move,move,73,651,343,1.61,LIGHT)
	if state!=.Locked {
		rw_key(ui_input_label(.Confirm,key[:]),433,641,104,GOLD)
		ui_secondary("Enter room","Vào phòng",552,653,171,1.62,LIGHT)
		practice:=fmt.bprintf(out[:],"%s / %s",ui_input_label(.Practice,key[:]),ui_words("Practice","Luyện tập"))
		ui_secondary(practice,practice,746,653,232,1.63,LIGHT)
	}
	r:=PACK_UI_BACK
	rw_card(r,LIGHT if ok && rl.CheckCollisionPointRec(p,r) else TEAL,248)
	rw_key(ui_input_label(.Back,key[:]),1011,643,102,TEAL)
	ui_secondary("Back","Quay lại",1124,653,78,1.58,LIGHT)
}
