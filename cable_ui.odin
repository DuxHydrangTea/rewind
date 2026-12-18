package main

import "core:fmt"
import rl "vendor:raylib"

CABLE_UI_COUNT :: 7
CABLE_HUB_RECT :: Rect{755,22,449,57}
CABLE_BACK_RECT :: Rect{983,636,230,48}
CABLE_NAMES_VI :: [CABLE_UI_COUNT]string{"Lên Cáp","Buông Đúng Lúc","Ngã Rẽ","Giữ Cần Gạt","Cầu Hay Cáp","Cú Đáp Thứ Hai","Chuyến Nối Cuối"}
CABLE_TAG_EN :: [CABLE_UI_COUNT]string{"GRIP","RELEASE","FORK","ECHO HELD","TWO ROUTES","SECOND TRY","TRANSFER"}
CABLE_TAG_VI :: [CABLE_UI_COUNT]string{"BÁM CÁP","BUÔNG CÁP","RẼ NHÁNH","BÓNG GIỮ","HAI LỐI","THỬ LẠI","CHUYỂN TUYẾN"}
CABLE_HINT_EN :: [CABLE_UI_COUNT]string{
	"Follow the arrows. Use Interact near the starting reel to grip the cable.",
	"Jump off the line to leave early, or ride to the marked end.",
	"Toggle the lever before boarding. A and B show which endpoint you will ride toward.",
	"Use Interact on the floor selector to leave an echo that holds branch B.",
	"Take the bridge or ride the cable. The two paths are separate.",
	"Missed the landing? Rewind and use the solid echo as a step on the next try.",
	"Check the selected branch, land, and grip the next line from its starting reel.",
}
CABLE_HINT_VI :: [CABLE_UI_COUNT]string{
	"Theo mũi tên. Bấm Tương tác cạnh puli đầu tuyến để bám cáp.",
	"Nhấn Nhảy để rời sớm, hoặc bám tới đầu tuyến có dấu.",
	"Gạt cần trước khi lên cáp. A và B chỉ hai đầu đến khác nhau.",
	"Bấm Tương tác trên bàn đạp để lại bóng giữ nhánh B.",
	"Đi qua cầu hoặc trượt cáp. Hai đường đi tách biệt.",
	"Đáp hụt? Tua lại rồi dùng bóng làm bậc cho lần thử tiếp theo.",
	"Xem nhánh đã chọn, đáp xuống rồi bám từ puli đầu tuyến kế.",
}

cable_picker_move :: proc(selected:int,b:UI_Buttons) -> int { return station_picker_move(selected,b) }
cable_picker_hit :: proc(p:Vec) -> int { return station_picker_hit(p) }
cable_picker_click :: proc() -> int {
	if !rl.IsMouseButtonPressed(.LEFT) { return 0 }
	p,ok:=ui_pointer()
	return cable_picker_hit(p) if ok else 0
}
cable_picker_back :: proc(b:UI_Buttons) -> bool {
	back:=b.back || cable_shortcut()
	if !back && rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		back=ok && station_inside(p,CABLE_BACK_RECT)
	}
	if back { ui_hub_selection=UI_HUB_CABLE }
	return back
}

// Mechanism sketch, not a room map or a prediction of clearance.
cable_preview :: proc(r:Rect,id:int,mini:bool=false) {
	x,y,w,h:=r.x,r.y,r.width,r.height
	if !mini { block(x,y,w,h,CABLE_DARK) }
	start:=Vec{x+w*0.10,y+h*0.31}
	last:=Vec{x+w*0.88,y+h*0.62}
	branch:=id==3 || id==4 || id==7
	if branch { last.y=y+h*0.36 }
	accent:=LIGHT if ui_high_contrast() else TEAL
	if id==5 {
		line(x+w*0.21,y+h*0.81,x+w*0.79,y+h*0.81,2,LIGHT)
		for k in 0..<4 { block(x+w*(0.22+f32(k)*0.17),y+h*0.79,2,h*0.12,LIGHT) }
	}
	if branch {
		b:=Vec{x+w*0.77,y+h*0.79}
		for i in 0..<5 { rl.DrawLineEx(start+(b-start)*(f32(i)/5),start+(b-start)*((f32(i)+0.59)/5),2,alpha(LIGHT,150)) }
		rl.DrawRectangleLinesEx({b.x-3,b.y-3,6,6},1.6,LIGHT)
	}
	rl.DrawLineEx(start,last,2.4,accent)
	d:=cable_unit(last-start)
	for k in 1..=2 { cable_chevron(start+(last-start)*(f32(k)/3),d,max(2,h*0.10),1.5,LIGHT) }
	rl.DrawRing(start,max(1,h*0.105),max(3,h*0.17),0,360,16,LIGHT)
	cable_endpoint_icon(last,false,true,max(3,h*0.13),accent)
	if id==2 || id==6 {
		a:=start+(last-start)*0.61
		b:=a+Vec{w*0.07,h*0.27}
		rl.DrawLineEx(a,b,1.5,LIGHT)
		cable_chevron(b,{0,1},max(2,h*0.09),1.4,LIGHT)
	}
	if id==4 { block(x+w*0.52,y+h*0.90,w*0.15,3,LIGHT) }
	if id==7 { rl.DrawRing({x+w*0.91,y+h*0.83},max(1,h*0.07),max(2,h*0.11),0,360,12,LIGHT) }
}

