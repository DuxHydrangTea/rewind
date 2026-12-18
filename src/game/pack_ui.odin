package game

import "core:fmt"
import rl "vendor:raylib"

PACK_UI_HUB :: Rect{76,607,179,45}
PACK_UI_BACK :: Rect{1001,632,203,51}

Pack_UI_State :: enum {Locked, Ready, Cleared}
PACK_ROOM_NAME_VI :: [5]string{"Bóng Đầu Tiên","Tín Hiệu Qua Phà","Ngã Rẽ Gió","Van Tiếp Lực","Mạch Xưởng Máy"}
PACK_NOTE_EN :: [5]string{"Use an echo as a step.","Ride the ferry across.","Take the updraft or the lower route.","Raise the water, then cross.","Combine valve, current and belt."}
PACK_NOTE_VI :: [5]string{"Dùng bóng làm bậc.","Đi phà để sang bờ.","Theo luồng gió lên hoặc đi lối dưới.","Dâng nước rồi bơi qua.","Phối hợp van, dòng chảy và băng chuyền."}

pack_picker_count :: proc(s:^Pack_Session) -> int {
	return clamp(s.layout.count,0,len(s.layout.rooms)) if s!=nil else 0
}

pack_room_row :: proc(i:int) -> Rect { return {443,145+f32(i*60),761,49} }

pack_picker_hit :: proc(s:^Pack_Session,pos:Vec) -> int {
	for i in 0..<pack_picker_count(s) {
		if rl.CheckCollisionPointRec(pos,pack_room_row(i)) { return i }
	}
	return -1
}

pack_picker_move :: proc(s:^Pack_Session,selected:int,buttons:UI_Buttons) -> int {
	n:=pack_picker_count(s)
	if n<=0 { return 0 }
	delta:=int(buttons.right || buttons.down)-int(buttons.left || buttons.up)
	return (clamp(selected,0,n-1)+delta+n)%n
}

pack_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,PACK_UI_HUB)
}

pack_picker_back :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,PACK_UI_BACK)
}

pack_ui_state :: proc(s:^Pack_Session,i:int) -> Pack_UI_State {
	if i<0 || i>=pack_picker_count(s) { return .Locked }
	if s.cleared[i] { return .Cleared }
	return .Ready if pack_room_unlocked(s,i) else .Locked
}

draw_pack_hub_link :: proc() {
	r:=PACK_UI_HUB
	p,valid:=ui_pointer()
	c:=LIGHT if valid && rl.CheckCollisionPointRec(p,r) else TEAL
	rw_card(r,c,246)
	ui_label("ROOM PACKS","CHÙM PHÒNG",r.x+12,r.y+8,1.4,LIGHT)
	ui_label("CTRL+F4","CTRL+F4",r.x+12,r.y+26,1.15,c)
}

// An outline lock, an outlined doorway and a diamond check stand apart in
// grayscale; the selected card has full-corner brackets in a different place.
pack_state_icon :: proc(p:Vec,state:Pack_UI_State,c:rl.Color) {
	x,y:=p.x,p.y
	switch state {
	case .Locked:
		rl.DrawRing({x,y-3},4,6,180,360,14,c)
		rl.DrawRectangleLinesEx({x-8,y-2,16,11},1.6,c)
		block(x-1,y+2,2,3,c)
	case .Ready:
		rl.DrawRectangleLinesEx({x-7,y-9,13,18},1.6,c)
		block(x+2,y-1,4,2,c)
		line(x-10,y+11,x+9,y+11,1.5,c)
	case .Cleared:
		line(x,y-11,x+11,y,2,c); line(x+11,y,x,y+11,2,c)
		line(x,y+11,x-11,y,2,c); line(x-11,y,x,y-11,2,c)
		line(x-5,y,x-1,y+4,2,c); line(x-1,y+4,x+5,y-3,2,c)
	}
}

