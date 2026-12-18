package main

import "core:unicode/utf8"
import rl "vendor:raylib"

JOURNEY_VISIBLE :: 7
JOURNEY_ENTRY_BOX :: Rect{269,610,274,39}
JOURNEY_SEARCH_BOX :: Rect{675,103,561,39}
JOURNEY_LIST_BOX :: Rect{43,218,762,378}
JOURNEY_LAUNCH_BOX :: Rect{847,550,363,42}
JOURNEY_LAST_BOX :: Rect{43,626,363,52}
JOURNEY_PIN_BOX :: Rect{424,626,344,52}
JOURNEY_BACK_BOX :: Rect{937,626,273,52}
JOURNEY_ROW_H :: f32(54)

Journey_Nav :: struct {focus,scroll:int}
Journey_View :: struct {
	open,editing:bool,
	chapter:Journey_Chapter,
	filter:Journey_Filter,
	nav:Journey_Nav,
	text:[100]byte,
	n:int,
	matching:[JOURNEY_COUNT]int,
	count:int,
	notice_en,notice_vi:string,
}
journey_view:=Journey_View{nav={focus=-1}}

journey_chapter_en :: proc(c:Journey_Chapter) -> string {
	names:=[Journey_Chapter]string{.All="ALL CHAPTERS",.Campaign="CAMPAIGN",.Annex="ANNEX",.Wind="WIND STATION"}
	return names[c]
}

journey_chapter_vi :: proc(c:Journey_Chapter) -> string {
	names:=[Journey_Chapter]string{.All="MỌI CHƯƠNG",.Campaign="CHIẾN DỊCH",.Annex="PHÒNG PHỤ",.Wind="GA GIÓ"}
	return names[c]
}

journey_filter_en :: proc(f:Journey_Filter) -> string {
	names:=[Journey_Filter]string{.All="ALL",.Seen="SEEN",.Completed="CLEARED",.Unplayed="NO VISIT LOG",.Pinned="PINNED"}
	return names[f]
}

journey_filter_vi :: proc(f:Journey_Filter) -> string {
	names:=[Journey_Filter]string{.All="TẤT CẢ",.Seen="ĐÃ GHÉ",.Completed="ĐÃ QUA",.Unplayed="CHƯA GHI NHẬN",.Pinned="ĐÃ GHIM"}
	return names[f]
}

JOURNEY_CAMPAIGN_VI :: [ROOM_COUNT]string{
	"ÁNH SÁNG ĐẦU","VẾT NỨT","CHUYẾN PHÀ ĐÊM","HAI MÓN NỢ","LẦN TRỞ LẠI CUỐI",
}
JOURNEY_CAMPAIGN_NOTES_VI :: [ROOM_COUNT]string{
	"Để lại bóng làm bậc cao.","Mở cầu bằng công tắc rồi dùng bóng.",
	"Dùng phà và giữ bàn đạp mở cổng.","Chọn đường phà trên hoặc đường dưới.",
	"Chặn tia bằng bóng hoặc canh một nhịp ngắt.",
}
JOURNEY_ANNEX_VI :: [annex_count]string{
	"ĐỐI TRỌNG","RAY DẪN ĐIỆN","TÍN HIỆU TRỞ VỀ",
}
JOURNEY_ANNEX_NOTES_VI :: [annex_count]string{
	"Dùng bóng làm đối trọng cho thang nâng.",
	"Dẫn điện bằng bóng giữa hai đầu nối.",
	"Phản xạ tia, chạm trạm tiếp điện rồi quay về.",
}

journey_catalog :: proc(rows:^[JOURNEY_COUNT]Journey_Row) {
	camp_names,camp_vi,camp_details,camp_details_vi:=ROOMS,JOURNEY_CAMPAIGN_VI,RW_MECHANIC_PREVIEWS,JOURNEY_CAMPAIGN_NOTES_VI
	an_names,an_vi,an_details,an_details_vi:=ANNEX_NAMES,JOURNEY_ANNEX_VI,ANNEX_TIPS,JOURNEY_ANNEX_NOTES_VI
	wind_vi:=STATION_NAMES_VI
	camp_tags:=[ROOM_COUNT]bit_set[Journey_Mechanic;u16]{{.Echo},{.Echo,.Plate},{.Echo,.Ferry,.Plate},{.Echo,.Ferry},{.Echo,.Beam,.Plate}}
	an_tags:=[annex_count]bit_set[Journey_Mechanic;u16]{{.Echo,.Plate,.Ferry},{.Echo,.Belt,.Plate},{.Echo,.Beam,.Plate}}
	wind_tags:=[WIND_COUNT]bit_set[Journey_Mechanic;u16]{{.Wind},{.Wind},{.Crumble},{.Crumble,.Echo},{.Belt},{.Belt,.Echo},{.Wind,.Crumble,.Belt,.Echo}}
	for &row,i in rows^ {
		t:=journey_target(i)
		id:=t.room-1
		row.target=t
		switch t.chapter {
		case .Campaign:
			row.title,row.title_vi,row.notes,row.notes_vi,row.tags=camp_names[id],camp_vi[id],camp_details[id],camp_details_vi[id],camp_tags[id]
		case .Annex:
			row.title,row.title_vi,row.notes,row.notes_vi,row.tags=an_names[id],an_vi[id],an_details[id],an_details_vi[id],an_tags[id]
		case .Wind:
			row.title,row.title_vi,row.notes,row.notes_vi,row.tags=wind_title(t.room),wind_vi[id],station_pick_hint(t.room,false),station_pick_hint(t.room,true),wind_tags[id]
		case .All:
		}
		journey_set_search(&row)
	}
}