cable_hub_card :: proc(r:Rect,c:rl.Color) {
	ui_label("CABLE STATION","GA CÁP",r.x+17,r.y+13,1.52,LIGHT)
	ui_label("CTRL+F8","CTRL+F8",r.x+17,r.y+35,1.03,c)
	profile_help_copy("7 ROOMS / CHAPTER FIVE","7 PHÒNG / CHƯƠNG NĂM",i32(r.x)+151,i32(r.y)+19,15,16,c,181)
	cable_preview({r.x+334,r.y+9,98,39},3,true)
}

draw_cable_picker :: proc(g:^Game,selected:int) {
	s:=clamp(selected,1,CABLE_UI_COUNT)
	block(0,0,W,H,alpha(INK,242))
	ui_label("REWIND / CHAPTER FIVE","REWIND / CHƯƠNG NĂM",70,58,2.15,TEAL)
	ui_label("CABLE STATION","GA CÁP",70,106,4.85,LIGHT)
	profile_help_copy("Seven rooms. Read the line before you ride.","Bảy phòng. Xem tuyến trước khi bám cáp.",72,187,22,24,LIGHT,702)
	rw_card({853,61,359,150},TEAL)
	cable_preview({870,77,325,83},s)
	profile_help_copy("Route diagram","Sơ đồ tuyến",872,172,20,22,LIGHT,312)
	p,ok:=ui_pointer()
	at:=cable_picker_hit(p) if ok else 0
	vn,en_tags,vi_tags:=CABLE_NAMES_VI,CABLE_TAG_EN,CABLE_TAG_VI
	for i in 1..=CABLE_UI_COUNT {
		r:=station_card_rect(i)
		c:=GOLD if i==s else (LIGHT if i==at || ui_high_contrast() else TEAL)
		rw_card(r,c)
		if i==s {
			rw_brackets({r.x+5,r.y+5,r.width-10,r.height-10},LIGHT)
			block(r.x+7,r.y+19,3,r.height-38,c)
		}
		number(i,r.x+19,r.y+18,2.11,c)
		cable_preview({r.x+155,r.y+15,98,37},i,true)
		profile_help_copy(cable_title(i),vn[i-1],i32(r.x)+17,i32(r.y)+64,19,21,LIGHT,234)
		ui_label(en_tags[i-1],vi_tags[i-1],r.x+17,r.y+101,1.26,c)
	}
	en,vi:=CABLE_HINT_EN,CABLE_HINT_VI
	rw_card({68,536,1144,71},TEAL,249)
	profile_help_copy(en[s-1],vi[s-1],88,557,23,24,LIGHT,1100)
	left,right,confirm,back,practice:[24]u8
	out:[132]u8
	entry:=fmt.bprintf(out[:],"%s / %s: %s",ui_input_label(.Left,left[:]),ui_input_label(.Right,right[:]),ui_words("Choose room","Chọn phòng"))
	profile_help_copy(entry,entry,72,651,19,21,LIGHT,445)
	rw_key(ui_input_label(.Confirm,confirm[:]),537,642,100,GOLD)
	ui_label("ENTER ROOM","VÀO PHÒNG",651,652,1.30,LIGHT)
	rw_key(ui_input_label(.Practice,practice[:]),756,642,86,TEAL)
	ui_label("PRACTICE","TẬP THỬ",852,652,1.19,LIGHT)
	tint:=LIGHT if ok && station_inside(p,CABLE_BACK_RECT) else TEAL
	rw_card(CABLE_BACK_RECT,tint)
	rw_key(ui_input_label(.Back,back[:]),995,646,96,tint)
	ui_label("BACK","QUAY LẠI",1111,655,1.39,tint)
}
