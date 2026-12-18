package game

import "core:fmt"
import rl "vendor:raylib"

UI_Hub_Action :: enum {None,Campaign,Practice,Workshop,Annex,Weekly,Wind,Water,Cable}
UI_HUB_COUNT :: 8
UI_HUB_WIND :: 5
UI_HUB_WATER :: 6
UI_HUB_CABLE :: 7
UI_HUB_TITLES :: [UI_HUB_COUNT]string{"CAMPAIGN","PRACTICE","WORKSHOP","ANNEX","WEEKLY","WIND STATION","TIDE STATION","CABLE STATION"}
UI_HUB_TITLES_VI :: [UI_HUB_COUNT]string{"CHIẾN DỊCH","LUYỆN TẬP","XƯỞNG MÀN CHƠI","PHÒNG PHỤ","HẰNG TUẦN","GA GIÓ","TRẠM THỦY TRIỀU","GA CÁP"}
UI_HUB_TAGS :: [UI_HUB_COUNT]string{"FIVE STORY ROOMS","NO LIFE LIMIT","BUILD A ROOM","THREE EXPERIMENTS","ROTATING TIMER","SEVEN NEW ROOMS","SEVEN WATER ROOMS","SEVEN CABLE ROOMS"}
UI_HUB_TAGS_VI :: [UI_HUB_COUNT]string{"NĂM MÀN CHÍNH","KHÔNG GIỚI HẠN MẠNG","TẠO MÀN CHƠI","BA PHÒNG THỬ","TÍNH GIỜ RIÊNG","BẢY PHÒNG MỚI","BẢY PHÒNG DƯỚI NƯỚC","BẢY PHÒNG CÁP"}
UI_HUB_HINTS :: [UI_HUB_COUNT]string{"Five rooms. Every fall leaves an echo.","Revisit an unlocked room. No life limit.","Build and test your own rooms.","Try three experimental puzzle rooms.","One rotating challenge with its own time.","Chapter two: learn gusts, crumbling ledges and echo belts.","Chapter three: currents, floating echoes and the rising tide.","Chapter five: grip lines, read the fork and land the next ride."}
UI_HUB_HINTS_VI :: [UI_HUB_COUNT]string{"Năm màn. Mỗi cú ngã để lại một bóng.","Chơi lại màn đã mở. Không giới hạn mạng.","Tạo và thử màn chơi của chính bạn.","Thử ba phòng có cơ chế riêng.","Thử thách luân phiên, tính giờ riêng.","Chương hai: gió, bậc tự sụp và băng chuyền chở bóng.","Chương ba: dòng chảy, bóng nổi và nước dâng.","Chương năm: bám cáp, đọc nhánh và đáp sang tuyến kế."}
ui_hub_selection:int

ui_hub_card_rect :: proc(i:int) -> Rect {
	if i==UI_HUB_CABLE { return CABLE_HUB_RECT }
	if i==UI_HUB_WIND { return {755,90,449,99} }
	if i==UI_HUB_WATER { return {755,199,449,104} }
	return {76+f32(i)*228,316,216,148}
}

ui_hub_hit :: proc(p:Vec) -> int {
	for i in 0..<UI_HUB_COUNT {
		r:=ui_hub_card_rect(i)
		if p.x>=r.x && p.x<r.x+r.width && p.y>=r.y && p.y<r.y+r.height { return i }
	}
	return -1
}

ui_hub_step :: proc(i,delta:int) -> int {
	// Keep the old Campaign↔Wind wrap. Water is the previous card.
	order:=[UI_HUB_COUNT]int{0,1,2,3,4,UI_HUB_CABLE,UI_HUB_WATER,UI_HUB_WIND}
	for card,j in order {
		if card==clamp(i,0,UI_HUB_COUNT-1) { return order[(j+clamp(delta,-1,1)+UI_HUB_COUNT)%UI_HUB_COUNT] }
	}
	return 0
}

