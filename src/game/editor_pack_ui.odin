package game

import "core:fmt"
import rl "vendor:raylib"

Editor_Pack_Page :: enum {Compose, Browse, Export_Check, Import_Check, Preview, Export_Copy, Import_Copy}
Editor_Pack_Item :: struct {source:Editor_Name,label:[64]u8,label_len:int, inventory:Editor_Pack_Inventory}
Editor_Pack_Inventory :: struct {channels:[ED_TRACE_CAP]Editor_Pack_Channel,count:u8}
Editor_Pack_Channel :: struct {id:u8,record_ticks,gate_ticks:u16}
editor_pack_inventory :: proc(r:^Editor_Room) -> (out:Editor_Pack_Inventory) {
	for c,id in r.trace_channels {
		if c.gate==0 || c.zone.first==0 || c.button==0 || c.sensor==0 { continue }
		out.channels[out.count]={u8(id+1),c.zone.record_ticks,c.gate_ticks}
		out.count+=1
	}
	return
}
Editor_Pack_Modal :: struct {
	page:Editor_Pack_Page,
	list:Editor_List,
	items:[ED_PACK_ROOMS]Editor_Pack_Item,
	count,library_at,chosen_at,preview_at,label_field,bad_inputs:int,
	name:[64]u8,
	name_len:int,
	label_input:Editor_Notes,
	file:Editor_Name,
	board:Pack_Layout,
	proofs:Editor_Pack_Proofs,
	check:Editor_Pack_Check,
	include_replay,include_optical,preview_import:bool,
	note:string,
}
editor_pack:Editor_Pack_Modal
ED_PACK_ROW :: 29
ED_PACK_BACK :: Rect{873,138,120,36}
ED_PACK_ACTION :: Rect{788,532,205,39}
ED_PACK_BROWSE :: Rect{288,532,190,39}
ED_PACK_REPLAY :: Rect{489,532,284,39}
ED_PACK_TITLE :: Rect{280,179,546,45}
ED_PACK_LABEL :: Rect{647,473,346,37}
ED_PACK_OPTICAL :: Rect{832,183,161,37}

