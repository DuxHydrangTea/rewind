package main

import "core:fmt"
import rl "vendor:raylib"

WATER_ROOM_VI :: [7]string{
	"BỜ NƯỚC CẠN","DÒNG NƯỚC NGƯỢC","TÚI KHÍ","BẬC BÓNG NỔI",
	"VAN DÂNG NƯỚC","DƯỚI MẶT NƯỚC","CỬA TRIỀU",
}
WATER_ROOM_TAG_EN :: [7]string{"WADE","CURRENT","BREATHE","FLOAT","VALVE","DIVE","COMBINE"}
WATER_ROOM_TAG_VI :: [7]string{"LỘI NƯỚC","DÒNG CHẢY","THỞ","BÓNG NỔI","VAN","LẶN","PHỐI HỢP"}
WATER_ROOM_HINT_EN :: [7]string{
	"Read the bank edge. Wade across the shallow pool, then climb ashore.",
	"Arrows mark the current. Notice the different paths over and through the water.",
	"Raise your head into the air pocket to refill before crossing the next pool.",
	"A buoy marks water that carries your solid echo. Use the echo as a step.",
	"Turn the valve. Read the rising line before swimming to the high bank.",
	"Air is finite. Your echo stays when you rewind and can become a floating step.",
	"Raise the water, ride its current and use a floating echo to reach the high exit.",
}
WATER_ROOM_HINT_VI :: [7]string{
	"Nhìn mép bờ. Lội qua chỗ cạn rồi leo lên bờ bên kia.",
	"Mũi tên chỉ dòng chảy. So sánh lối qua nước và lối trên cao.",
	"Ngẩng đầu lên túi khí để thở trước khi băng qua bể kế tiếp.",
	"Phao đánh dấu nơi bóng có thể nổi. Hãy đứng lên bóng để leo.",
	"Mở van. Nhìn mực nước dâng rồi bơi tới bờ cao.",
	"Khí có hạn. Khi tua, bóng vẫn ở lại và có thể làm bậc nổi.",
	"Dâng nước, theo dòng rồi dùng bóng nổi để lên cửa thoát.",
}
WATER_BACK_RECT :: Rect{979,635,235,49}

water_picker_move :: proc(i:int,b:UI_Buttons) -> int { return station_picker_move(i,b) }
water_picker_hit :: proc(p:Vec) -> int { return station_picker_hit(p) }
water_picker_click :: proc() -> int {
	if !rl.IsMouseButtonPressed(.LEFT) { return 0 }
	p,ok:=ui_pointer()
	return water_picker_hit(p) if ok else 0
}
water_back_requested :: proc(b:UI_Buttons) -> bool {
	back:=b.back || water_shortcut()
	if !back && rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		back=ok && station_inside(p,WATER_BACK_RECT)
	}
	if back {
		ui_hub_selection=UI_HUB_WATER
		ui_sound_click()
	}
	return back
}

// Deliberately an illustration, not a tiny room map. Outlined current marks,
// stepped white banks and open air make the mechanic readable in grayscale.
water_mini_section :: proc(r:Rect,id:int) {
	x,y,w,h:=r.x,r.y,r.width,r.height
	c:=LIGHT if ui_high_contrast() else WATER_LINE
	block(x,y,w,h,WATER_ARCH)
	bank_y:=y+h*0.32
	surface:=y+h*0.53
	bank_w:=w*0.21
	block(x,surface,w,h-(surface-y),WATER_STEEL)
	line(x,surface,x+w,surface,1.5,c)
	for i in 0..<6 {
		xx:=x+w*(0.24+f32(i)*0.09)
		line(xx,surface+h*0.10,xx+w*0.052,surface+h*0.10,1,c)
	}
	block(x,bank_y,bank_w,h*0.68,INK)
	block(x,bank_y,bank_w,2,LIGHT)
	right_y:=y+h*0.15
	block(x+w-bank_w,right_y,bank_w,h*0.85,INK)
	block(x+w-bank_w,right_y,bank_w,2,LIGHT)
	if id==1 {
		// Room one is calm. A pair of boot prints above the shallow line
		// teaches wading without falsely previewing a current.
		block(x+w*0.42,surface-4,w*0.074,3,c)
		block(x+w*0.56,surface-6,w*0.074,3,c)
	} else if id==2 {
		water_draw_arrow({x+w*0.40,y+h*0.78},{1,0},w*0.15,1.7,c)
		water_draw_arrow({x+w*0.61,y+h*0.78},{-1,0},w*0.15,1.7,c)
	} else if id==3 {
		line(x+w*0.42,y+h*0.24,x+w*0.57,y+h*0.24,1.5,c)
		line(x+w*0.45,y+h*0.33,x+w*0.54,y+h*0.33,1,c)
	} else if id==4 || id==6 {
		rl.DrawRing({x+w*0.50,surface},h*0.08,h*0.11,0,360,14,c)
		block(x+w*0.57,surface-3,w*0.13,3,c)
	} else if id>=5 {
		p:=Vec{x+w*0.52,y+h*0.34}
		rl.DrawRing(p,h*0.11,h*0.15,0,360,16,GOLD)
		line(p.x-h*0.11,p.y,p.x+h*0.11,p.y,2,GOLD)
		line(p.x,p.y-h*0.11,p.x,p.y+h*0.11,2,GOLD)
	}
}