ui_hub_request :: proc(g:^Game,buttons:UI_Buttons) -> UI_Hub_Action {
	if g.mode!=.Menu { return .None }
	if cable_shortcut() {
		ui_hub_selection=UI_HUB_CABLE
		ui_sound_click()
		return .Cable
	}
	if water_shortcut() {
		ui_hub_selection=UI_HUB_WATER
		ui_sound_click()
		return .Water
	}
	delta:=int(buttons.right || buttons.down)-int(buttons.left || buttons.up)
	if delta!=0 {
		ui_hub_selection=ui_hub_step(ui_hub_selection,delta)
		ui_sound_click()
	}
	if rl.IsMouseButtonPressed(.LEFT) {
		p,valid:=ui_pointer()
		if valid {
			i:=ui_hub_hit(p)
			if i>=0 { ui_hub_selection=i; ui_sound_click(); return UI_Hub_Action(i+1) }
		}
	}
	if buttons.confirm { ui_sound_click(); return UI_Hub_Action(ui_hub_selection+1) }
	return .None
}

ui_hub_render :: proc(g:^Game) {
	buf:[30]u8
	for i in 0..<UI_HUB_COUNT { ui_hub_card(i) }
	descriptions,vi:=UI_HUB_HINTS,UI_HUB_HINTS_VI
	rw_card({76,477,1128,56},TEAL,236)
	ui_copy(descriptions[ui_hub_selection],vi[ui_hub_selection],93,496,22,LIGHT)
	key:=ui_input_label(.Confirm,buf[:])
	rw_key(key,1026,490,94,GOLD)
	ui_label("OPEN","MỞ",1132,499,1.3,LIGHT)
	ui_label("V / REPLAY","V / PHÁT LẠI",76,571,1.6,TEAL)
	ui_label("F1 / SETTINGS","F1 / CÀI ĐẶT",279,571,1.6,TEAL)
	ui_label(rw_difficulty(g.difficulty),ui_difficulty_vi(g.difficulty),513,571,1.6,GOLD)
	ui_secondary("M / Change","M / Đổi mức",513,592,226,1.5,TEAL)
	ui_label("SKIP FX ON" if g.skip_fx else "SKIP FX OFF","BỎ HIỆU ỨNG BẬT" if g.skip_fx else "BỎ HIỆU ỨNG TẮT",759,571,1.45,GOLD)
	ui_secondary("K / Change","K / Đổi",759,592,214,1.5,TEAL)
	left,right:[24]u8
	linebuf:[128]u8
	ctx:=fmt.bprintf(linebuf[:],"%s / %s: %s",ui_input_label(.Left,left[:]),ui_input_label(.Right,right[:]),
		ui_words("Select  |  Click or confirm","Chọn | Bấm chuột hoặc xác nhận"))
	ui_secondary(ctx,ctx,76,669,676,1.61,LIGHT)
	ui_secondary("F11 / Fullscreen    Esc / Quit","F11 / Toàn màn hình    Esc / Thoát",868,669,376,1.61,LIGHT)
	draw_pack_hub_link()
	draw_rhythm_hub_link()
	draw_lien_khu_hub_link()
	draw_trace_hub_link()
	draw_echo_links_hub_link()
	draw_story_hub_link()
	draw_momentum_hub_link()
	draw_dispatch_hub_link()
	profile_help_link(g)
}