pack_name_draw :: proc(name:string,x,y:f32,width:f32,size:f32,c:rl.Color) {
	// No guessed localized text for imports. Render validated VN accents in
	// either interface language and bound an external title by the card width.
	buf:[180]u8
	at:=0
	limit:=int(width/(7*size))
	i:=0
	for r,index in name {
		if i>=limit-2 && len(name[index:])>2 {
			buf[at],buf[at+1]='.','.'
			at+=2
			break
		}
		base,_,_:=ui_vi_parts(r)
		if base==' ' && r!=' ' {
			buf[at]='?'; at+=1
		} else {
			cut:=1
			if r>=0x10000 { cut=4 }
			else if r>=0x800 { cut=3 }
			else if r>=0x80 { cut=2 }
			end:=min(index+cut,len(name))
			at+=copy(buf[at:],transmute([]u8)name[index:end])
		}
		i+=1
	}
	ui_vi_draw(string(buf[:at]),x,y,size,c)
}

pack_room_name_draw :: proc(s:^Pack_Session,i:int,x,y,size,width:f32,c:rl.Color) {
	n:=pack_room_name(&s.layout.rooms[i])
	if s.echo_links && ui_settings().vietnamese { n=echo_links_title_vi(i) }
	else if s.district && ui_settings().vietnamese { n=lien_khu_room_art(i).name_vi }
	else if s.bundled && i<len(PACK_ROOM_NAME_VI) && ui_settings().vietnamese {
		names:=PACK_ROOM_NAME_VI
		n=names[i]
	}
	pack_name_draw(n,x,y,width,size,c)
}

pack_cover_tiles :: proc(b:^Editor_Room,r:Rect) {
	m:=min(r.width/ED_COLS,r.height/ED_ROWS)
	base:=Vec{r.x+(r.width-m*ED_COLS)*0.5,r.y+(r.height-m*ED_ROWS)*0.5}
	for z in b.tide {
		if z.first==0 { continue }
		box:=editor_tide_box(z)
		depth:=editor_tide_depth((z.tune>>4)&3,box)
		if depth<=0 { continue }
		k:=m/ED_WORLD_CELL
		y:=base.y+(box.y+box.height-depth)*k
		block(base.x+box.x*k,y,box.width*k,depth*k,PACK_DETAIL)
		block(base.x+box.x*k,y,box.width*k,1,WATER_LINE)
	}
	for v,i in b.cells {
		x,y:=base.x+m*f32(i%ED_COLS),base.y+m*f32(i/ED_COLS)
		switch v {
		case .Empty:
		case .Solid: block(x,y,m,m,PACK_FIELD); block(x,y,m,1.5,alpha(LIGHT,185))
		case .Thorns:
			line(x,y+m,x+m*0.5,y+2,1.4,HOT)
			line(x+m*0.5,y+2,x+m,y+m,1.4,HOT)
		case .Ferry,.Ferry_Left: block(x,y+m*0.42,m,2,TEAL)
		case .Wind: rl.DrawRectangleLinesEx({x+2,y+2,m-4,m-4},1,alpha(TEAL,136))
		case .Crumble,.Belt: block(x,y+1,m,2,GOLD)
		}
	}
	for marker,k in ([2]int{b.spawn,b.exit}) {
		if !editor_cell_valid(marker) { continue }
		p:=base+Vec{(f32(marker%ED_COLS)+0.5)*m,(f32(marker/ED_COLS)+0.55)*m}
		if k==0 { rl.DrawCircleV(p,m*0.21,LIGHT) }
		else { rl.DrawRing(p,m*0.18,m*0.32,0,360,15,GOLD) }
	}
}

pack_cover_art :: proc(s:^Pack_Session,i:int) {
	r:=Rect{72,145,347,426}
	rw_card(r,TEAL,247)
	size:=f32(2.35) if ui_large_hud() else 2.12
	n:=pack_title(&s.layout)
	if s.bundled && ui_settings().vietnamese { n="Xưởng Thử Máy" }
	pack_name_draw(n,91,171,310,size,LIGHT)
	ui_copy("Room cover / layout preview","Bìa phòng / sơ đồ",91,204,19,TEAL)
	art:=Rect{91,235,309,239}
	block(art.x,art.y,art.width,art.height,PACK_WALL)
	pack_art({art.x,art.y+7,art.width,art.height*0.79},pack_room_theme(s,i),PACK_DETAIL)
	pack_cover_tiles(&s.layout.rooms[i].board,{art.x+18,art.y+22,art.width-36,art.height-13})
	n_clears:=0
	for j in 0..<pack_picker_count(s) { n_clears+=int(s.cleared[j]) }
	buf:[82]u8
	done:=fmt.bprintf(buf[:],"%d / %d %s",n_clears,pack_picker_count(s),ui_words("cleared","đã qua"))
	ui_copy(done,done,91,489,22,LIGHT)
	if s.practice { ui_copy("Last run: practice","Lượt trước: luyện tập",91,524,18,TEAL) }
	else if !s.allow_saves { ui_copy("Progress this session","Tiến độ trong phiên",91,524,18,TEAL) }
	else { ui_copy("Local progress only","Tiến độ chỉ trên máy",91,524,18,TEAL) }
}

