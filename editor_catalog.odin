package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"
import rl "vendor:raylib"

ED_NAME_CAP :: 32
ED_ROOMS_CAP :: 24
ED_PAGE_ROOMS :: 8

Editor_Name :: struct {bytes:[ED_NAME_CAP]byte, len:int}
Editor_List :: struct {count:int,names:[ED_ROOMS_CAP]Editor_Name,tags:[ED_ROOMS_CAP]Editor_Tags}
Editor_Dialog :: enum {Closed, New_Copy, Open_Room, Rename, Export, Import_Picker, Import_Preview, Import_Copy, Author, Pack, Draft}

editor_current_name,editor_name_input:Editor_Name
editor_dialog:Editor_Dialog
editor_room_list,editor_full_list:Editor_List
editor_room_query:Editor_Name
editor_selected_room,editor_confirm_room:int
editor_dialog_note:string
editor_dirty:bool

Editor_Shelf_Stamp :: struct {
	modified:time.Time,
	device:u64,
	inode:u128,
	size:i64,
}
Editor_Shelf_Cache :: struct {
	folder:string,
	list:Editor_List,
	stamps:[ED_ROOMS_CAP]Editor_Shelf_Stamp,
	parsed_last:int,
}
editor_shelf,editor_shares:Editor_Shelf_Cache
ED_REFRESH_SHELF :: Rect{703,164,115,36}


editor_name_text :: proc(n:^Editor_Name) -> string { return transmute(string)n.bytes[:n.len] }
editor_name_byte :: proc(c:u8) -> bool {
	return ('a'<=c && c<='z') || ('A'<=c && c<='Z') || ('0'<=c && c<='9') || c=='-' || c=='_' || c==' '
}
editor_name_valid :: proc(s:string) -> bool {
	if len(s)==0 || len(s)>ED_NAME_CAP || s[0]==' ' || s[len(s)-1]==' ' { return false }
	letter:=false
	for c in transmute([]byte)s {
		if !editor_name_byte(c) { return false }
		letter=letter || c!='-' && c!='_' && c!=' '
	}
	return letter
}
editor_name_set :: proc(n:^Editor_Name,s:string) {
	n.len=min(len(s),ED_NAME_CAP)
	copy(n.bytes[:n.len],transmute([]byte)s[:n.len])
}
editor_catalog_path :: proc(root:string) -> string {
	if root=="" { return "" }
	return fmt.aprintf("%s/workshop-rooms",root)
}
editor_named_path :: proc(folder,name:string) -> string {
	if folder=="" || !editor_name_valid(name) { return "" }
	return fmt.aprintf("%s/%s.json",folder,name)
}
editor_catalog_dir_ok :: proc(folder:string) -> bool {
	if folder=="" { return false }
	fi,e:=os.lstat(folder,context.allocator)
	if e==.Not_Exist { return true }
	if e!=nil { return false }
	defer os.file_info_delete(fi,context.allocator)
	return fi.type==.Directory
}
editor_catalog_list :: proc(folder:string,include_meta:=false,cache:^Editor_Shelf_Cache=nil,force:=false) -> (out:Editor_List) {
	stamps:[ED_ROOMS_CAP]Editor_Shelf_Stamp
	if cache!=nil {
		cache.parsed_last=0
		if folder!=cache.folder {
			delete(cache.folder)
			cache.folder=strings.clone(folder)
			cache.list={}
		}
	}
	// On reopen or refresh compare on-disk stamps; typing only refilters
	// the in-memory result. Forced refresh handles same-stamp changes.
	defer if cache!=nil { cache.list=out; cache.stamps=stamps }
	if !editor_catalog_dir_ok(folder) { return }
	files,e:=os.read_directory_by_path(folder,ED_ROOMS_CAP*4,context.allocator)
	if e!=nil { return }
	defer {
		for f in files { os.file_info_delete(f,context.allocator) }
		delete(files)
	}
	for f in files {
		if f.type!=.Regular || !strings.has_suffix(f.name,".json") || out.count>=ED_ROOMS_CAP { continue }
		name:=f.name[:len(f.name)-5]
		if !editor_name_valid(name) { continue }
		at:=out.count
		for at>0 && name<editor_name_text(&out.names[at-1]) {
			out.names[at],out.tags[at],stamps[at]=out.names[at-1],out.tags[at-1],stamps[at-1]
			at-=1
		}
		editor_name_set(&out.names[at],name)
		out.tags[at]={}
		stamp:=Editor_Shelf_Stamp{f.modification_time,f.device,f.inode,f.size}
		stamps[at]=stamp
		if include_meta && f.size>0 && f.size<=ED_FILE_CAP {
			found:=false
			if cache!=nil && !force {
				for j in 0..<cache.list.count {
					if stamp==cache.stamps[j] && name==editor_name_text(&cache.list.names[j]) {
						out.tags[at]=cache.list.tags[j]
						found=true
						break
					}
				}
			}
			if !found {
				if cache!=nil { cache.parsed_last+=1 }
				path:=editor_named_path(folder,name)
				defer delete(path)
				r:Editor_Room
				p:Editor_Proof
				m:Editor_Metadata
				if editor_read_file(path,&r,&p,metadata=&m,verify_replay=false) {
					out.tags[at]=editor_room_tags(&r,m)
				}
			}
		}
		out.count+=1
	}
	return
}
editor_named_save :: proc(folder,name:string,r:^Editor_Room,tape:[]u8,create_only:bool,metadata:^Editor_Metadata=nil,goal_checksum:u64=0) -> bool {
	if !editor_catalog_dir_ok(folder) { return false }
	path:=editor_named_path(folder,name)
	defer delete(path)
	if path=="" { return false }
	if create_only {
		if editor_catalog_list(folder).count>=ED_ROOMS_CAP { return false }
	} else {
		form,err:=os.lstat(path,context.allocator)
		if err!=nil { return false }
		defer os.file_info_delete(form,context.allocator)
		if form.type!=.Regular { return false }
	}
	return editor_write_file(folder,path,r,tape,create_only,metadata,goal_checksum)
}

