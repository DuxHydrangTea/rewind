package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

LIEN_KHU_HUB :: Rect{573,91,155,114}

lien_khu_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,LIEN_KHU_HUB)
}

draw_lien_khu_hub_link :: proc() {
	r:=LIEN_KHU_HUB
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else TEAL
	rw_card(r,c,248)
	if hover { ui_card_focus(r) }
	ui_copy_fit("District Links","Liên Khu",i32(r.x)+13,i32(r.y)+14,25,LIGHT,130)
	ui_secondary("Seven rooms","Bảy phòng",r.x+14,r.y+48,128,1.63,c)
	ui.Draw_Mechanism(.Water,{r.x+108,r.y+62},9,c)
	ui.Draw_Mechanism(.Cable,{r.x+126,r.y+63},8,c)
	rw_key("CTRL+F9",r.x+14,r.y+75,123,c)
}

Lien_Khu_Room_Art :: struct {
	name_vi,family_en,family_vi:string,
	motifs:[3]ui.Mechanism_Icon,
	count:int,
}

LIEN_KHU_ROOMS_ART :: [PACK_ROOMS]Lien_Khu_Room_Art{
	{"","Wind + cable","Gió + dây cáp",{.Wind,.Cable,.Wind},2},
	{"","Cable + water","Dây cáp + nước",{.Cable,.Water,.Wind},2},
	{"","Conveyor + timing","Băng tải + nhịp",{.Belt,.Rhythm,.Wind},2},
	{"","Valve + brake","Van nước + phanh",{.Valve,.Brake,.Wind},2},
	{"","Cable + timing","Dây cáp + nhịp",{.Cable,.Rhythm,.Wind},2},
	{"","Cable + water","Dây cáp + nước",{.Cable,.Water,.Wind},2},
	{"","Wind + cable + timing","Gió + dây cáp + nhịp",{.Wind,.Cable,.Rhythm},3},
}

lien_khu_room_art :: proc(i:int) -> Lien_Khu_Room_Art {
	rows,names:=LIEN_KHU_ROOMS_ART,LIEN_KHU_VI
	x:=clamp(i,0,len(names)-1)
	out:=rows[x]
	out.name_vi=names[x]
	return out
}

lien_khu_pack_state :: proc(s:^Pack_Session,i:int) -> Pack_UI_State { return pack_ui_state(s,i) }

lien_khu_state_copy :: proc(st:Pack_UI_State) -> (string,string) {
	switch st {
	case .Ready: return "Ready","Đã mở"
	case .Locked: return "Locked","Đã khóa"
	case .Cleared: return "Cleared","Đã qua"
	}
	return "",""
}

draw_lien_khu_legend :: proc(s:^Pack_Session,i:int) {
	rw_card({72,145,347,429},TEAL,248)
	ui_label("Mechanism key","Ký hiệu thiết bị",92,169,2.30,LIGHT)
	ui_copy_fit("Only an overview. No route spoilers.","Chỉ xem cơ chế, không lộ đường giải.",92,206,19,LIGHT,311)
	marks:=[7]ui.Mechanism_Icon{.Wind,.Water,.Valve,.Cable,.Belt,.Rhythm,.Brake}
	names:=[7]string{"Wind","Water","Valve","Cable","Conveyor","Timing","Brake"}
	localized:=[7]string{"Gió","Nước","Van nước","Dây cáp","Băng tải","Nhịp","Phanh"}
	for j in 0..<len(marks) {
		x,y:=f32(91+(j%2)*157),f32(250+(j/2)*56)
		rw_card({x,y,148,46},TEAL,248)
		ui.Draw_Mechanism(marks[j],{x+21,y+23},11,LIGHT)
		ui_secondary(names[j],localized[j],x+42,y+17,96,1.56,LIGHT)
	}
	room:=lien_khu_room_art(i)
	ui_secondary(room.family_en,room.family_vi,92,485,309,1.68,LIGHT)
	buf:[72]u8
	closed:=0
	for j in 0..<pack_picker_count(s) { if s.cleared[j] { closed+=1 } }
	line:=fmt.bprintf(buf[:],"%d / %d %s",closed,pack_picker_count(s),ui_words("cleared","đã qua"))
	ui_secondary(line,line,92,529,309,1.63,TEAL)
}

draw_lien_khu_room :: proc(s:^Pack_Session,i:int,active,hover:bool) {
	r:=pack_room_row(i)
	room:=lien_khu_room_art(i)
	state:=lien_khu_pack_state(s,i)
	c:=GOLD if active else (LIGHT if hover || ui_high_contrast() else TEAL)
	rw_card(r,c,246)
	if active { ui_card_focus(r) }
	number(i+1,r.x+23,r.y+17,1.64,LIGHT)
	for k in 0..<room.count {
		ui.Draw_Mechanism(room.motifs[k],{r.x+57+f32(k*28),r.y+24},10,c)
	}
	n:=pack_room_name(&s.layout.rooms[i])
	ui_copy_fit(n,room.name_vi,i32(r.x)+154,i32(r.y)+13,24 if ui_large_hud() else 22,LIGHT,384)
	pack_state_icon({r.x+567,r.y+23},state,LIGHT)
	en,vi:=lien_khu_state_copy(state)
	ui_secondary(en,vi,r.x+592,r.y+16,154,1.56,LIGHT)
}