pack_room_line :: proc(s:^Pack_Session,i:int,selected,hover:bool) {
	r:=pack_room_row(i)
	st:=pack_ui_state(s,i)
	ink:=LIGHT if ui_high_contrast() else (TEAL if st==.Cleared else LIGHT)
	edge:=GOLD if selected else (LIGHT if hover else alpha(ink,180))
	rw_card(r,edge,248)
	if selected {
		block(r.x+3,r.y+5,4,r.height-10,GOLD)
		rw_brackets({r.x+4,r.y+4,r.width-8,r.height-8},LIGHT if ui_high_contrast() else GOLD)
	}
	number(i+1,r.x+18,r.y+17,1.7,ink)
	pack_room_name_draw(s,i,r.x+59,r.y+17,1.82 if ui_large_hud() else 1.57,482,LIGHT)
	pack_state_icon({r.x+568,r.y+24},st,ink)
	en:=[Pack_UI_State]string{.Locked="LOCKED",.Ready="READY",.Cleared="CLEARED"}
	vi:=[Pack_UI_State]string{.Locked="ĐÃ KHÓA",.Ready="CÓ THỂ VÀO",.Cleared="ĐÃ QUA"}
	ui_label(en[st],vi[st],r.x+592,r.y+18,1.5,ink)
}

draw_pack_cover :: proc(g:^Game,selected:int) {
	s:=g.pack
	if s!=nil && s.echo_links { draw_echo_links_cover(g,selected); return }
	if s!=nil && s.district { draw_lien_khu_cover(g,selected); return }
	n:=pack_picker_count(s)
	if n<=0 { return }
	i:=clamp(selected,0,n-1)
	block(0,0,W,H,alpha(INK,242))
	if s.bundled { ui_label("TEST BENCHES / ROOM PACK","XƯỞNG THỬ MÁY / CHÙM PHÒNG",72,69,2.42,LIGHT) }
	else { ui_label("ROOM PACK","CHÙM PHÒNG",72,69,2.42,LIGHT) }
	ui_copy("Ordered rooms","Thứ tự phòng",444,109,24,TEAL)
	pack_cover_art(s,i)
	p,valid:=ui_pointer()
	hover:=pack_picker_hit(s,p) if valid else -1
	for j in 0..<n { pack_room_line(s,j,j==i,j==hover) }
	notes_e,notes_v:=PACK_NOTE_EN,PACK_NOTE_VI
	st:=pack_ui_state(s,i)
	msg_e,msg_v:="",""
	if st==.Locked {
		msg_e,msg_v="Clear the preceding room to open this one.","Vượt qua phòng liền trước để mở phòng này."
	} else if s.bundled && i<len(notes_e) { msg_e,msg_v=notes_e[i],notes_v[i] }
	else if st==.Cleared { msg_e,msg_v="Cleared. You can play this room again.","Đã qua. Bạn có thể chơi lại phòng này." }
	else { msg_e,msg_v="Ready to play.","Có thể vào phòng." }
	ui_copy(msg_e,msg_v,445,586,22 if ui_large_hud() else 19,LIGHT)
	a,b,c,d,e:[27]u8
	buf,pbuf:[110]u8
	label:=fmt.bprintf(buf[:],"%s / %s: %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Choose room","Chọn phòng"))
	ui_copy(label,label,73,649,18,LIGHT)
	if st!=.Locked {
		rw_key(ui_input_label(.Confirm,c[:]),433,641,104,GOLD)
		ui_label("ENTER ROOM","VÀO PHÒNG",553,650,1.45,LIGHT)
		practice:=fmt.bprintf(pbuf[:],"%s / %s",ui_input_label(.Practice,e[:]),ui_words("Practice","Luyện tập"))
		ui_copy(practice,practice,748,647,17,TEAL)
	}
	color:=LIGHT if valid && rl.CheckCollisionPointRec(p,PACK_UI_BACK) else TEAL
	rw_card(PACK_UI_BACK,color,245)
	rw_key(ui_input_label(.Back,d[:]),1011,643,102,color)
	ui_label("BACK","QUAY LẠI",1126,652,1.25,color)
}

