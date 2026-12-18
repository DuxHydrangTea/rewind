package main

import rl "vendor:raylib"
import "core:unicode"
import "core:fmt"

// Original pixel strokes over the same programmatic font as the EN UI.
// Input is NFC (precomposed) Vietnamese built-in strings. No font files.
UI_VI_GROUPS :: [?]string{
	"AÀÁẢÃẠ","ĂẰẮẲẴẶ","ÂẦẤẨẪẬ",
	"EÈÉẺẼẸ","ÊỀẾỂỄỆ",
	"IÌÍỈĨỊ","OÒÓỎÕỌ","ÔỒỐỔỖỘ","ƠỜỚỞỠỢ",
	"UÙÚỦŨỤ","ƯỪỨỬỮỰ","YỲÝỶỸỴ",
}
UI_VI_BASE :: [?]u8{'A','A','A','E','E','I','O','O','O','U','U','Y'}
UI_VI_SHAPE :: [?]u8{0,1,2,0,2,0,0,2,3,0,3,0}

ui_vi_parts :: proc(r:rune) -> (u8,u8,u8) {
	u:=unicode.to_upper(r)
	if u=='Đ' { return 'D',4,0 }
	groups,bases,shapes:=UI_VI_GROUPS,UI_VI_BASE,UI_VI_SHAPE
	for word,i in groups {
		n:u8
		for cp in word {
			if cp==u { return bases[i],shapes[i],n }
			n+=1
		}
	}
	if u>0 && u<127 { return u8(u),0,0 }
	return ' ',0,0
}

ui_vi_sign :: proc(x,y,s:f32, shape,tone:u8,c:rl.Color) {
	switch shape {
	case 1:
		block(x+s,y-3*s,s,s,c); block(x+2*s,y-2*s,2*s,s,c); block(x+4*s,y-3*s,s,s,c)
	case 2:
		block(x+2*s,y-3*s,s,s,c); block(x+s,y-2*s,s,s,c); block(x+3*s,y-2*s,s,s,c)
	case 3:
		block(x+4*s,y-s,1.6*s,s,c); block(x+5*s,y-2*s,s,s,c)
	case 4:
		block(x-s,y+3*s,3.5*s,s,c)
	}
	d:=y-2*s
	if shape==1 || shape==2 { d=y-5.3*s }
	switch tone {
	case 1: block(x+s,d-s,s,s,c); block(x+2*s,d,s,s,c)
	case 2: block(x+2*s,d,s,s,c); block(x+3*s,d-s,s,s,c)
	case 3: block(x+2*s,d-2*s,2*s,s,c); block(x+4*s,d-s,s,s,c); block(x+3*s,d,s,s,c)
	case 4: block(x+s,d-s,2*s,s,c); block(x+3*s,d,2*s,s,c); block(x+5*s,d-s,s,s,c)
	case 5: block(x+2*s,y+8*s,s,s,c)
	}
}

ui_vi_draw :: proc(text:string,x,y,s:f32,c:rl.Color) {
	d:=x
	for r in text {
		base,shape,tone:=ui_vi_parts(r)
		if base=='|' { block(d+s*2,y-s,s,9*s,c) }
		else if base=='%' {
			block(d,y,s,2*s,c)
			block(d+4*s,y+5*s,s,2*s,c)
			line(d,y+7*s,d+5*s,y,s,c)
		}
		else { glyph(base,d,y,s,c) }
		ui_vi_sign(d,y,s,shape,tone,c)
		d+=7*s
	}
}

ui_words :: proc(en,vi:string) -> string { return vi if ui_settings().vietnamese else en }

ui_label :: proc(en,vi:string,x,y,s:f32,c:rl.Color) {
	if ui_settings().vietnamese { ui_vi_draw(vi,x,y,s,c) }
	else { label(en,x,y,s,c) }
}

ui_copy :: proc(en,vi:string,x,y,size:i32,c:rl.Color) {
	if ui_settings().vietnamese { ui_vi_draw(vi,f32(x),f32(y)+f32(size)*0.17,f32(size)*0.081,c) }
	else { rw_text(en,x,y,size,c) }
}