editor_pack_first :: proc() {
	m:=&editor_pack
	m^={}
	root:=rec_directory()
	defer delete(root)
	folder:=editor_catalog_path(root)
	defer delete(folder)
	m.list=editor_catalog_list(folder)
	_=pack_name_set(&m.name,&m.name_len,"Workshop pack")
	m.note="Choose saved rooms only. Notes and replay stay private by default."
	editor_dialog=.Pack
}
editor_pack_browse :: proc() {
	m:=&editor_pack
	root:=rec_directory()
	defer delete(root)
	folder:=editor_pack_dir(root,true)
	defer delete(folder)
	m.list=editor_pack_list(folder)
	m.library_at=0
	m.page=.Browse
	m.note="Choose a known local file from workshop-pack-share to inspect it."
}
editor_pack_add :: proc(i:int) -> bool {
	m:=&editor_pack
	if i<0 || i>=m.list.count { return false }
	name:=editor_name_text(&m.list.names[i])
	for j in 0..<m.count {
		if name==editor_name_text(&m.items[j].source) {
			m.note="That saved room is already selected."
			return false
		}
	}
	if m.count>=ED_PACK_ROOMS {
		m.note="Seven rooms maximum. Remove a room before adding another."
		return false
	}
	r:=&m.items[m.count]
	r.source=m.list.names[i]
	if !pack_name_set(&r.label,&r.label_len,name) { return false }
	root:=rec_directory()
	defer delete(root)
	folder:=editor_catalog_path(root)
	defer delete(folder)
	board:Pack_Room
	ignored:Editor_Proof
	if ok,_:=editor_pack_source(folder,name,&board,&ignored); !ok {
		m.note=ui_words("Room missing or invalid; not assigned.","Phòng không còn hoặc không hợp lệ, chưa được xếp.")
		return false
	}
	r.inventory=editor_pack_inventory(&board.board)
	m.chosen_at=m.count
	m.count+=1
	m.note="Room added. PgUp/PgDn moves it in the play order."
	return true
}
editor_pack_move :: proc(delta:int) {
	m:=&editor_pack
	a,b:=m.chosen_at,m.chosen_at+delta
	if a<0 || a>=m.count || b<0 || b>=m.count { return }
	m.items[a],m.items[b]=m.items[b],m.items[a]
	m.chosen_at=b
}
editor_pack_remove :: proc() {
	m:=&editor_pack
	if m.chosen_at<0 || m.chosen_at>=m.count { return }
	for i in m.chosen_at..<m.count-1 { m.items[i]=m.items[i+1] }
	m.count-=1
	m.chosen_at=clamp(m.chosen_at,0,max(0,m.count-1))
}
editor_pack_label_begin :: proc(room:bool) {
	m:=&editor_pack
	label:=string(m.name[:m.name_len])
	if room {
		if m.chosen_at<0 || m.chosen_at>=m.count { return }
		i:=&m.items[m.chosen_at]
		label=string(i.label[:i.label_len])
	}
	_=editor_notes_set(&m.label_input,label)
	m.label_field=2 if room else 1
	m.note="Type a label (64 UTF-8 bytes maximum), Enter applies, Tab cancels."
}
editor_pack_label_input :: proc() {
	m:=&editor_pack
	if rl.IsKeyPressed(.TAB) { m.label_field=0; return }
	if rl.IsKeyPressed(.BACKSPACE) { editor_notes_back(&m.label_input) }
	for {
		c:=rl.GetCharPressed()
		if c==0 { break }
		if c<32 { continue }
		n:=m.label_input
		if editor_notes_add(&n,rune(c)) && n.len<=64 { m.label_input=n }
	}
	if !rl.IsKeyPressed(.ENTER) { return }
	text:=editor_notes_text(&m.label_input)
	ok:=false
	if m.label_field==1 { ok=pack_name_set(&m.name,&m.name_len,text) }
	else {
		i:=&m.items[m.chosen_at]
		ok=pack_name_set(&i.label,&i.label_len,text)
	}
	if ok { m.label_field=0; m.note="Label applied." }
	else { m.note="Choose a non-empty, valid UTF-8 label of at most 64 bytes." }
}
editor_pack_compose :: proc() {
	m:=&editor_pack
	if m.count==0 { m.note="Add a saved room before exporting."; return }
	root:=rec_directory()
	defer delete(root)
	folder:=editor_catalog_path(root)
	defer delete(folder)
	m.board,m.proofs,m.bad_inputs={}, {},0
	m.board.name,m.board.name_len,m.board.count=m.name,m.name_len,m.count
	for i in 0..<m.count {
		s:=&m.items[i]
		r:=&m.board.rooms[i]
		r.name,r.name_len=s.label,s.label_len
		ok,bad:=editor_pack_source(folder,editor_name_text(&s.source),r,&m.proofs[i])
		if !ok {
			m.note="A selected room is missing or invalid. Nothing was written."
			return
		}
		if editor_trace_present(&r.board) && !r.board.mix {
			m.note=ui_words("A Trace room must enable mixed E (Ctrl+M), then be saved again.","Phòng Dấu Vọng cần bật E phối hợp (Ctrl+M) rồi lưu lại.")
			return
		}
		s.inventory=editor_pack_inventory(&r.board)
		if bad { m.bad_inputs+=1 }
	}
	if pack_format(&m.board)==PACK_OPTICAL_VERSION && !m.include_optical {
		m.note=ui_words("F5 explicitly enables a V2 Optical Pack. Nothing written.","Bấm F5 để cho phép Gói Dấu Vọng V2. Chưa ghi tệp.")
		return
	}
	if !m.include_replay { m.proofs,m.bad_inputs={},0 }
	if !editor_pack_check_begin(&m.check,&m.board,&m.proofs,false) {
		m.note="Invalid room/layout, rules, label, or duplicate canonical ID."
		return
	}
	m.page=.Export_Check
}
editor_pack_inspect :: proc() {
	m:=&editor_pack
	if m.library_at<0 || m.library_at>=m.list.count { return }
	root:=rec_directory()
	defer delete(root)
	folder:=editor_pack_dir(root,true)
	defer delete(folder)
	m.file=m.list.names[m.library_at]
	m.board,m.proofs={},{}
	if !editor_pack_read(folder,editor_name_text(&m.file),&m.board,&m.proofs) {
		m.note="Pack rejected: invalid data, layout or receipt. No files changed."
		return
	}
	if pack_format(&m.board)==PACK_OPTICAL_VERSION && !m.include_optical {
		m.note=ui_words("Enable V2 with F5 before validating this Optical Pack.","Bấm F5 để cho phép V2 trước khi kiểm tra Gói Dấu Vọng.")
		return
	}
	if !editor_pack_check_begin(&m.check,&m.board,&m.proofs,true) {
		m.note="Pack rejected: invalid data, layout or receipt. No files changed."
		return
	}
	m.preview_at=0
	m.page=.Import_Check
}
editor_pack_save_choice :: proc(importing:bool) {
	m:=&editor_pack
	root:=rec_directory()
	defer delete(root)
	folder:=editor_pack_dir(root,!importing)
	defer delete(folder)
	if (pack_format(&m.board)==PACK_OPTICAL_VERSION && !m.include_optical) || !editor_pack_save(folder,editor_name_text(&m.file),&m.board,&m.proofs) {
		m.note="Invalid name, file already exists, or storage unavailable. Nothing replaced."
		return
	}
	editor_dialog=.Closed
	editor_status="Verified pack imported as a new local copy." if importing else "Pack exported as a new file in workshop-pack-share."
}