draw_pack_hud :: proc(g:^Game) {
	s:=g.pack
	n:=pack_picker_count(s)
	if n==0 || s.index<0 || s.index>=n { return }
	rw_card({37,158,413,47},TEAL,241)
	buf:[82]u8
	mark:=fmt.bprintf(buf[:],"%s %d/%d",ui_words("PACK","CHÙM"),s.index+1,n)
	pack_name_draw(mark,49,174,94,1.32,TEAL)
	pack_room_name_draw(s,s.index,155,174,1.58 if ui_large_hud() else 1.42,282,LIGHT)
}

draw_pack_result :: proc(g:^Game) {
	s:=g.pack
	n:=pack_picker_count(s)
	if n==0 || s.index<0 || s.index>=n { return }
	block(0,0,W,H,alpha(INK,239))
	rw_card({261,136,758,437},TEAL)
	complete:=pack_complete(s) && !s.practice
	pack_state_icon({311,191},.Cleared,GOLD)
	if complete { ui_label("PACK CLEARED","ĐÃ QUA CẢ CHÙM",341,177,3,GOLD) }
	else if s.practice { ui_label("PRACTICE CLEAR","ĐÃ QUA PHÒNG TẬP",341,177,3,GOLD) }
	else { ui_label("ROOM CLEARED","ĐÃ QUA PHÒNG",341,177,3,GOLD) }
	pack_room_name_draw(s,s.index,294,244,2.16,692,LIGHT)
	if s.practice {
		ui_copy("Practice does not unlock rooms or save results.",
			"Luyện tập không mở khóa phòng và không lưu kết quả.",294,306,23,LIGHT)
	} else {
		r:=s.layout.rooms[s.index].meta.rules
		optional:=r.max_echoes>=0 || r.max_jumps>=0 || r.max_ticks>=0 || r.no_beacon
		if optional {
			if s.last.passed { ui_copy("Optional goal met","Đạt mục tiêu phụ",294,306,23,TEAL) }
			else { ui_copy("Room clear. Optional goal not met.","Đã qua phòng. Chưa đạt mục tiêu phụ.",294,306,23,LIGHT) }
		}
		if g.rec!=nil && s.portal && s.allow_saves {
			if complete {
				ui_copy("F6 / Replay    F7 / Summary","F6 / Phát lại    F7 / Tóm tắt",294,373,20,TEAL)
				ui_copy("Shift+F7 / Include verified proofs","Shift+F7 / Kèm bản ghi đã kiểm",294,409,20,TEAL)
			} else { ui_copy("F6 / Replay","F6 / Phát lại",294,373,20,TEAL) }
		}
		if s.notice!="" {
			notice:=s.notice
			if ui_settings().vietnamese {
				switch notice {
				case "VERIFIED PACK REPLAY SAVED": notice="Đã lưu bản phát lại đã kiểm"
				case "NO VERIFIED ROOM REPLAY AVAILABLE": notice="Không có bản phát lại đã kiểm"
				case "PACK REPLAY EXPORT DISABLED": notice="Đã tắt xuất bản phát lại"
				}
			}
			pack_name_draw(notice,294,454,688,1.42,TEAL)
		}
	}
	a,b:[28]u8
	f,g2:[128]u8
	next:=g.mode==.Review && !s.practice && s.index+1<n
	action:=ui_words("Next room","Phòng tiếp") if next else
		(ui_words("Finish practice","Kết thúc lượt tập") if g.mode==.Review && s.practice else ui_words("Pack cover","Bìa chùm phòng"))
	confirm:=fmt.bprintf(f[:],"%s / %s",ui_input_label(.Confirm,a[:]),action)
	back:=fmt.bprintf(g2[:],"%s / %s",ui_input_label(.Back,b[:]),ui_words("Pack cover","Bìa chùm phòng"))
	ui_copy(confirm,confirm,294,503,21,LIGHT)
	ui_copy(back,back,652,503,21,TEAL)
}
