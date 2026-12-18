package game

import "core:fmt"
import rl "vendor:raylib"

journey_draw_link :: proc(g:^Game) {
	if !journey_can_open(g) || ui_settings_open { return }
	r:=JOURNEY_ENTRY_BOX
	rw_card(r,TEAL,241)
	b:[24]u8
	key:="J"
	if ui_device_pad && ui_active_pad()>=0 { key=ui_input_label(.Action,b[:]) }
	rw_key(key,r.x+7,r.y+6,51,TEAL)
	ui_label("JOURNEY LOG","SỔ HÀNH TRÌNH",r.x+74,r.y+14,1.60,LIGHT)
}

journey_draw :: proc(g:^Game,r:^Run_Recorder) {
	v:=&journey_view
	if !v.open { journey_draw_link(g); return }
	block(0,0,W,H,alpha(INK,249))
	journey_heading(g,v)
	journey_rows_draw(v)
	journey_detail(g,v)
	journey_footer(g,v)
}

journey_heading :: proc(g:^Game,v:^Journey_View) {
	ui_label("JOURNEY LOG","SỔ HÀNH TRÌNH",43,42,4.35,LIGHT)
	ui_copy("Optional chapter map. Explore at your own pace.","Bản đồ tùy chọn. Xem chương theo nhịp của bạn.",606,42,18,TEAL)
	for c in Journey_Chapter {
		box:=journey_chapter_box(c)
		col:=GOLD if c==v.chapter else TEAL
		rw_card(box,col)
		ui_label(journey_chapter_en(c),journey_chapter_vi(c),box.x+9,box.y+15,1.29,col)
	}
	journey_search_draw(v)
	for f in Journey_Filter {
		box:=journey_filter_box(f)
		col:=GOLD if f==v.filter else TEAL
		rw_card(box,col)
		ui_label(journey_filter_en(f),journey_filter_vi(f),box.x+8,box.y+14,1.2,col)
	}
	b:[20]u8
	buf:[128]u8
	s:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Practice,b[:]),ui_words("Chapter","Đổi chương"))
	ui_copy(s,s,790,171,17,LIGHT)
	b2:[20]u8
	s=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Back,b2[:]),ui_words("Back","Quay lại"))
	ui_copy(s,s,1011,171,17,LIGHT)
}

journey_search_draw :: proc(v:^Journey_View) {
	r:=JOURNEY_SEARCH_BOX
	rw_card(r,GOLD if v.editing else TEAL)
	rl.DrawRing({r.x+20,r.y+18},5.7,7.4,0,360,18,TEAL)
	line(r.x+25,r.y+22,r.x+31,r.y+29,2,TEAL)
	if v.n==0 {
		b:[24]u8
		k:=ui_input_label(.Hint,b[:])
		out1,out2:[104]u8
		en:=fmt.bprintf(out1[:],"%s / Search names",k)
		vi:=fmt.bprintf(out2[:],"%s / Tìm tên phòng",k)
		ui_copy(en,vi,i32(r.x)+45,i32(r.y)+12,16,LIGHT)
	} else {
		// Draw accents even if the chosen menus are EN and the query is Vietnamese.
		visible:=journey_query_suffix(v.text[:v.n],52)
		ui_vi_draw(visible,r.x+45,r.y+13,1.31,LIGHT)
	}
	if v.editing { block(r.x+r.width-17,r.y+12,2,17,GOLD) }
}

journey_query_suffix :: proc(data:[]byte,max_chars:int) -> string {
	// Retain a legal UTF-8 suffix and keep the newest letters in the box.
	n,cut:=0,0
	for _,at in string(data) {
		n+=1
		if n>max_chars {
			for offset in 1..=4 {
				if cut+offset>=at || data[cut+offset]&0xc0!=0x80 { cut+=offset; break }
			}
		}
	}
	return string(data[cut:])
}

journey_rows_draw :: proc(v:^Journey_View) {
	rw_card(JOURNEY_LIST_BOX,TEAL,244)
	if v.count==0 {
		ui_copy("No matching rooms. Change the filter or search.","Không có phòng phù hợp. Hãy đổi bộ lọc hoặc tên tìm.",63,273,19,LIGHT)
		return
	}
	last:=min(v.count,v.nav.scroll+JOURNEY_VISIBLE)
	for at in v.nav.scroll..<last {
		index:=v.matching[at]
		journey_row_draw(&journey_rows[index],f32(at-v.nav.scroll),v.nav.focus==index)
	}
	if v.count>JOURNEY_VISIBLE {
		height:=max(f32(26),(JOURNEY_LIST_BOX.height-14)*f32(JOURNEY_VISIBLE)/f32(v.count))
		slack:=JOURNEY_LIST_BOX.height-14-height
		pos:=slack*f32(v.nav.scroll)/f32(v.count-JOURNEY_VISIBLE)
		block(JOURNEY_LIST_BOX.x+JOURNEY_LIST_BOX.width-11,JOURNEY_LIST_BOX.y+7,3,JOURNEY_LIST_BOX.height-14,SLATE)
		block(JOURNEY_LIST_BOX.x+JOURNEY_LIST_BOX.width-11,JOURNEY_LIST_BOX.y+7+pos,3,height,TEAL)
	}
}