editor_new_name_dialog :: proc(duplicate:bool) {
	editor_name_input={}
	if duplicate {
		if editor_current_name.len>0 {
			old:=editor_name_text(&editor_current_name)
			editor_name_set(&editor_name_input,old[:min(len(old),ED_NAME_CAP-5)])
			copy(editor_name_input.bytes[editor_name_input.len:],transmute([]byte)string(" copy"))
			editor_name_input.len+=5
		} else { editor_name_set(&editor_name_input,"Room copy") }
	}
	editor_dialog_note="New named file. Existing files will not be replaced."
	editor_dialog=.New_Copy
}
editor_store_current :: proc(new_copy:bool) -> bool {
	// A named draft may be unfinished, but never publish a proof for bad geometry.
	editor_validate_draft()
	root:=rec_directory()
	defer delete(root)
	folder:=editor_catalog_path(root)
	defer delete(folder)
	name:=&editor_name_input if new_copy else &editor_current_name
	n:=editor_certificate.len if editor_validation.problem=="" && editor_has_proof() else 0
	if !editor_name_valid(editor_name_text(name)) {
		editor_dialog_note="Use 1-32 letters, digits, spaces, dashes or underscores."
		return false
	}
	if !editor_named_save(folder,editor_name_text(name),&editor_draft,editor_certificate.tape[:n],new_copy,&editor_meta,editor_certificate.goal_checksum if editor_has_goal_proof() else 0) {
		editor_dialog_note="Name exists, room shelf full, or storage unavailable."
		editor_status="Room not saved. Existing files were not replaced."
		return false
	}
	editor_current_name=name^
	editor_local_draft_name={}
	editor_dirty=false
	editor_status="Saved named room and validated replay." if n>0 else "Saved named workshop room."
	return true
}
editor_ascii_fold :: proc(c:u8) -> u8 { return c+'a'-'A' if c>='A' && c<='Z' else c }
editor_name_matches :: proc(name,query:string) -> bool {
	if query=="" { return true }
	if len(query)>len(name) { return false }
	for start in 0..=len(name)-len(query) {
		ok:=true
		for i in 0..<len(query) {
			if editor_ascii_fold(name[start+i])!=editor_ascii_fold(query[i]) { ok=false; break }
		}
		if ok { return true }
	}
	return false
}
editor_tag_query :: proc(name,query:string,tags:Editor_Tags) -> bool {
	words:=strings.fields(query)
	defer delete(words)
	for word in words {
		ok:=editor_name_matches(name,word)
		if !ok {
			for tag in Editor_Tag {
				if tag not_in tags { continue }
				label,alias:=editor_tag_text(tag)
				if editor_name_matches(label,word) || editor_name_matches(alias,word) { ok=true; break }
			}
		}
		if !ok { return false }
	}
	return true
}
editor_catalog_filter :: proc(input:^Editor_List,query:string) -> (out:Editor_List) {
	for i in 0..<input.count {
		if editor_tag_query(editor_name_text(&input.names[i]),query,input.tags[i]) {
			out.names[out.count],out.tags[out.count]=input.names[i],input.tags[i]
			out.count+=1
		}
	}
	return
}
editor_rebuild_shelf :: proc(importing,force:bool) {
	root:=rec_directory()
	defer delete(root)
	folder:=editor_share_path(root) if importing else editor_catalog_path(root)
	defer delete(folder)
	cache:=&editor_shares if importing else &editor_shelf
	editor_full_list=editor_catalog_list(folder,true,cache,force)
	editor_room_list=editor_catalog_filter(&editor_full_list,editor_name_text(&editor_room_query))
	editor_selected_room,editor_confirm_room=0,-1
}
editor_open_room_dialog :: proc(importing:=false) {
	editor_room_query={}
	editor_rebuild_shelf(importing,false)
	editor_import_previewed=false
	editor_dialog=.Import_Picker if importing else .Open_Room
	editor_dialog_note="Choose a JSON from workshop-share to preview."
	if !importing { editor_dialog_note="Choose a room. The last row opens the legacy file read-only." }
}
editor_load_choice :: proc(i:int) -> bool {
	root:=rec_directory()
	defer delete(root)
	path:string
	name:Editor_Name
	if i==editor_room_list.count { path=editor_path(root) }
	else if i>=0 && i<editor_room_list.count {
		dir:=editor_catalog_path(root)
		defer delete(dir)
		if editor_catalog_dir_ok(dir) {
			name=editor_room_list.names[i]
			path=editor_named_path(dir,editor_name_text(&name))
		}
	}
	defer delete(path)
	return editor_job_read(.Room,path,name)
}