water_picker_controls :: proc(p:Vec,valid:bool) {
	a,b,c,d:[26]u8
	out:[128]u8
	s:=fmt.bprintf(out[:],"%s / %s: %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Choose room","Chọn phòng"))
	ui_copy(s,s,70,651,19,LIGHT)
	rw_key(ui_input_label(.Confirm,c[:]),543,642,96,GOLD)
	ui_label("ENTER ROOM","VÀO PHÒNG",655,651,1.45,LIGHT)
	color:=LIGHT if valid && station_inside(p,WATER_BACK_RECT) else TEAL
	rw_card(WATER_BACK_RECT,color)
	rw_key(ui_input_label(.Back,d[:]),990,646,96,color)
	ui_label("BACK","QUAY LẠI",1110,655,1.44,color)
}

draw_water_picker :: proc(g:^Game,selected:int) {
	s:=clamp(selected,1,WATER_COUNT)
	block(0,0,W,H,alpha(INK,238))
	ui_label("REWIND / CHAPTER THREE","REWIND / CHƯƠNG BA",69,62,2.05,WATER_LINE)
	ui_label("TIDE STATION","TRẠM THỦY TRIỀU",69,105,5.15,LIGHT)
	ui_copy("Seven rooms. Read the tide before taking the next step.",
		"Bảy phòng. Đọc mực nước trước khi bước tiếp.",70,188,24 if ui_large_hud() else 21,LIGHT)
	rw_card({850,62,363,147},WATER_LINE)
	water_mini_section({872,81,318,78},s)
	ui_copy("How this room works","Cơ chế của phòng",870,174,22 if ui_large_hud() else 19,LIGHT)
	p,valid:=ui_pointer()
	hover:=water_picker_hit(p) if valid else 0
	vnames,et,vt:=WATER_ROOM_VI,WATER_ROOM_TAG_EN,WATER_ROOM_TAG_VI
	for i in 1..=WATER_COUNT {
		r:=station_card_rect(i)
		c:=GOLD if i==s else (LIGHT if i==hover else WATER_LINE)
		rw_card(r,c)
		if i==s { rl.DrawRectangleRoundedLinesEx({r.x+3,r.y+3,r.width-6,r.height-6},0.13,6,2,GOLD) }
		number(i,r.x+20,r.y+19,2.1,c)
		water_mini_section({r.x+172,r.y+15,81,28},i)
		ui_copy(water_title(i),vnames[i-1],i32(r.x)+17,i32(r.y)+58,21 if ui_large_hud() else 18,LIGHT)
		ui_label(et[i-1],vt[i-1],r.x+18,r.y+96,1.38,c)
	}
	eh,vh:=WATER_ROOM_HINT_EN,WATER_ROOM_HINT_VI
	rw_card({68,536,1145,70},WATER_LINE)
	ui_copy(eh[s-1],vh[s-1],87,560,22 if ui_large_hud() else 19,LIGHT)
	water_picker_controls(p,valid)
}

water_hub_card :: proc(r:Rect,c:rl.Color) {
	ui_label("TIDE STATION","TRẠM THỦY TRIỀU",r.x+18,r.y+21,1.7,LIGHT)
	ui_copy("Seven rooms  |  Chapter three","Bảy phòng  |  Chương ba",i32(r.x)+18,i32(r.y)+47,18,c)
	ui_label("CTRL+F5","CTRL+F5",r.x+18,r.y+77,1.1,GOLD)
	water_mini_section({r.x+270,r.y+15,r.width-285,r.height-31},5)
}

water_hint_tier :: proc(depth:int,vi:bool) -> string {
	en:=[3]string{"The air meter only falls below the surface.", "Use current arrows or hold Jump to rise toward a pocket.", "Valves change the level. Marked basins can lift solid echoes."}
	vi_text:=[3]string{"Thanh khí chỉ cạn khi đầu chìm dưới nước.", "Thử đi theo dòng hoặc giữ nút nhảy để nổi lên túi khí.", "Van đổi mực nước. Bể được đánh dấu có thể nâng bóng rắn."}
	i:=clamp(depth-1,0,2)
	return vi_text[i] if vi else en[i]
}