journey_focus_pos :: proc(nav:Journey_Nav,list:[]int) -> int {
	for row,i in list { if row==nav.focus { return i } }
	return -1
}

journey_nav_update :: proc(nav:^Journey_Nav,list:[]int,delta,viewport:int) {
	if len(list)==0 { nav^={focus=-1}; return }
	v:=max(1,viewport)
	p:=journey_focus_pos(nav^,list)
	if p<0 { p=clamp(nav.scroll,0,len(list)-1) }
	p=clamp(p+delta,0,len(list)-1)
	nav.focus=list[p]
	nav.scroll=clamp(nav.scroll,0,max(0,len(list)-v))
	if p<nav.scroll { nav.scroll=p }
	if p>=nav.scroll+v { nav.scroll=p-v+1 }
}

journey_rebuild :: proc(v:^Journey_View) {
	v.count=journey_collect(journey_rows[:],v.matching[:],v.chapter,v.filter,string(v.text[:v.n]))
	journey_nav_update(&v.nav,v.matching[:v.count],0,JOURNEY_VISIBLE)
}

journey_can_open :: proc(g:^Game) -> bool {
	return g.mode==.Menu || g.mode==.Pause || g.mode==.Won || g.mode==.Over
}

journey_target_available :: proc(t:Journey_Target,unlocked:int) -> bool {
	return journey_index(t)>=0 && (t.chapter!=.Campaign || t.room<=unlocked)
}

journey_choose :: proc(g:^Game,v:^Journey_View,index:int) -> Journey_Target {
	if !journey_can_open(g) || g.mode==.Pause {
		v.notice_en,v.notice_vi="Browsing only. The paused run stays intact.","Chỉ xem. Lượt đang tạm dừng vẫn giữ nguyên."
		return {}
	}
	t:=journey_target(index)
	if !t.valid {
		v.notice_en,v.notice_vi="No room is selected or recorded.","Chưa có phòng được chọn hoặc ghi nhận."
		return {}
	}
	if !journey_target_available(t,journey_known_unlock) {
		v.notice_en,v.notice_vi="Locked. Clear the preceding campaign room first.","Còn khóa. Hãy qua màn chiến dịch trước đó."
		return {}
	}
	ui_sound_click()
	v.open,v.editing=false,false
	return t
}

journey_edit_key :: proc(v:^Journey_View,cp:rune) -> bool {
	if cp<=31 || cp==127 { return false }
	b,n:=utf8.encode_rune(cp)
	if n<=0 || v.n+n>len(v.text) { return false }
	copy(v.text[v.n:v.n+n],b[:n])
	v.n+=n
	return true
}

journey_backspace :: proc(v:^Journey_View) -> bool {
	if v.n==0 { return false }
	_,n:=utf8.decode_last_rune(v.text[:v.n])
	v.n=max(0,v.n-max(1,n))
	return true
}

journey_type :: proc(v:^Journey_View,buttons:UI_Buttons) -> bool {
	editing:=true
	changed:=false
	for cp:=rl.GetCharPressed(); cp>0; cp=rl.GetCharPressed() {
		changed=journey_edit_key(v,cp) || changed
	}
	if rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressedRepeat(.BACKSPACE) { changed=journey_backspace(v) || changed }
	if rl.IsKeyPressed(.ENTER) || (ui_device_pad && buttons.confirm) { editing=false }
	v.editing=editing
	return changed
}

journey_hit :: proc(p:Vec,r:Rect) -> bool {
	return p.x>=r.x && p.x<r.x+r.width && p.y>=r.y && p.y<r.y+r.height
}

journey_chapter_box :: proc(c:Journey_Chapter) -> Rect { return {43+f32(int(c))*154,102,144,40} }
journey_filter_box :: proc(f:Journey_Filter) -> Rect { return {43+f32(int(f))*145,158,136,39} }