ui_hub_card :: proc(i:int) {
	r:=ui_hub_card_rect(i)
	p,valid:=ui_pointer()
	c:=GOLD if i==ui_hub_selection else TEAL
	if valid && ui_hub_hit(p)==i { c=LIGHT }
	rw_card(r,c)
	if i==ui_hub_selection { ui_card_focus(r) }
	if i==UI_HUB_WATER { water_hub_card(r,c); return }
	if i==UI_HUB_CABLE { cable_hub_card(r,c); return }
	if i==UI_HUB_WIND {
		ui_label("WIND STATION","GA GIÓ",r.x+18,r.y+21,1.7,LIGHT)
		ui_copy("Seven rooms  |  Chapter two","Bảy phòng  |  Chương hai",i32(r.x)+18,i32(r.y)+45,18,c)
		ui_label("F12","F12",r.x+18,r.y+73,1.1,GOLD)
		station_arrow({r.x+333,r.y+41},{1,0},64,c)
		station_arrow({r.x+351,r.y+57},{1,0},44,c)
		return
	}
	texts,vi:=UI_HUB_TITLES,UI_HUB_TITLES_VI
	number(i+1,r.x+22,r.y+18,2.1,c)
	ui_label(texts[i],vi[i],r.x+17,r.y+54,1.81,LIGHT)
	tags,tv:=UI_HUB_TAGS,UI_HUB_TAGS_VI
	ui_secondary(tags[i],tv[i],r.x+17,r.y+79,r.width-34,1.53,alpha(LIGHT,231))
	b:[22]u8
	shortcuts:=[?]string{"","","F2","F4","F7","F12"}
	key:=shortcuts[i]
	if i==0 { key=ui_input_label(.Confirm,b[:]) }
	if i==1 { key=ui_input_label(.Practice,b[:]) }
	rw_key(key,r.x+17,r.y+104,91,c)
}

ui_difficulty_vi :: proc(d:Difficulty) -> string {
	t:=[Difficulty]string{.Standard="CHUẨN",.Assist="TRỢ GIÚP",.Hard="KHÓ"}
	return t[d]
}

UI_Restart_Modal :: struct {open,yes:bool}
ui_restart_modal: UI_Restart_Modal

// State outside Game so cancel can leave pause status, clocks, recorder and all
// history byte-for-byte intact.
ui_restart_step :: proc(m:^UI_Restart_Modal,start,select_no,select_yes,confirm,cancel:bool) -> (bool,bool) {
	if !m.open {
		if !start { return false,false }
		m^={open=true}
		return true,false
	}
	if cancel { m^={}; return true,false }
	if select_no { m.yes=false }
	if select_yes { m.yes=true }
	if confirm {
		yes:=m.yes
		m^={}
		return true,yes
	}
	return true,false
}

ui_restart_handle :: proc(g:^Game,buttons:UI_Buttons) -> (bool,bool) {
	active:=g.mode==.Play || g.mode==.Pause
	if !active { ui_restart_modal={}; return false,false }
	no:=buttons.left || buttons.up
	yes:=buttons.right || buttons.down
	confirm:=buttons.confirm
	if ui_restart_modal.open && rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		if ok && p.y>=433 && p.y<487 {
			no=p.x>=377 && p.x<622
			yes=p.x>=658 && p.x<903
			confirm=no || yes
		}
	}
	was:=ui_restart_modal
	consume,restart:=ui_restart_step(&ui_restart_modal,buttons.reset,no,yes,confirm,buttons.back || buttons.pause)
	if was!=ui_restart_modal || (was.open && consume && confirm) { ui_sound_click() }
	return consume,restart
}

ui_restart_draw :: proc(g:^Game) {
	if !ui_restart_modal.open { return }
	block(0,0,W,H,alpha(INK,142))
	rw_card({335,233,610,287},HOT,253)
	ui_label("RESTART THIS ROOM?","CHƠI LẠI MÀN NÀY?",360,257,3.4,LIGHT)
	ui_copy("This resets the room, its echoes and current attempt.","Màn này, bóng và lượt hiện tại sẽ được đặt lại.",362,312,19,LIGHT)
	buf,buf2,b3,b4:[28]u8
	out:[160]u8
	s:=fmt.bprintf(out[:],"%s / %s: %s",ui_input_label(.Left,b3[:]),ui_input_label(.Right,b4[:]),ui_words("choose","chọn"))
	ui_copy(s,s,362,355,18,TEAL)
	s=fmt.bprintf(out[:],"%s: %s   |   %s: %s",ui_input_label(.Confirm,buf[:]),ui_words("Confirm","Xác nhận"),
		ui_input_label(.Back,buf2[:]),ui_words("Cancel","Hủy"))
	ui_copy(s,s,362,382,18,TEAL)
	ui_restart_choice("CANCEL","HỦY",377,!ui_restart_modal.yes)
	ui_restart_choice("RESTART","CHƠI LẠI",658,ui_restart_modal.yes)
}