journey_row_draw :: proc(r:^Journey_Row,at:f32,selected:bool) {
	x,y:=JOURNEY_LIST_BOX.x+3,JOURNEY_LIST_BOX.y+at*JOURNEY_ROW_H
	paper:=TEAL if selected else SLATE
	block(x,y+3,JOURNEY_LIST_BOX.width-17,48,alpha(paper,44 if selected else 23))
	if selected { block(x,y+4,3,46,GOLD) }
	journey_mark(r,{x+19,y+27})
	ui_copy(r.title,r.title_vi,i32(x)+38,i32(y)+12,19,LIGHT)
	buf:[24]u8
	desc:=fmt.bprintf(buf[:],"%02d",r.target.room)
	ui_copy(desc,desc,i32(x)+392,i32(y)+13,17,GOLD)
	if r.locked {
		ui_copy("LOCKED","CÒN KHÓA",i32(x)+443,i32(y)+15,16,GOLD)
	} else {
		journey_status_label(r.status,i32(x)+443,i32(y)+15)
	}
	px:=x+618
	for k in Journey_Mechanic {
		if k in r.tags {
			journey_symbol(k,{px,y+26},TEAL,0.64)
			px+=29
		}
	}
}

journey_mark :: proc(r:^Journey_Row,p:Vec) {
	if r.pinned {
		line(p.x-5,p.y-7,p.x+6,p.y-7,2,GOLD)
		line(p.x,p.y-7,p.x,p.y+6,2,GOLD)
		line(p.x-4,p.y-1,p.x+4,p.y-1,2,GOLD)
		return
	}
	switch r.status {
	case .No_Log: line(p.x-7,p.y,p.x+7,p.y,2,LIGHT)
	case .Visited: rl.DrawRing(p,5,7,0,360,18,TEAL)
	case .Cleared:
		line(p.x-6,p.y,p.x-2,p.y+5,2.4,TEAL)
		line(p.x-2,p.y+5,p.x+7,p.y-6,2.4,TEAL)
	}
}

journey_status_label :: proc(status:Journey_Status,x,y:i32) {
	switch status {
	case .No_Log: ui_copy("No visit logged","Chưa ghi nhận",x,y,15,LIGHT)
	case .Visited: ui_copy("Visited","Đã ghé",x,y,15,TEAL)
	case .Cleared: ui_copy("Cleared","Đã qua",x,y,15,TEAL)
	}
}

journey_detail :: proc(g:^Game,v:^Journey_View) {
	rw_card({839,218,396,378},TEAL,245)
	if v.nav.focus>=0 && v.nav.focus<JOURNEY_COUNT {
		row:=&journey_rows[v.nav.focus]
		ui_copy(journey_chapter_en(row.target.chapter),journey_chapter_vi(row.target.chapter),862,240,17,TEAL)
		ui_copy(row.title,row.title_vi,861,271,22,LIGHT)
		journey_status_label(row.status,861,303)
		journey_wrap(row.notes,row.notes_vi,861,332,36,17,LIGHT)
	}
	journey_legend(858,409)
	c:=GOLD
	en,vi:="Enter room","Vào phòng"
	if g.mode==.Pause { c=SLATE; en,vi="Browse only while paused","Tạm dừng: chỉ xem" }
	else if v.nav.focus<0 { c=SLATE; en,vi="Select a room","Chọn phòng" }
	else {
		row:=&journey_rows[v.nav.focus]
		if row.locked { c=SLATE; en,vi="Campaign is locked","Màn chiến dịch còn khóa" }
		else if row.target.chapter==.Campaign { en,vi="Practice this room","Luyện tập phòng này" }
	}
	rw_card(JOURNEY_LAUNCH_BOX,c,244)
	buf:[24]u8
	rw_key(ui_input_label(.Confirm,buf[:]),JOURNEY_LAUNCH_BOX.x+8,JOURNEY_LAUNCH_BOX.y+7,84,c)
	ui_copy(en,vi,946,565,17,LIGHT)
}