editor_pack_check_ui :: proc() {
	m:=&editor_pack
	importing:=m.page==.Import_Check
	editor_pack_check_step(&m.check)
	if m.check.running { return }
	if !m.check.ok {
		m.page=.Browse
		m.note="A replay failed exact verification. No copy created."
		return
	}
	m.note="Checked. Nothing has been written yet."
	m.preview_import=importing
	if importing || pack_format(&m.board)==PACK_OPTICAL_VERSION {
		m.preview_at=0
		m.page=.Preview
		return
	}
	m.page=.Export_Copy
	editor_name_set(&m.file,"Workshop pack")
}
editor_pack_ui_input :: proc(point:Vec,tap:bool) {
	m:=&editor_pack
	if m.label_field>0 { editor_pack_label_input(); return }
	if rl.IsKeyPressed(.TAB) || tap && editor_hover(point,ED_PACK_BACK) {
		editor_dialog=.Closed
		m.check.running=false
		return
	}
	enter:=rl.IsKeyPressed(.ENTER) || tap && editor_hover(point,ED_PACK_ACTION)
	if m.page==.Export_Check || m.page==.Import_Check { editor_pack_check_ui(); return }
	if m.page==.Export_Copy || m.page==.Import_Copy {
		editor_name_keys(&m.file)
		if enter { editor_pack_save_choice(m.page==.Import_Copy) }
		return
	}
	move:=int(rl.IsKeyPressed(.DOWN))-int(rl.IsKeyPressed(.UP))
	if m.page==.Preview {
		m.preview_at=clamp(m.preview_at+move,0,m.board.count-1)
		for i in 0..<m.board.count {
			if tap && editor_hover(point,{288,262+f32(i*ED_PACK_ROW),386,26}) { m.preview_at=i }
		}
		if enter {
			if m.preview_import {
				old:=m.file
				text:=editor_name_text(&old)
				editor_name_set(&m.file,fmt.tprintf("%s copy",text[:min(len(text),ED_NAME_CAP-5)]))
				m.page=.Import_Copy
			} else {
				editor_name_set(&m.file,"Workshop pack")
				m.page=.Export_Copy
			}
			m.note="Confirm a new local filename. Existing packs and your draft stay unchanged."
		}
		return
	}
	if rl.IsKeyPressed(.F5) || tap && editor_hover(point,ED_PACK_OPTICAL) {
		m.include_optical=!m.include_optical
		m.note=ui_words("V2 Optical Pack opted in. Replay is a separate choice.","Đã cho phép Gói Dấu Vọng V2. Replay là lựa chọn riêng.") if m.include_optical else
			ui_words("Optical Pack V2 is off. Ordinary packets are unchanged.","Đã tắt Gói Dấu Vọng V2. Gói cũ không đổi.")
		return
	}
	m.library_at=clamp(m.library_at+move,0,max(0,m.list.count-1))
	start:=m.library_at/8*8
	for i in start..<min(m.list.count,start+8) {
		if tap && editor_hover(point,{288,262+f32((i-start)*ED_PACK_ROW),341,26}) {
			m.library_at=i
			if m.page==.Compose { _=editor_pack_add(i) }
			else { editor_pack_inspect() }
			return
		}
	}
	if m.page==.Browse { if enter { editor_pack_inspect() }; return }
	for i in 0..<m.count {
		if tap && editor_hover(point,{647,262+f32(i*ED_PACK_ROW),346,26}) { m.chosen_at=i }
	}
	if rl.IsKeyPressed(.F7) || tap && editor_hover(point,ED_PACK_BROWSE) { editor_pack_browse(); return }
	if rl.IsKeyPressed(.F6) || tap && editor_hover(point,ED_PACK_REPLAY) {
		m.include_replay=!m.include_replay
		m.note="Replay opted in: each included tape must pass a fresh, scoped simulation." if m.include_replay else "Replay excluded. Private notes are always excluded."
	}
	if rl.IsKeyPressed(.F4) || tap && editor_hover(point,ED_PACK_TITLE) { editor_pack_label_begin(false); return }
	if rl.IsKeyPressed(.F3) || tap && editor_hover(point,ED_PACK_LABEL) { editor_pack_label_begin(true); return }
	if rl.IsKeyPressed(.RIGHT) { _=editor_pack_add(m.library_at) }
	if rl.IsKeyPressed(.LEFT) { m.chosen_at=max(0,m.chosen_at-1) }
	if rl.IsKeyPressed(.DELETE) { editor_pack_remove() }
	if rl.IsKeyPressed(.PAGE_UP) { editor_pack_move(-1) }
	if rl.IsKeyPressed(.PAGE_DOWN) { editor_pack_move(1) }
	if enter { editor_pack_compose() }
}