ui_restart_choice :: proc(en,vi:string,x:f32,on:bool) {
	c:=TEAL if on else alpha(LIGHT,147)
	rw_card({x,433,245,54},c)
	ui_label(en,vi,x+18,451,1.7,c)
}

UI_Pause_View :: struct {active:bool,session:uintptr,inspected:f32}
ui_pause_view:UI_Pause_View

ui_pause_pan :: proc(scroll,room_width,axis,dt:f32) -> f32 {
	return clamp(scroll+clamp(axis,-1,1)*720*clamp(dt,0,0.1),0,max(0,room_width-W))
}

ui_pause_input :: proc(g:^Game,cmd:Controls,dt:f32) {
	if g.mode!=.Pause { ui_pause_view={}; return }
	if !ui_pause_view.active || ui_pause_view.session!=uintptr(g) {
		ui_pause_view={true,uintptr(g),g.scroll}
	}
	ui_pause_view.inspected=ui_pause_pan(ui_pause_view.inspected,g.level.width,cmd.axis,dt)
}

ui_room_scroll :: proc(g:^Game) -> f32 {
	if g.mode==.Pause && ui_pause_view.active && ui_pause_view.session==uintptr(g) { return ui_pause_view.inspected }
	return g.scroll
}

ui_pause_draw :: proc(g:^Game) {
	buf,b2,b3,b4,b5:[25]u8
	b:[160]u8
	rw_card({22,21,1236,87},TEAL,235)
	title:="PAUSED" if !g.checkpoint_drill else "CHECKPOINT DRILL"
	vi:="TẠM DỪNG" if !g.checkpoint_drill else "TẬP Ở ĐIỂM LƯU"
	ui_label(title,vi,42,38,2.4,LIGHT)
	s:=fmt.bprintf(b[:],"%s / %s",ui_input_label(.Pause,buf[:]),ui_words("Resume","Tiếp tục"))
	ui_action_icon(.Continue,{378,51},7,LIGHT)
	ui_copy(s,s,392,40,21,LIGHT)
	s=fmt.bprintf(b[:],"%s / %s",ui_input_label(.Reset,b2[:]),ui_words("Restart room","Chơi lại màn"))
	ui_copy(s,s,694,40,21,LIGHT)
	if g.checkpoint_drill || water_drill_available(g) || (!g.practice && g.pack==nil && g.annex_id==0 && g.remix_id==0 && g.momentum_id==0) {
		s=fmt.bprintf(b[:],"%s / %s",ui_input_label(.Confirm,b3[:]),
			(ui_words("Valve checkpoint drill","Tập ở van đã lưu") if g.water_id>0 else ui_words("Checkpoint drill","Tập ở điểm lưu")) if !g.checkpoint_drill else ui_words("Return to prior run","Về lượt chơi trước"))
		ui_secondary(s,s,41,78,524,1.48,TEAL)
	}
	s=fmt.bprintf(b[:],"%s / %s: %s",ui_input_label(.Left,b4[:]),ui_input_label(.Right,b5[:]),ui_words("Look around","Xem quanh màn"))
	ui_secondary(s,s,670,78,551,1.48,TEAL)
	ui_pause_map(g)
	profile_help_link(g)
}

ui_pause_map :: proc(g:^Game) {
	rw_card({338,659,604,44},TEAL,233)
	room:=max(f32(W),g.level.width)
	w:=568*f32(W)/room
	x:=356+568*ui_room_scroll(g)/room
	block(356,677,568,5,SLATE)
	block(x,674,w,10,TEAL)
	mark:=356+568*(g.hero.body.x+PW/2)/room
	block(clamp(mark,356,922),670,2,17,GOLD)
}

