package main

import "core:fmt"
import rl "vendor:raylib"

STATION_SELECT_COUNT :: 7
STATION_BACK_BOX :: Rect{1009,636,205,48}

// The picker owns geometry, not progress. Selection/room launch remain with main.
station_card_rect :: proc(i:int) -> Rect {
	if i<=4 { return {68+f32(i-1)*286,245,270,128} }
	return {211+f32(i-5)*286,385,270,128}
}

station_inside :: proc(p:Vec,r:Rect) -> bool {
	return p.x>=r.x && p.x<r.x+r.width && p.y>=r.y && p.y<r.y+r.height
}

station_picker_hit :: proc(p:Vec) -> int {
	for i in 1..=STATION_SELECT_COUNT {
		if station_inside(p,station_card_rect(i)) { return i }
	}
	return 0
}

station_picker_click :: proc() -> int {
	if !rl.IsMouseButtonPressed(.LEFT) { return 0 }
	p,ok:=ui_pointer()
	return station_picker_hit(p) if ok else 0
}

station_picker_move :: proc(selected:int,buttons:UI_Buttons) -> int {
	i:=clamp(selected,1,STATION_SELECT_COUNT)
	if buttons.up || buttons.down {
		if i<=4 { return min(STATION_SELECT_COUNT,i+4) }
		return i-4
	}
	d:=int(buttons.right)-int(buttons.left)
	return 1+(i-1+d+STATION_SELECT_COUNT)%STATION_SELECT_COUNT
}

station_hub_select :: proc() { ui_hub_selection=UI_HUB_COUNT-1 }

station_back_requested :: proc(buttons:UI_Buttons) -> bool {
	back:=buttons.back || rl.IsKeyPressed(.F12)
	if rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		back=back || (ok && station_inside(p,STATION_BACK_BOX))
	}
	if back { station_hub_select(); ui_sound_click() }
	return back
}

STATION_NAMES_VI :: [STATION_SELECT_COUNT]string{
	"ĐỌC HƯỚNG GIÓ","LUỒNG GIÓ NÂNG","BỤC SẮP GÃY","BẬC THỀM TỪ BÓNG","BĂNG CHUYỀN ĐẦU","CHUYỂN BÓNG","THỬ THÁCH GA GIÓ",
}

STATION_TAGS_EN :: [STATION_SELECT_COUNT]string{
	"DIRECTION","LIFT","CRACKS","ECHO BRIDGE","HERO ONLY","ECHO CARGO","COMBINATION",
}
STATION_TAGS_VI :: [STATION_SELECT_COUNT]string{
	"HƯỚNG GIÓ","NÂNG NGƯỜI","VẾT NỨT","CẦU TỪ BÓNG","CHỈ NGƯỜI","CHỞ BÓNG","KẾT HỢP",
}
STATION_HINTS_EN :: [STATION_SELECT_COUNT]string{
	"Watch the arrows. A sideways gust moves you while you are in the air.",
	"Enter the updraft to gain height. Leave it before you cross the far ledge.",
	"The cracked ledge gives you time to jump. Its marks show how much is left.",
	"If the ledge falls, the low basin can hold an echo for your return.",
	"The round mask means this belt moves the player, not the echoes.",
	"The diamond means this belt also moves echoes. Interact to leave one on it.",
	"Read the arrows, rails and cracks separately. Use them together to reach the exit.",
}
STATION_HINTS_VI :: [STATION_SELECT_COUNT]string{
	"Nhìn mũi tên. Gió ngang đẩy bạn khi đang ở trên không.",
	"Vào luồng gió lên để lấy độ cao. Rời luồng trước khi qua bậc phía xa.",
	"Bậc có vết nứt cho bạn thời gian nhảy. Nhìn vết nứt để biết còn bao lâu.",
	"Nếu bục sụp, để bóng ở hố thấp làm bậc cho lần trở lại.",
	"Mặt nạ tròn: băng chỉ đẩy người chơi, không đẩy bóng.",
	"Hình thoi: băng còn chở bóng. Bấm tương tác để để lại bóng trên đó.",
	"Đọc riêng hướng gió, ray và vết nứt; rồi phối hợp chúng để đến đích.",
}

station_pick_hint :: proc(i:int,vi:bool) -> string {
	index:=clamp(i,1,STATION_SELECT_COUNT)-1
	en,vn:=STATION_HINTS_EN,STATION_HINTS_VI
	return vn[index] if vi else en[index]
}

draw_station_picker :: proc(g:^Game,selected:int) {
	s:=clamp(selected,1,STATION_SELECT_COUNT)
	rl.DrawRectangleGradientV(0,0,W,H,alpha(INK,192),alpha(INK,247))
	ui_label("REWIND / CHAPTER TWO","REWIND / CHƯƠNG HAI",68,64,2.1,TEAL)
	ui_label("WIND STATION","GA GIÓ",68,103,7.8,LIGHT)
	ui_copy("Seven rooms. Learn the wind, read the cracks and ride the belts.",
		"Bảy phòng. Đọc hướng gió, nhìn vết nứt và đi theo băng chuyền.",70,190,23,LIGHT)
	p,ok:=ui_pointer()
	hover:=station_picker_hit(p) if ok else 0
	for i in 1..=STATION_SELECT_COUNT { station_room_card(i,i==s,i==hover) }
	rw_card({68,537,1144,69},TEAL,247)
	ui_copy(station_pick_hint(s,false),station_pick_hint(s,true),87,560,22,LIGHT)
	station_picker_controls(p,ok)
}