editor_name_keys :: proc(n:^Editor_Name) -> bool {
	changed:=false
	if rl.IsKeyPressed(.BACKSPACE) && n.len>0 { n.len-=1; changed=true }
	for {
		c:=rl.GetCharPressed()
		if c==0 { break }
		if c>0 && c<128 && editor_name_byte(u8(c)) && n.len<ED_NAME_CAP {
			n.bytes[n.len]=u8(c)
			n.len+=1
			changed=true
		}
	}
	return changed
}
editor_dialog_input :: proc(point:Vec,tap:bool) {
	if editor_dialog==.Draft { editor_draft_input(point,tap); return }
	if editor_dialog==.Pack { editor_pack_ui_input(point,tap); return }
	if editor_dialog==.Author { editor_author_input(point,tap); return }
	if rl.IsKeyPressed(.TAB) || tap && editor_hover(point,{828,164,120,36}) {
		editor_dialog=.Closed
		editor_import_previewed=false
		return
	}
	confirm:=rl.IsKeyPressed(.ENTER)
	if editor_dialog==.Import_Preview {
		if confirm || tap && editor_hover(point,{754,372,194,43}) { editor_start_exchange(.Import_Copy) }
		return
	}
	if editor_dialog==.New_Copy || editor_dialog==.Rename || editor_dialog==.Export || editor_dialog==.Import_Copy {
		if editor_dialog==.Export && (rl.IsKeyPressed(.F6) || tap && editor_hover(point,ED_EXPORT_REPLAY)) {
			editor_export_toggle()
			return
		}
		editor_name_keys(&editor_name_input)
		if confirm || tap && editor_hover(point,{796,366,152,42}) {
			ok:=editor_store_current(true) if editor_dialog==.New_Copy else editor_commit_exchange(editor_dialog)
			if ok { editor_dialog=.Closed }
		}
		return
	}
	if rl.IsKeyPressed(.F5) || tap && editor_hover(point,ED_REFRESH_SHELF) {
		editor_rebuild_shelf(editor_dialog==.Import_Picker,true)
		editor_dialog_note="Refreshed from disk. Current draft unchanged."
		return
	}
	if editor_name_keys(&editor_room_query) {
		editor_room_list=editor_catalog_filter(&editor_full_list,editor_name_text(&editor_room_query))
		editor_selected_room,editor_confirm_room=0,-1
	}
	count:=editor_room_list.count+int(editor_dialog==.Open_Room)
	if count==0 { return }
	move:=int(rl.IsKeyPressed(.DOWN)) - int(rl.IsKeyPressed(.UP))
	move+=(int(rl.IsKeyPressed(.PAGE_DOWN))-int(rl.IsKeyPressed(.PAGE_UP)))*ED_PAGE_ROOMS
	if move!=0 {
		editor_selected_room=clamp(editor_selected_room+move,0,count-1)
		editor_confirm_room=-1
	}
	page:=editor_selected_room/ED_PAGE_ROOMS*ED_PAGE_ROOMS
	for i in page..<min(count,page+ED_PAGE_ROOMS) {
		if tap && editor_hover(point,editor_dialog_row(i-page)) {
			if editor_selected_room!=i { editor_confirm_room=-1 }
			editor_selected_room=i
			confirm=true
		}
	}
	if confirm {
		if editor_dialog==.Import_Picker {
			editor_preview_choice(editor_selected_room)
		} else if editor_dirty && editor_confirm_room!=editor_selected_room {
			editor_confirm_room=editor_selected_room
			editor_dialog_note="Unsaved changes: press Enter or click this room again to discard."
		} else { _=editor_load_choice(editor_selected_room) }
	}
}

