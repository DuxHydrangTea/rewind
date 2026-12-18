package main

import "core:fmt"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

ED_NAME_CAP :: 32
ED_ROOMS_CAP :: 24
ED_PAGE_ROOMS :: 8

Editor_Name :: struct {bytes:[ED_NAME_CAP]byte, len:int}
Editor_List :: struct {count:int,names:[ED_ROOMS_CAP]Editor_Name}
Editor_Dialog :: enum {Closed, New_Copy, Open_Room}

editor_current_name,editor_name_input:Editor_Name
editor_dialog:Editor_Dialog
editor_room_list:Editor_List
editor_selected_room,editor_confirm_room:int
editor_dialog_note:string
editor_dirty:bool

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
editor_catalog_list :: proc(folder:string) -> (out:Editor_List) {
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
			out.names[at]=out.names[at-1]
			at-=1
		}
		editor_name_set(&out.names[at],name)
		out.count+=1
	}
	return
}
editor_named_save :: proc(folder,name:string,r:^Editor_Room,tape:[]u8,create_only:bool) -> bool {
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
	return editor_write_file(folder,path,r,tape,create_only)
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
	root:=rec_directory()
	defer delete(root)
	folder:=editor_catalog_path(root)
	defer delete(folder)
	name:=&editor_name_input if new_copy else &editor_current_name
	n:=editor_certificate.len if editor_has_proof() else 0
	if !editor_name_valid(editor_name_text(name)) {
		editor_dialog_note="Use 1-32 letters, digits, spaces, dashes or underscores."
		return false
	}
	if !editor_named_save(folder,editor_name_text(name),&editor_draft,editor_certificate.tape[:n],new_copy) {
		editor_dialog_note="Name exists, room shelf full, or storage unavailable."
		editor_status="Room not saved. Existing files were not replaced."
		return false
	}
	editor_current_name=name^
	editor_dirty=false
	editor_status="Saved named room and validated replay." if n>0 else "Saved named workshop room."
	return true
}
editor_open_room_dialog :: proc() {
	root:=rec_directory()
	defer delete(root)
	folder:=editor_catalog_path(root)
	defer delete(folder)
	editor_room_list=editor_catalog_list(folder)
	editor_dialog=.Open_Room
	editor_selected_room,editor_confirm_room=0,-1
	editor_dialog_note="Choose a room. The last row opens the legacy file read-only."
}
editor_load_choice :: proc(i:int) -> bool {
	root:=rec_directory()
	defer delete(root)
	room:Editor_Room
	certificate:Editor_Proof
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
	if !editor_read_file(path,&room,&certificate) {
		editor_dialog_note="No valid room at this location. Draft was not changed."
		return false
	}
	editor_draft,editor_certificate,editor_current_name=room,certificate,name
	editor_undo,editor_redo={},{}
	editor_selected={}
	editor_proof_stale=false
	editor_dirty=false
	editor_validation=editor_check(&editor_draft)
	editor_status="Loaded a legacy copy. Its original stays unchanged." if name.len==0 else "Loaded named room."
	return true
}

editor_dialog_input :: proc(point:Vec,tap:bool) {
	if rl.IsKeyPressed(.BACKSPACE) && editor_dialog==.New_Copy {
		editor_name_input.len=max(0,editor_name_input.len-1)
	}
	if rl.IsKeyPressed(.TAB) || tap && editor_hover(point,{828,164,120,36}) {
		editor_dialog=.Closed
		return
	}
	confirm:=rl.IsKeyPressed(.ENTER)
	if editor_dialog==.New_Copy {
		for {
			c:=rl.GetCharPressed()
			if c==0 { break }
			if c>0 && c<128 && editor_name_byte(u8(c)) && editor_name_input.len<ED_NAME_CAP {
				editor_name_input.bytes[editor_name_input.len]=u8(c)
				editor_name_input.len+=1
			}
		}
		if (confirm || tap && editor_hover(point,{824,366,124,42})) && editor_store_current(true) { editor_dialog=.Closed }
		return
	}
	move:=int(rl.IsKeyPressed(.DOWN)) - int(rl.IsKeyPressed(.UP))
	move+=(int(rl.IsKeyPressed(.PAGE_DOWN))-int(rl.IsKeyPressed(.PAGE_UP)))*ED_PAGE_ROOMS
	if move!=0 {
		editor_selected_room=clamp(editor_selected_room+move,0,editor_room_list.count)
		editor_confirm_room=-1
	}
	page:=editor_selected_room/ED_PAGE_ROOMS*ED_PAGE_ROOMS
	for i in page..<min(editor_room_list.count+1,page+ED_PAGE_ROOMS) {
		if tap && editor_hover(point,editor_dialog_row(i-page)) {
			if editor_selected_room!=i { editor_confirm_room=-1 }
			editor_selected_room=i
			confirm=true
		}
	}
	if confirm {
		if editor_dirty && editor_confirm_room!=editor_selected_room {
			editor_confirm_room=editor_selected_room
			editor_dialog_note="Unsaved changes: press Enter or click this room again to discard."
		} else if editor_load_choice(editor_selected_room) { editor_dialog=.Closed }
	}
}

editor_dialog_row :: proc(i:int) -> Rect { return {332,218+f32(i)*30,616,28} }
editor_dialog_draw :: proc(point:Vec) {
	block(0,0,W,H,alpha(INK,204))
	rl.DrawRectangleRounded({303,146,674,370},0.11,6,INK)
	rl.DrawRectangleRoundedLinesEx({303,146,674,370},0.11,6,2,alpha(TEAL,190))
	editor_draw_button({828,164,120,36},"CANCEL TAB",LIGHT,false,point)
	if editor_dialog==.New_Copy {
		rw_text("SAVE A NAMED COPY",332,177,25,LIGHT)
		rw_text("Room name",332,251,17,LIGHT)
		block(332,283,616,46,alpha(TEAL,26))
		rl.DrawRectangleLinesEx({332,283,616,46},1,TEAL)
		rw_text(editor_name_text(&editor_name_input),346,294,22,LIGHT)
		editor_draw_button({824,366,124,42},"SAVE NEW",TEAL,true,point)
	} else {
		rw_text("OPEN WORKSHOP ROOM",332,177,25,LIGHT)
		page:=editor_selected_room/ED_PAGE_ROOMS*ED_PAGE_ROOMS
		for i in page..<min(editor_room_list.count+1,page+ED_PAGE_ROOMS) {
			caption:="LEGACY ROOM  [copy only]" if i==editor_room_list.count else editor_name_text(&editor_room_list.names[i])
			editor_draw_button(editor_dialog_row(i-page),caption,LIGHT,editor_selected_room==i,point)
		}
		rw_text("UP/DOWN / PGUP/PGDN to browse, ENTER to open",332,466,15,TEAL)
	}
	rw_text(editor_dialog_note,332,491,14,GOLD)
}
