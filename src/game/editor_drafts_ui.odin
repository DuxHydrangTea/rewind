package game

import "core:fmt"
import rl "vendor:raylib"

Editor_Draft_Page :: enum {Save, Browse, Preview}
Editor_Draft_Box :: struct {
	page:Editor_Draft_Page,
	list:Editor_List,
	name,query:Editor_Name,
	at:int,
	note:string,
	approved:Editor_Portable_Digest,
	replace:bool,
	preview:Editor_Draft_Snapshot,
	check:Editor_Check,
}
editor_drafts_ui:Editor_Draft_Box
editor_local_draft_name:Editor_Name
ED_DRAFT_BACK :: Rect{862,156,125,35}
ED_DRAFT_ACTION :: Rect{771,527,216,39}

editor_draft_list :: proc(root,query:string) -> Editor_List {
	folder:=editor_draft_folder(root)
	defer delete(folder)
	index:=editor_catalog_list(folder)
	return editor_catalog_filter(&index,query)
}
editor_draft_open :: proc(save:bool) {
	d:=&editor_drafts_ui
	d^={}
	if save {
		d.page=.Save
		d.name=editor_local_draft_name if editor_local_draft_name.len>0 else editor_current_name
		if d.name.len==0 { editor_name_set(&d.name,"Workshop draft") }
		d.note="Local draft only. No published room or replay will be written."
	} else {
		root:=rec_directory()
		defer delete(root)
		d.page=.Browse
		d.list=editor_draft_list(root,"")
		d.note="Inspect a draft before loading it. Nothing is read into the editor yet."
	}
	editor_dialog=.Draft
}
editor_draft_preview_choice :: proc(i:int) -> bool {
	d:=&editor_drafts_ui
	if i<0 || i>=d.list.count { return false }
	root:=rec_directory()
	defer delete(root)
	name:=d.list.names[i]
	if !editor_draft_read(root,editor_name_text(&name),&d.preview) {
		d.note="Not a valid local draft, unsupported version, or replay attachment rejected."
		return false
	}
	d.name=name
	d.check=editor_check(&d.preview.room)
	d.page=.Preview
	d.note="Preview only. Opening replaces the in-memory draft, not any file."
	if editor_dirty { d.note="Unsaved changes in the editor will be replaced only if you press OPEN." }
	return true
}
editor_draft_apply_snapshot :: proc(s:^Editor_Draft_Snapshot,name:Editor_Name) {
	editor_draft,editor_meta=s.room,s.meta
	editor_current_name={}
	editor_local_draft_name=name
	editor_certificate,editor_recording={},{}
	editor_proof_stale=false
	editor_live_verified,editor_live_goal_verified=false,false
	editor_undo,editor_redo={},{}
	editor_selected={}
	editor_selection_start,editor_drag_cell=-1,-1
	editor_drag_active,editor_line_live,editor_tide_live=false,false,false
	editor_validate_draft()
	editor_dirty=false
	editor_dialog=.Closed
	editor_status="Local draft opened. Complete a new playtest to attach proof."
}
editor_draft_confirm_open :: proc() -> bool {
	d:=&editor_drafts_ui
	if d.page!=.Preview { return false }
	root:=rec_directory()
	defer delete(root)
	still_here:Editor_Draft_Snapshot
	if !editor_draft_read(root,editor_name_text(&d.name),&still_here) || still_here.raw!=d.preview.raw {
		d.note="Draft changed or vanished after preview. Return and inspect it again."
		return false
	}
	editor_draft_apply_snapshot(&d.preview,d.name)
	return true
}
editor_draft_confirm_save :: proc() -> bool {
	d:=&editor_drafts_ui
	root:=rec_directory()
	defer delete(root)
	editor_validate_draft()
	old:Editor_Draft_Snapshot
	mode:=editor_draft_write(root,editor_name_text(&d.name),&editor_draft,&editor_meta,&d.approved if d.replace else nil,&old)
	d.replace=false
	switch mode {
	case .Saved:
		if editor_current_name.len==0 { editor_local_draft_name=d.name; editor_dirty=false }
		editor_dialog=.Closed
		editor_status="Saved local draft only. Published rooms and proofs unchanged."
		return true
	case .Exists:
		d.approved,d.replace=old.raw,true
		d.note="That draft exists. Press REPLACE DRAFT to replace only this exact file."
	case .Changed:
		d.note="Draft changed while confirming. No file replaced; try again."
	case .Invalid:
		d.note="Invalid draft name/data or destination is not a readable draft."
	case .Full:
		d.note="Draft shelf is full. Existing files were not changed."
	case .IO:
		d.note="Draft could not be written. Existing files were not changed."
	}
	return false
}
editor_draft_input :: proc(point:Vec,tap:bool) {
	d:=&editor_drafts_ui
	if rl.IsKeyPressed(.TAB) || tap && editor_hover(point,ED_DRAFT_BACK) {
		if d.page==.Preview {
			d.page=.Browse
			d.note="Preview cancelled. No draft loaded."
		} else {
			editor_dialog=.Closed
			d.replace=false
		}
		return
	}
	confirm:=rl.IsKeyPressed(.ENTER) || tap && editor_hover(point,ED_DRAFT_ACTION)
	switch d.page {
	case .Save:
		if editor_name_keys(&d.name) {
			d.replace=false
			d.note="Local draft only. No published room or replay will be written."
		}
		if confirm { _=editor_draft_confirm_save() }
	case .Browse:
		if editor_name_keys(&d.query) || rl.IsKeyPressed(.F5) {
			root:=rec_directory()
			defer delete(root)
			d.list=editor_draft_list(root,editor_name_text(&d.query))
			d.at=0
		}
		d.at=clamp(d.at+int(rl.IsKeyPressed(.DOWN))-int(rl.IsKeyPressed(.UP))+
			8*(int(rl.IsKeyPressed(.PAGE_DOWN))-int(rl.IsKeyPressed(.PAGE_UP))),0,max(0,d.list.count-1))
		start:=d.at/8*8
		for i in start..<min(start+8,d.list.count) {
			if tap && editor_hover(point,editor_draft_row(i-start)) { d.at=i; confirm=true }
		}
		if confirm { _=editor_draft_preview_choice(d.at) }
	case .Preview:
		if confirm { _=editor_draft_confirm_open() }
	}
}
editor_draft_row :: proc(i:int) -> Rect { return {298,255+f32(i*29),689,26} }
editor_draw_draft_grid :: proc(room:^Editor_Room,x,y,dx,dy:f32) {
	for v,i in room.cells {
		xx,yy:=x+f32(i%ED_COLS)*dx,y+f32(i/ED_COLS)*dy
		brush:=editor_terrain_brush(v)
		block(xx,yy,dx-1,dy-1,alpha(LIGHT,34) if v==.Empty else alpha(editor_brush_colors[brush],125))
	}
	editor_draw_tide_layout(room,x,y,dx,dy,true)
	editor_draw_beat_layout(room,x,y,dx,dy,true)
	editor_draw_cable_layout(room,x,y,dx,dy,true)
	editor_draw_trace_layout(room,x,y,dx,dy,true)
	labels:=[5]string{"S","X","C","E","G"}
	for marker,i in ([5]int{room.spawn,room.exit,room.checkpoint,room.switch_cell,room.gate_cell}) {
		if !editor_cell_valid(marker) { continue }
		rw_text(labels[i],i32(x)+i32(marker%ED_COLS)*i32(dx)+5,i32(y)+i32(marker/ED_COLS)*i32(dy)+1,11,editor_brush_colors[i+4])
	}
}