journey_entry_pressed :: proc(g:^Game,buttons:UI_Buttons) -> bool {
	if !journey_can_open(g) { return false }
	if rl.IsKeyPressed(.J) { return true }
	pad:=ui_active_pad()
	if pad>=0 && rl.IsGamepadButtonPressed(pad,ui_settings().pad[.Action]) { return true }
	if rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		return ok && journey_hit(p,JOURNEY_ENTRY_BOX)
	}
	return false
}

journey_handle :: proc(g:^Game,r:^Run_Recorder,buttons:UI_Buttons) -> (bool,Journey_Target) {
	v:=&journey_view
	if !v.open {
		if !journey_entry_pressed(g,buttons) { return false,{} }
		journey_init(r)
		journey_prepare_view(r,v)
		v.open=true
		v.notice_en,v.notice_vi="",""
		ui_sound_click()
		return true,{}
	}
	if !journey_can_open(g) { v.open,v.editing=false,false; return false,{} }
	if journey_dirty { journey_refresh(r); journey_rebuild(v) }
	m,valid:=ui_pointer()
	if rl.IsMouseButtonPressed(.LEFT) && valid {
		t:=journey_click(g,v,m)
		if t.valid || !v.open || v.editing { return true,t }
		return true,{}
	}
	if v.editing {
		if journey_type(v,buttons) { journey_rebuild(v) }
		return true,{}
	}
	if buttons.back || rl.IsKeyPressed(.J) {
		v.open=false
		ui_sound_click()
		return true,{}
	}
	if buttons.hint || rl.IsKeyPressed(.SLASH) { v.editing=true; return true,{} }
	if buttons.reset || buttons.last { return true,journey_choose(g,v,int(journey_data.last)-1) }
	if buttons.practice {
		v.chapter=Journey_Chapter((int(v.chapter)+1)%len(Journey_Chapter))
		journey_rebuild(v)
	}
	d:=int(buttons.right)-int(buttons.left)
	if d!=0 {
		v.filter=Journey_Filter((int(v.filter)+d+len(Journey_Filter))%len(Journey_Filter))
		journey_rebuild(v)
	}
	if ui_key_held(ui_settings(),.Action,ui_active_pad(),true) { journey_pin_current(v,r) }
	delta:=int(buttons.down)-int(buttons.up)
	if valid && journey_hit(m,JOURNEY_LIST_BOX) { delta-=3*int(rl.GetMouseWheelMove()) }
	if delta!=0 { journey_nav_update(&v.nav,v.matching[:v.count],delta,JOURNEY_VISIBLE) }
	if buttons.confirm { return true,journey_choose(g,v,v.nav.focus) }
	return true,{}
}

journey_pin_current :: proc(v:^Journey_View,r:^Run_Recorder=nil) {
	if !journey_toggle_pin(&journey_data,journey_target(v.nav.focus)) { return }
	journey_commit()
	// Don't treat nil on a mouse click as a new fresh profile.
	b:=journey_bit(v.nav.focus)
	journey_rows[v.nav.focus].pinned=journey_data.pins&b!=0
	journey_rebuild(v)
	ui_sound_click()
}

journey_click :: proc(g:^Game,v:^Journey_View,m:Vec) -> Journey_Target {
	if journey_hit(m,JOURNEY_BACK_BOX) { v.open,v.editing=false,false; ui_sound_click(); return {} }
	v.editing=journey_hit(m,JOURNEY_SEARCH_BOX)
	if v.editing { return {} }
	if journey_hit(m,JOURNEY_LAST_BOX) { return journey_choose(g,v,int(journey_data.last)-1) }
	if journey_hit(m,JOURNEY_PIN_BOX) { journey_pin_current(v); return {} }
	if journey_hit(m,JOURNEY_LAUNCH_BOX) { return journey_choose(g,v,v.nav.focus) }
	for c in Journey_Chapter {
		if !journey_hit(m,journey_chapter_box(c)) { continue }
		v.chapter=c
		journey_rebuild(v)
		return {}
	}
	for f in Journey_Filter {
		if !journey_hit(m,journey_filter_box(f)) { continue }
		v.filter=f
		journey_rebuild(v)
		return {}
	}
	if journey_hit(m,JOURNEY_LIST_BOX) {
		p:=v.nav.scroll+int((m.y-JOURNEY_LIST_BOX.y)/JOURNEY_ROW_H)
		if p>=0 && p<v.count {
			v.nav.focus=v.matching[p]
			v.notice_en,v.notice_vi="",""
		}
	}
	return {}
}

journey_prepare_view :: proc(r:^Run_Recorder,v:^Journey_View) {
	if !journey_disk_scanned {
		journey_disk_scanned=true
		journey_disk_proofs()
	}
	journey_refresh(r)
	journey_rebuild(v)
}