editor_dialog_row :: proc(i:int) -> Rect { return {332,254+f32(i)*25,616,24} }
editor_dialog_draw :: proc(point:Vec) {
	if editor_dialog==.Draft { editor_draft_draw(point); return }
	if editor_dialog==.Pack { editor_pack_ui_draw(point); return }
	block(0,0,W,H,alpha(INK,204))
	rl.DrawRectangleRounded({303,146,674,370},0.11,6,INK)
	rl.DrawRectangleRoundedLinesEx({303,146,674,370},0.11,6,2,alpha(TEAL,190))
	editor_draw_button({828,164,120,36},"CANCEL TAB",LIGHT,false,point)
	switch editor_dialog {
	case .New_Copy,.Rename,.Export,.Import_Copy:
		title:="SAVE A NAMED COPY"
		label:="SAVE NEW"
		switch editor_dialog {
		case .Rename: title,label="RENAME SAVED ROOM","RENAME"
		case .Export: title,label="EXPORT OFFLINE JSON","EXPORT NEW"
		case .Import_Copy: title,label="SAVE INSPECTED COPY","IMPORT NEW"
		case .Closed,.New_Copy,.Open_Room,.Import_Picker,.Import_Preview,.Author,.Pack,.Draft:
		}
		rw_text(title,332,177,25,LIGHT)
		rw_text("Room name",332,251,17,LIGHT)
		block(332,283,616,46,alpha(TEAL,26))
		rl.DrawRectangleLinesEx({332,283,616,46},1,TEAL)
		rw_text(editor_name_text(&editor_name_input),346,294,22,LIGHT)
		if editor_dialog==.Export {
			replay_label:="[ ]  ATTACH REPLAY  /  F6"
			if editor_export_replay { replay_label="[X]  ATTACH REPLAY  /  F6" }
			available:=editor_proof_export_reason(&editor_draft,&editor_certificate,editor_proof_stale)==""
			editor_draw_button(ED_EXPORT_REPLAY,replay_label,TEAL if available else GOLD,editor_export_replay,point)
		}
		editor_draw_button({796,366,152,42},label,TEAL,true,point)
	case .Open_Room,.Import_Picker:
		editor_draw_button(ED_REFRESH_SHELF,"REFRESH F5",TEAL,false,point)
		rw_text("OPEN WORKSHOP ROOM" if editor_dialog==.Open_Room else "PREVIEW LOCAL JSON",332,177,25,LIGHT)
		rw_text("FILTER:",332,220,15,TEAL)
		q:=editor_name_text(&editor_room_query)
		rw_text(q if len(q)>0 else "type room name or mechanism tag",403,218,17,LIGHT)
		count:=editor_room_list.count+int(editor_dialog==.Open_Room)
		page:=editor_selected_room/ED_PAGE_ROOMS*ED_PAGE_ROOMS
		for i in page..<min(count,page+ED_PAGE_ROOMS) {
			caption:="LEGACY ROOM  [copy only]" if i==editor_room_list.count else editor_name_text(&editor_room_list.names[i])
			b:=editor_dialog_row(i-page)
			editor_draw_button(b,"",LIGHT,editor_selected_room==i,point)
			rw_text(caption,i32(b.x+10),i32(b.y+4),14,LIGHT)
		}
		if count==0 { rw_text("No matching JSON files.",332,264,16,GOLD) }
		if editor_selected_room<editor_room_list.count {
			editor_draw_tags(editor_room_list.tags[editor_selected_room],332,447,605)
		}
		rw_text("UP/DOWN, PGUP/PGDN / ENTER to choose",332,466,15,TEAL)
	case .Import_Preview: editor_preview_draw(point)
	case .Author: editor_author_draw(point)
	case .Closed,.Pack,.Draft:
	}
	rw_text(editor_dialog_note,332,491,14,GOLD)
}