station_room_card :: proc(i:int,selected,hover:bool) {
	r:=station_card_rect(i)
	c:=GOLD if selected else TEAL
	if hover && !selected { c=LIGHT }
	rw_card(r,c)
	if selected { rl.DrawRectangleRoundedLinesEx({r.x+3,r.y+3,r.width-6,r.height-6},0.13,6,2,GOLD) }
	number(i,r.x+19,r.y+18,2.4,c)
	titles,tags,vi:=STATION_NAMES_VI,STATION_TAGS_EN,STATION_TAGS_VI
	// EN names are the actual stage names used by the game state.
	ui_copy(wind_title(i),titles[i-1],i32(r.x)+16,i32(r.y)+57,19,LIGHT)
	ui_label(tags[i-1],vi[i-1],r.x+16,r.y+96,1.35,c)
	station_picker_icon(i,{r.x+224,r.y+25},c)
}

station_picker_controls :: proc(p:Vec,valid:bool) {
	a,b,c,d:[25]u8
	out:[128]u8
	s:=fmt.bprintf(out[:],"%s / %s: %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Pick a room","Chọn phòng"))
	ui_copy(s,s,71,653,18,LIGHT)
	rw_key(ui_input_label(.Confirm,c[:]),553,642,96,GOLD)
	ui_label("ENTER ROOM","VÀO PHÒNG",664,651,1.35,LIGHT)
	color:=LIGHT if valid && station_inside(p,STATION_BACK_BOX) else TEAL
	rw_card(STATION_BACK_BOX,color)
	rw_key(ui_input_label(.Back,d[:]),1019,646,96,color)
	ui_label("BACK","QUAY LẠI",1130,655,1.34,color)
}

station_picker_icon :: proc(i:int,p:Vec,c:rl.Color) {
	switch i {
	case 1: station_arrow(p,{1,0},28,c)
	case 2: station_arrow(p,{0,-1},27,c)
	case 3: station_crack(p,14,1,c)
	case 4: station_crack(p-Vec{11,0},12,1,c); station_belt_badge(p+Vec{10,5},true,c,0.56)
	case 5: station_belt_badge(p,false,c,0.7)
	case 6: station_belt_badge(p,true,c,0.7)
	case 7:
		station_arrow(p+Vec{-12,0},{0,-1},21,c)
		station_crack(p+Vec{10,-5},12,1,c)
	}
}

STATION_HINT_STEPS_EN :: [STATION_SELECT_COUNT][2]string{
	{"The arrows show which way air moves.","Jump into the rightward field. It moves you while you are airborne."},
	{"This shaft really goes up.","Three arrows mean strong wind. Start your jump inside the column."},
	{"That platform looks different before you touch it.","The first touch starts a timer. Longer cracks mean less time left."},
	{"The broken ledge is not restored by rewinding.","The lower basin is a place to leave a solid echo for your return."},
	{"Watch your feet when standing still.","The round mask is a player-only belt. Echoes stay put."},
	{"The diamond is cargo, not a hazard.","Use Interact while standing on the marked belt to leave a riding echo."},
	{"This room combines the three signs you have learned.","Use the wind to reach the ledge; cross it before the cracks fill."},
}
STATION_HINT_STEPS_VI :: [STATION_SELECT_COUNT][2]string{
	{"Mũi tên cho biết không khí thổi về phía nào.","Nhảy vào vùng gió sang phải. Gió đẩy bạn khi đang ở trên không."},
	{"Luồng trong giếng này thổi lên trên.","Ba mũi tên là gió mạnh. Bắt đầu nhảy ngay trong cột gió."},
	{"Bục này khác các bục đá ngay cả trước khi bạn chạm.","Chạm lần đầu để bắt đầu đếm. Vết nứt dài báo sắp sập."},
	{"Tua lại không làm bục đã sập xuất hiện trở lại.","Có thể để bóng rắn ở hố thấp làm bậc cho lượt sau."},
	{"Đứng yên và nhìn chân bạn di chuyển.","Mặt nạ tròn chỉ băng đẩy người. Bóng đứng yên."},
	{"Hình thoi báo chở bóng, không phải bẫy.","Đứng trên băng có dấu rồi bấm tương tác để lại bóng đi cùng băng."},
	{"Phòng này kết hợp ba ký hiệu đã học.","Dùng gió để lên bục; qua trước khi vết nứt lan hết."},
}

station_hint_tier :: proc(i,depth:int,vi:bool) -> string {
	if depth<1 { return "" }
	if depth>=3 { return station_pick_hint(i,vi) }
	id:=clamp(i,1,STATION_SELECT_COUNT)-1
	en,vn:=STATION_HINT_STEPS_EN,STATION_HINT_STEPS_VI
	return vn[id][depth-1] if vi else en[id][depth-1]
}