journey_wrap :: proc(en,vi:string,x,y,lim,size:i32,c:rl.Color) {
	msg:=ui_words(en,vi)
	units,lines,last_space,start:=0,0,-1,0
	for ch,at in msg {
		if ch==' ' { last_space=at }
		units+=1
		if units<=int(lim) || last_space<=start { continue }
		s:=msg[start:last_space]
		ui_copy(s,s,x,y+size*i32(lines),size,c)
		lines+=1
		if lines>=3 { return }
		start=last_space+1
		units=0
		if start<=at {
			for _ in msg[start:at] { units+=1 }
			units+=1
		}
		last_space=-1
	}
	if start<len(msg) { s:=msg[start:]; ui_copy(s,s,x,y+size*i32(lines),size,c) }
}

journey_legend :: proc(x,y:f32) {
	ui_label("MECHANISM LEGEND","CHÚ GIẢI CƠ CHẾ",x,y,1.39,GOLD)
	for k in Journey_Mechanic {
		i:=int(k)
		px:=x+f32(i%2)*177+8
		py:=y+31+f32(i/2)*24
		journey_symbol(k,{px,py},TEAL,0.68)
		en,vi:=journey_mechanic(k)
		ui_copy(en,vi,i32(px)+17,i32(py)-7,15,LIGHT)
	}
}

journey_mechanic :: proc(k:Journey_Mechanic) -> (string,string) {
	en:=[Journey_Mechanic]string{.Echo="Echo",.Wind="Wind",.Crumble="Crumble",.Belt="Belt",.Ferry="Ferry",.Plate="Plate",.Beam="Beam"}
	vi:=[Journey_Mechanic]string{.Echo="Bóng",.Wind="Gió",.Crumble="Bậc nứt",.Belt="Băng chuyền",.Ferry="Phà",.Plate="Bàn đạp",.Beam="Tia"}
	return en[k],vi[k]
}

journey_symbol :: proc(k:Journey_Mechanic,p:Vec,c:rl.Color,s:f32) {
	switch k {
	case .Echo: station_belt_badge(p,true,c,s)
	case .Wind: station_arrow(p,{1,0},28*s,c)
	case .Crumble: station_crack(p-Vec{5,8}*s,20*s,0.9,c)
	case .Belt:
		line(p.x-11*s,p.y-5*s,p.x+11*s,p.y-5*s,2,c)
		line(p.x-11*s,p.y+5*s,p.x+11*s,p.y+5*s,2,c)
		station_arrow(p,{1,0},16*s,c)
	case .Ferry:
		line(p.x-11*s,p.y-4*s,p.x+11*s,p.y-4*s,2,c)
		line(p.x+8*s,p.y-4*s,p.x+3*s,p.y+6*s,2,c)
		line(p.x-8*s,p.y-4*s,p.x-3*s,p.y+6*s,2,c)
	case .Plate:
		block(p.x-10*s,p.y+3*s,20*s,2.3,c)
		block(p.x-3*s,p.y-5*s,6*s,7*s,c)
	case .Beam:
		for i in 0..<3 { block(p.x-11*s+f32(i)*8*s,p.y-1.5*s,6*s,3*s,c) }
	}
}

journey_footer :: proc(g:^Game,v:^Journey_View) {
	buf,b2,b3:[24]u8
	rw_card(JOURNEY_LAST_BOX,TEAL)
	rw_key(ui_input_label(.Reset,buf[:]),52,638,75,TEAL)
	ui_copy("Last played","Phòng gần nhất",141,636,17,LIGHT)
	last:=int(journey_data.last)-1
	if last>=0 && last<JOURNEY_COUNT {
		row:=&journey_rows[last]
		ui_copy(row.title,row.title_vi,141,659,15,GOLD)
	} else { ui_copy("No room logged yet","Chưa có lượt ghi nhận",141,659,15,LIGHT) }
	rw_card(JOURNEY_PIN_BOX,GOLD)
	rw_key(ui_input_label(.Action,b2[:]),434,638,61,GOLD)
	pinned:=v.nav.focus>=0 && v.nav.focus<JOURNEY_COUNT && journey_rows[v.nav.focus].pinned
	en,vi:="Pin selected room","Ghim phòng đã chọn"
	if pinned { en,vi="Unpin selected room","Bỏ ghim phòng" }
	ui_copy(en,vi,511,646,18,LIGHT)
	rw_card(JOURNEY_BACK_BOX,TEAL)
	rw_key(ui_input_label(.Back,b3[:]),947,638,93,TEAL)
	ui_copy("Back","Quay lại",1056,645,19,LIGHT)
	en,vi="No visit logged means no evidence in this profile.","Chưa ghi nhận nghĩa là hồ sơ này chưa có lượt chơi."
	if journey_disk_warning { en,vi="Map could not save. Other profiles were not changed.","Không lưu được bản đồ. Hồ sơ khác không thay đổi." }
	if v.notice_en!="" { en,vi=v.notice_en,v.notice_vi }
	ui_copy(en,vi,43,692,16,TEAL)
}