draw_lien_khu_cover :: proc(g:^Game,selected:int) {
	s:=g.pack
	n:=pack_picker_count(s)
	if n<=0 { return }
	i:=clamp(selected,0,n-1)
	block(0,0,W,H,alpha(INK,242))
	ui_label("District Links","Liên Khu",72,64,4.3,LIGHT)
	ui_copy_fit("Optional pack / Seven rooms and their devices","Chương tùy chọn / Bảy phòng và các thiết bị",73,111,22,TEAL,610)
	draw_lien_khu_legend(s,i)
	pos,ok:=ui_pointer()
	hover:=pack_picker_hit(s,pos) if ok else -1
	for j in 0..<n { draw_lien_khu_room(s,j,j==i,j==hover) }
	st:=lien_khu_pack_state(s,i)
	if st==.Locked {
		ui_secondary("Clear the preceding room to unlock.","Vượt phòng trước để mở khóa.",445,588,735,1.76,LIGHT)
	} else if st==.Cleared {
		ui_secondary("Cleared. Play again or practice.","Đã qua. Có thể chơi lại hoặc luyện tập.",445,588,735,1.76,LIGHT)
	} else { ui_secondary("Ready to enter.","Có thể vào phòng.",445,588,735,1.76,LIGHT) }
	a,b,confirm,back,practice:[30]u8
	text:[118]u8
	choose:=fmt.bprintf(text[:],"%s / %s  %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Choose room","Chọn phòng"))
	ui_secondary(choose,choose,74,651,350,1.63,LIGHT)
	if st!=.Locked {
		rw_key(ui_input_label(.Confirm,confirm[:]),433,641,104,GOLD)
		ui_secondary("Enter room","Vào phòng",550,653,190,1.64,LIGHT)
		cap:=fmt.bprintf(text[:],"%s / %s",ui_input_label(.Practice,practice[:]),ui_words("Practice","Luyện tập"))
		ui_secondary(cap,cap,745,653,236,1.64,LIGHT)
	}
	r:=PACK_UI_BACK
	c:=LIGHT if ok && rl.CheckCollisionPointRec(pos,r) else TEAL
	rw_card(r,c,248)
	rw_key(ui_input_label(.Back,back[:]),1011,643,102,c)
	ui_secondary("Back","Quay lại",1124,653,78,1.58,LIGHT)
}

Lien_Khu_Action_Copy :: struct {en,vi:string,icon:ui.Mechanism_Icon}

lien_khu_action_copy :: proc(kind:Mixed_Kind) -> Lien_Khu_Action_Copy {
	switch kind {
	case .None: return {}
	case .Rhythm_Switch: return {"Shift the timing phase","Đổi pha thiết bị",.Rhythm}
	case .Rhythm_Brake: return {"Leave an echo on the brake","Để bóng giữ phanh",.Brake}
	case .Water_Valve: return {"Turn the water valve","Gạt van nước",.Valve}
	case .Water_Float: return {"Leave a floating echo","Để lại bóng nổi",.Water}
	case .Belt_Echo: return {"Leave an echo on the belt","Để bóng lên băng tải",.Belt}
	case .Cable_Release: return {"Release the cable","Buông dây cáp",.Cable}
	case .Cable_Switch: return {"Switch the cable branch","Đổi nhánh cáp",.Switch}
	case .Cable_Attach: return {"Grip the cable","Bám dây cáp",.Cable}
	case .Cable_Selector: return {"Leave an echo on the selector","Để bóng giữ bàn đạp",.Plate}
	case .Workshop_Switch: return {"Open the workshop gate","Mở cổng xưởng",.Switch}
	case .Trace_Console: return {"Play trace","Phát dấu vọng",.Trace}
	}
	return {}
}

lien_khu_focus_rect :: proc(g:^Game) -> Rect {
	y:=f32(130)
	if g.water.layout.basin_count>0 { y+=88 }
	if g.rhythm.layout.group_count>0 { y+=88 }
	return {852,y,371,64}
}

// Never infer a near device separately from the actual arbiter. No card or
// badge at all if that immutable query says no gameplay action can win.
draw_lien_khu_focus :: proc(g:^Game) {
	if !g.mixed.enabled || g.mode!=.Play { return }
	t:=mixed_pick(g)
	if t.kind==.None { return }
	cue:=lien_khu_action_copy(t.kind)
	r:=lien_khu_focus_rect(g)
	rw_card(r,TEAL,253)
	key:[30]u8
	rw_key(ui_input_label(.Action,key[:]),r.x+12,r.y+18,65,GOLD)
	ui.Draw_Mechanism(cue.icon,{r.x+98,r.y+32},15,LIGHT)
	ui_secondary("Focused device","Đang chọn thiết bị",r.x+125,r.y+10,232,1.53,TEAL)
	ui_copy_fit(cue.en,cue.vi,i32(r.x)+125,i32(r.y)+33,21 if ui_large_hud() else 19,LIGHT,231)
	p:=t.anchor-Vec{ui_room_scroll(g),0}
	if t.kind!=.Cable_Release && p.x>23 && p.x<W-23 && p.y>96 && p.y<H-30 {
		ui.Draw_Focus({p.x-21,p.y-22,42,44},LIGHT,INK)
	}
}