ui_setting_names_vi :: [?]string{
	"Vùng chết cần analog","Giảm chuyển động","HUD lớn","Tương phản cao","Đường nhảy trợ giúp",
	"Bố trí một tay","Ngôn ngữ","Đặt lại bàn phím","Đặt lại tay cầm","Đặt lại trợ năng","Đặt lại ngôn ngữ",
	"HUD gọn","Tắt chớp sáng","Âm lượng chính","Âm giao diện","Âm hiệu ứng game","Đặt lại âm thanh",
	"Biểu đồ thời gian khung","So sánh thấp / đầy đủ","Giới hạn FPS cửa sổ","Mật độ hạt","Thị sai nền","Xuất báo cáo cục bộ",
}
UI_ACTIONS_VI :: [UI_Action]string{
	.Left="Sang trái",.Right="Sang phải",.Jump="Nhảy / bỏ qua",.Action="Tương tác",
	.Push="Đẩy nhẹ",.Pause="Tạm dừng",.Confirm="Xác nhận / bỏ qua",
	.Practice="Luyện tập",.Back="Quay lại",.Hint="Gợi ý",.Reset="Chơi lại",
}

UI_HINTS_VI :: [5][3]string{
	{"Bục đá đầu tiên cao hơn tầm nhảy của bạn.","Chạm gai để lại một bóng rắn trước khi tua lại.","Để bóng sát chân bục rồi đứng lên bóng để nhảy."},
	{"Công tắc gần đó thay đổi lối giữa hai bục.","Mở cầu bằng nút tương tác. Tua ngược không đóng lại.","Mở cầu trước, rồi dùng bãi gai để tạo bậc bóng."},
	{"Phà có thể chở cả bóng.","Tương tác trên phà để lại bóng. Bóng thứ hai giữ bàn đạp.","Đặt bóng lên bàn đạp gần gai để giữ cổng mở khi leo."},
	{"Tìm lối khác trước khi mất mạng ở đường dưới.","Đi đường dưới đến công tắc để mở phà trên.","Bật công tắc, rồi nhảy lên phà trên khi nó đi qua."},
	{"Đọc nhịp tia và bàn đạp như hai tín hiệu riêng.","Bóng chặn tia. Bàn đạp ngắt tia thêm lần nữa sau một nhịp.","Đặt bóng ở tia hoặc ở bàn đạp. Qua khi tia tắt."},
}
UI_ANNEX_HINTS_VI :: [3][3]string{
	{"Thang nâng chạy nhờ trọng lượng.","Ô tối là chỗ đặt dấu. Hãy bấm nút tương tác.","Đặt bóng lên dấu, rồi đi thang đối trọng."},
	{"Hai đầu nối cần một bóng bắc cầu.","Cần gạt chuyển bóng trên ray. Có thể nhảy xuyên từ dưới lên.","Đặt bóng, kéo tới giữa hai đầu nối rồi đáp xuống mặt trên."},
	{"Cổng về nằm ở điểm xuất phát. Xem nó cần gì trước.","Bóng ở gương cấp nguồn cho đệm bật và trường đảo trọng lực.","Chạm trạm tiếp điện trên trần rồi dùng lại bóng làm cầu trở về."},
}
UI_GENERIC_HINTS_VI :: [3]string{
	"Xem các vách chắn và bục di chuyển trước khi nhảy.",
	"Quan sát một chu kỳ. Bóng có thể giữ thiết bị và bắc qua khe.",
	"Dùng luyện tập. Đặt bóng lên thiết bị hoặc sát bục rồi nhảy từ bóng.",
}

ui_hint_vi :: proc(g:^Game,depth:int) -> string {
	if g.wind_id>0 { return station_hint_tier(g.wind_id,depth,true) }
	if g.water_id>0 { return water_hint_tier(depth,true) }
	if g.cable_id>0 { hints:=CABLE_HINT_VI; return hints[clamp(g.cable_id,1,CABLE_ROOMS)-1] }
	if g.rhythm_id>0 { hints:=RHYTHM_HINT_VI; return hints[clamp(g.rhythm_id,1,RHYTHM_COUNT)-1] }
	i:=clamp(depth-1,0,2)
	if g.annex_id>0 && g.annex_id<=len(UI_ANNEX_HINTS_VI) {
		h:=UI_ANNEX_HINTS_VI
		return h[g.annex_id-1][i]
	}
	if g.annex_id<=0 && !custom_physics(g) && g.stage>=0 && g.stage<len(UI_HINTS_VI) {
		h:=UI_HINTS_VI
		return h[g.stage][i]
	}
	h:=UI_GENERIC_HINTS_VI
	return h[i]
}