ui_context_controls :: proc(g:^Game) {
	if g.mode!=.Play || ui_compact_hud() || ui_hint_time>0 || g.beacon_notice>0 || g.echo_alert>0 { return }
	if g.ferry_id>0 {
		draw_dispatch_runner_controls()
		return
	}
	a,b,c,d,e:[24]u8
	if g.momentum_id>0 {
		momentum_msg:[178]u8
		s:=fmt.bprintf(momentum_msg[:],"%s / %s: %s   |   %s: %s   |   %s: %s",
			ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Steer or brake","Đi hoặc hãm"),
			ui_input_label(.Jump,c[:]),ui_words("Jump","Nhảy"),ui_input_label(.Pause,e[:]),ui_words("Pause","Tạm dừng"))
		rw_card({231,680,818,32},TEAL,232)
		ui_copy_fit(s,s,249,682,18,LIGHT,774)
		return
	}
	msg:[132]u8
	s:=fmt.bprintf(msg[:],"%s %s %s   |   %s %s   |   %s %s   |   %s %s",
		ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Move","Đi"),
		ui_input_label(.Jump,c[:]),ui_words("Jump","Nhảy"),
		ui_input_label(.Action,d[:]),ui_words("Interact","Tương tác"),
		ui_input_label(.Pause,e[:]),ui_words("Pause","Tạm dừng"))
	rw_card({231,680,818,32},TEAL,217)
	ui_copy(s,s,249,688,16,LIGHT)
}

ui_compact_value :: proc(g:^Game,buf:[]u8) -> string {
	if g.practice { return fmt.bprintf(buf,"%s / %s %d/%d",
		ui_words("UNLIMITED LIVES","MẠNG VÔ HẠN"),ui_words("ECHOES","BÓNG"),g.count,MAX_BODIES) }
	return fmt.bprintf(buf,"%s %d/%d / %s %d/%d",
		ui_words("LIVES","MẠNG"),g.lives,life_limit(g.difficulty),
		ui_words("ECHOES","BÓNG"),g.count,MAX_BODIES)
}

ui_compact_status :: proc(g:^Game) {
	rw_card({22,16,445,38},TEAL,246)
	ix:=g.water_id if g.water_id>0 else (g.wind_id if g.wind_id>0 else (g.annex_id if g.annex_id>0 else g.stage+1))
	if g.pack!=nil { ix=g.pack.index+1 }
	if g.rhythm_id>0 { ix=g.rhythm_id }
	if g.trace_id>0 { ix=g.trace_id }
	if g.momentum_id>0 { ix=g.momentum_id-MOMENTUM_FIRST+1 }
	if g.ferry_id>0 { ix=g.ferry_id-FERRY_FIRST+1 }
	ui_label("ROOM","MÀN",36,29,1.36,TEAL)
	number(ix,89,28,1.6,TEAL)
	buf:[86]u8
	msg:=ui_compact_value(g,buf[:])
	ui_copy(msg,msg,121,28,17 if !ui_large_hud() else 20,LIGHT)
	if g.echo_alert>0 {
		rw_card({884,16,372,38},GOLD,253)
		ui_copy("Oldest echo retired","Bóng cũ nhất đã tan",906,28,18,GOLD)
	} else if g.return_blocked {
		rw_card({884,16,372,38},HOT,253)
		ui_copy("Return path blocked","Đường trở về bị chặn",906,28,18,HOT)
	}
}

ui_preview_surfaces :: proc(e,h:Vec,contrast:bool) {
	r:=Rect{e.x-9,e.y-24,49,28}
	rl.DrawRectangleRounded(r,0.35,5,alpha(TEAL,130))
	block(r.x+12,r.y+5,24,7,INK)
	rl.DrawTriangle({h.x-9,h.y+3},{h.x+15,h.y+3},{h.x+3,h.y-21},HOT)
	rl.DrawTriangle({h.x+15,h.y+3},{h.x+39,h.y+3},{h.x+27,h.y-21},HOT)
	if contrast {
		ui_high_rail(r,true)
		ui_draw_hazard_stripes({h.x-9,h.y-21,48,25})
	}
}