editor_pack_ui_draw :: proc(point:Vec) {
	m:=&editor_pack
	block(0,0,W,H,alpha(INK,223))
	block(265,125,750,505,INK)
	rl.DrawRectangleLinesEx({265,125,750,505},2,TEAL)
	rw_text("WORKSHOP  /  LOCAL PACKS",288,142,23,LIGHT)
	editor_draw_button(ED_PACK_BACK,"CLOSE TAB",LIGHT,false,point)
	switch m.page {
	case .Compose,.Browse:
		caption:=ui_words("[X] OPTICAL V2 / F5","[X] DẤU VỌNG V2 / F5") if m.include_optical else
			ui_words("[ ] OPTICAL V2 / F5","[ ] DẤU VỌNG V2 / F5")
		editor_draw_button(ED_PACK_OPTICAL,caption,GOLD,m.include_optical,point)
		if m.page==.Compose {
			editor_draw_button(ED_PACK_TITLE,"",TEAL,m.label_field==1,point)
			ui_vi_draw(editor_notes_text(&m.label_input) if m.label_field==1 else string(m.name[:m.name_len]),300,192,1.28,LIGHT)
			rw_text("ROOM SHELF",288,237,16,TEAL)
			rw_text("ORDER / PGUP PGDN / DEL",647,237,16,TEAL)
			editor_draw_button(ED_PACK_LABEL,"LABEL SELECTED ROOM  /  F3",TEAL,m.label_field==2,point)
		} else { rw_text("LOCAL FILES IN WORKSHOP-PACK-SHARE",288,237,17,TEAL) }
		start:=m.library_at/8*8
		for i in start..<min(m.list.count,start+8) {
			box:=Rect{288,262+f32((i-start)*ED_PACK_ROW),341,26}
			editor_draw_button(box,editor_name_text(&m.list.names[i]),LIGHT,m.library_at==i,point)
		}
		if m.list.count==0 { rw_text("No saved entries.",288,279,15,GOLD) }
		if m.page==.Compose {
			for i in 0..<m.count {
				box:=Rect{647,262+f32(i*ED_PACK_ROW),346,26}
				editor_draw_button(box,fmt.tprintf("%d.",i+1),TEAL,m.chosen_at==i,point)
				item:=&m.items[i]
				text:=editor_notes_text(&m.label_input) if m.label_field==2 && m.chosen_at==i else string(item.label[:item.label_len])
				ui_vi_draw(text,676,box.y+5,0.96,LIGHT)
			}
			if m.count>0 {
				editor_pack_inventory_draw(&m.items[m.chosen_at].inventory,647,511,true)
			}
			editor_draw_button(ED_PACK_BROWSE,"BROWSE IMPORT F7",TEAL,false,point)
			editor_draw_button(ED_PACK_REPLAY,"[X] INCLUDE REPLAY / F6" if m.include_replay else "[ ] INCLUDE REPLAY / F6",GOLD,m.include_replay,point)
			editor_draw_button(ED_PACK_ACTION,"PREPARE EXPORT",TEAL,true,point)
		} else { editor_draw_button(ED_PACK_ACTION,"VALIDATE PREVIEW",TEAL,true,point) }
	case .Export_Check,.Import_Check:
		rw_text(fmt.tprintf("ROOM %d / %d  |  checking exact replay",min(m.check.index+1,m.board.count),m.board.count),300,275,21,TEAL)
		if m.check.started {
			rw_text(fmt.tprintf("%d / %d input steps",m.check.run.done,m.check.run.total),300,320,18,LIGHT)
		}
		rw_text("Tab cancels. No files have been written.",300,366,17,LIGHT)
	case .Preview:
		ui_vi_draw(pack_title(&m.board),288,198,1.4,TEAL)
		for i in 0..<m.board.count {
			box:=Rect{288,262+f32(i*ED_PACK_ROW),386,26}
			editor_draw_button(box,fmt.tprintf("%d.",i+1),TEAL,m.preview_at==i,point)
			ui_vi_draw(pack_room_name(&m.board.rooms[i]),328,box.y+5,0.96,LIGHT)
		}
		r:=&m.board.rooms[m.preview_at]
		editor_draw_goal_caps(r.meta.rules,690,270)
		p:=&m.proofs[m.preview_at]
		rw_text("No input replay" if p.len==0 else "Challenge replay verified" if p.goal_checksum!=0 else "Portal replay verified",690,374,16,TEAL)
		inventory:=editor_pack_inventory(&r.board)
		editor_pack_inventory_draw(&inventory,690,398,false)
		if pack_format(&m.board)==PACK_OPTICAL_VERSION { ui_copy("Optical Pack / V2","Gói Dấu Vọng / V2",690,242,16,GOLD) }
		editor_draw_button(ED_PACK_ACTION,"IMPORT AS NEW" if m.preview_import else "PREPARE NEW FILE",TEAL,true,point)
	case .Export_Copy,.Import_Copy:
		rw_text("Pick a new safe filename",300,253,21,LIGHT)
		rw_text(fmt.tprintf("%d verified replay(s), %d omitted",m.check.verified,m.check.omitted+(m.bad_inputs if m.page==.Export_Copy else 0)),300,355,15,TEAL)
		block(300,292,620,45,alpha(TEAL,30))
		rw_text(editor_name_text(&m.file),314,302,21,LIGHT)
		editor_draw_button(ED_PACK_ACTION,"SAVE NEW COPY",TEAL,true,point)
	}
	rw_text(m.note,288,592,14,GOLD)
}

editor_pack_inventory_draw :: proc(inv:^Editor_Pack_Inventory,x,y:i32,compact:bool) {
	if inv.count==0 { return }
	if compact {
		ui_copy("Trace gates","Cổng Dấu Vọng",x,y,12,GOLD)
		for c,i in inv.channels[:inv.count] {
			badge:=fmt.tprintf("%d:%d",c.id,c.gate_ticks) if c.gate_ticks!=0 else fmt.tprintf("%d:%s",c.id,ui_words("L","C"))
			rw_text(badge,x+89+i32(i)*53,y,12,LIGHT)
		}
		return
	}
	for c,i in inv.channels[:inv.count] {
		gate:=fmt.tprintf("%d %s",c.gate_ticks,ui_words("tick gate","tick mở")) if c.gate_ticks>0 else ui_words("latched gate","cổng chốt")
		rw_text(fmt.tprintf("%s %d · %s %d · %s",ui_words("Ch","Kênh"),c.id,ui_words("Record","Ghi"),c.record_ticks,gate),x,y+i32(23*i),14,LIGHT)
	}
}