ui_cause_vi :: proc(kind:Death_Kind) -> string {
	switch kind {
	case .Thorns:return "GAI NHỌN"
	case .Laser:return "TIA LASER"
	case .Void:return "RƠI XUỐNG"
	case .Ferry:return "BÓNG TRÊN PHÀ"
	case .Belt:return "BÓNG TRÊN BĂNG CHUYỀN"
	case .Drown:return "HẾT DƯỠNG KHÍ"
	case .Water:return "BÓNG NỔI"
	case .Rhythm:return "BÓNG HÃM"
	case .Cable:return "BÓNG GIỮ NHÁNH"
	case .Annex:return "BẪY PHÒNG PHỤ"
	case .None:return "ĐỂ LẠI BÓNG"
	}
	return ""
}

ui_menu_labels :: proc(g:^Game) {
	ui_label("EVERY FALL LEAVES A FOOTHOLD.","MỖI CÚ NGÃ ĐỂ LẠI MỘT BẬC.",86,282,1.85,TEAL)
	buf,buf2:[40]u8
	out:[150]u8
	key:=ui_input_label(.Confirm,buf[:])
	start:=fmt.bprintf(out[:],"%s / %s",key,ui_words("BEGIN","BẮT ĐẦU"))
	ui_copy(start,start,105,350,22,INK)
	ui_label("V / WATCH REPLAY","V / XEM PHÁT LẠI",359,356,1.85,LIGHT)
	key=ui_input_label(.Practice,buf[:])
	practice:=fmt.bprintf(out[:],"%s / %s",key,ui_words("PRACTICE","LUYỆN TẬP"))
	ui_copy(practice,practice,86,417,20,TEAL)
	ui_menu_secondary(g)
	left,right:=[24]u8{},[24]u8{}
	bufmove:[128]u8
	m:=fmt.bprintf(bufmove[:],"%s %s / %s",ui_input_label(.Left,left[:]),ui_input_label(.Right,right[:]),ui_words("MOVE","ĐI"))
	ui_copy(m,m,44,681,18,LIGHT)
	j:=fmt.bprintf(out[:],"%s / %s",ui_input_label(.Jump,buf[:]),ui_words("JUMP","NHẢY"))
	ui_copy(j,j,311,681,18,LIGHT)
	p:=fmt.bprintf(out[:],"%s / %s",ui_input_label(.Pause,buf2[:]),ui_words("PAUSE","TẠM DỪNG"))
	ui_copy(p,p,565,681,18,LIGHT)
	ui_copy("F11 / Fullscreen      Esc / Quit","F11 / Toàn màn hình    ESC / Thoát",835,681,18,LIGHT)
}

ui_menu_secondary :: proc(g:^Game) {
	ui_label("F7 / WEEKLY","F7 / THỬ THÁCH TUẦN",86,479,1.5,TEAL)
	ui_label("F4 / ANNEX","F4 / PHÒNG PHỤ",365,479,1.5,TEAL)
	ui_label("F2 / WORKSHOP","F2 / XƯỞNG MÀN CHƠI",610,479,1.5,TEAL)
	ui_label("F1 / ACCESS SETTINGS","F1 / CÀI ĐẶT TRỢ NĂNG",86,525,1.5,TEAL)
	ui_label("N / STORY ETCHINGS","N / VẾT KHẮC",384,525,1.5,TEAL)
	tests:=[Difficulty]string{.Standard="CHUẨN",.Assist="TRỢ GIÚP",.Hard="KHÓ"}
	ui_label(rw_difficulty(g.difficulty),tests[g.difficulty],316,420,1.65,GOLD)
	ui_label("M / CHANGE","M / ĐỔI MỨC",316,445,1.4,TEAL)
	ui_label("K / SKIP FX","K / BỎ HIỆU ỨNG",534,420,1.5,TEAL)
	if g.skip_fx { ui_label("ON","BẬT",722,420,1.5,GOLD) }
}

ui_draw_skip_prompt :: proc(x,y:i32) {
	a,b:[24]u8
	out:[96]u8
	text:=fmt.bprintf(out[:],"%s / %s: %s",
		ui_input_label(.Jump,a[:]),ui_input_label(.Confirm,b[:]),ui_words("skip","bỏ qua"))
	ui_copy(text,text,x,y,17,LIGHT)
}

ui_interact_caption :: proc(action:string, out:[]u8) -> string {
	buf:[24]u8
	return fmt.bprintf(out[:],"%s / %s",ui_input_label(.Action,buf[:]),action)
}