editor_draft_draw :: proc(point:Vec) {
	d:=&editor_drafts_ui
	block(0,0,W,H,alpha(INK,220))
	box:=Rect{266,139,747,477}
	rl.DrawRectangleRounded(box,0.10,6,INK)
	rl.DrawRectangleRoundedLinesEx(box,0.10,6,2,GOLD)
	rw_text("WORKSHOP  /  LOCAL DRAFTS",298,164,23,GOLD)
	editor_draw_button(ED_DRAFT_BACK,"BACK TAB" if d.page==.Preview else "CANCEL TAB",LIGHT,false,point)
	switch d.page {
	case .Save:
		rw_text("Name this local draft",298,251,21,LIGHT)
		block(298,291,689,45,alpha(GOLD,25))
		rw_text(editor_name_text(&d.name),312,302,21,LIGHT)
		rw_text("WORKSHOP-DRAFTS ONLY  /  NO REPLAY OR PUBLISHED FILE",298,360,16,TEAL)
		editor_draw_button(ED_DRAFT_ACTION,"REPLACE DRAFT" if d.replace else "SAVE LOCAL DRAFT",GOLD,true,point)
	case .Browse:
		q:=editor_name_text(&d.query)
		rw_text(q if q!="" else "Filter by filename  /  F5 refresh",298,216,17,LIGHT)
		start:=d.at/8*8
		for i in start..<min(start+8,d.list.count) {
			editor_draw_button(editor_draft_row(i-start),editor_name_text(&d.list.names[i]),GOLD,i==d.at,point)
		}
		if d.list.count==0 { rw_text("No local drafts found.",298,269,16,LIGHT) }
		editor_draw_button(ED_DRAFT_ACTION,"PREVIEW DRAFT",GOLD,true,point)
	case .Preview:
		rw_text(fmt.tprintf("%s.json  |  LOCAL DRAFT v%d  |  ROOM v%d",
		    editor_name_text(&d.name),d.preview.version,d.preview.room_version),298,214,18,GOLD)
		editor_draw_draft_grid(&d.preview.room,298,266,20,14)
		editor_draw_goal_caps(d.preview.meta.rules,730,263)
		rw_text("NO REPLAY IN DRAFT",730,353,15,TEAL)
		if d.preview.meta.notes.len>0 {
			rw_text("PRIVATE NOTE:",298,438,14,TEAL)
			ui_vi_draw(editor_notes_prefix(&d.preview.meta.notes,82),404,440,0.88,LIGHT)
		}
		if d.check.problem!="" { rw_text(d.check.problem,298,475,16,HOT) }
		else if d.check.caution!="" { rw_text(d.check.caution,298,475,16,GOLD) }
		else { rw_text("Room checks passed. Finish a new playtest to prove the route.",298,475,16,TEAL) }
		editor_draw_button(ED_DRAFT_ACTION,"OPEN DRAFT FOR EDIT",GOLD,true,point)
	}
	rw_text(d.note,298,588,14,LIGHT)
}
