package game

import "core:fmt"
import "core:os"

editor_import_room:Editor_Room
editor_import_proof:Editor_Proof
editor_import_meta:Editor_Metadata
editor_import_check:Editor_Check
editor_import_name:Editor_Name
editor_import_previewed:bool
editor_export_replay:bool
ED_EXPORT_REPLAY :: Rect{332,356,427,40}

editor_proof_export_reason :: proc(r:^Editor_Room,p:^Editor_Proof,stale:bool) -> string {
	if p.len<=0 { return "No verified replay. Finish a test run first." }
	if stale || p.len>ED_PROOF_CAP || p.checksum!=editor_checksum(r) {
		return "Replay is stale. Test this exact room again, or export room only."
	}
	return ""
}

// Non-nil proof comes from the exact scratch replay just completed.
editor_write_export :: proc(folder,name:string,r:^Editor_Room,m:^Editor_Metadata,verified:^Editor_Proof) -> bool {
	if editor_check(r).problem!="" { return false }
	if verified==nil { return editor_named_save(folder,name,r,nil,true,m) }
	if editor_proof_export_reason(r,verified,false)!="" { return false }
	return editor_named_save(folder,name,r,verified.tape[:verified.len],true,m,verified.goal_checksum)
}

editor_export_toggle :: proc() {
	reason:=editor_proof_export_reason(&editor_draft,&editor_certificate,editor_proof_stale)
	if !editor_export_replay && reason!="" {
		editor_dialog_note=reason
		return
	}
	editor_export_replay=!editor_export_replay
	editor_dialog_note="Opted in. The attached replay must pass a fresh exact check." if editor_export_replay else
		"Room layout, author notes and goals only. No input replay."
}

editor_export_done :: proc(leaf:Editor_Name,r:^Editor_Room,m:^Editor_Metadata,verified:^Editor_Proof) -> bool {
	root:=rec_directory()
	defer delete(root)
	share:=editor_share_path(root)
	defer delete(share)
	name:=leaf
	if !editor_write_export(share,editor_name_text(&name),r,m,verified) {
		editor_dialog_note="Not exported: name exists or room/storage is invalid."
		return false
	}
	editor_status="Room only exported to workshop-share. No replay or existing file changed." if verified==nil else
		"Room and freshly revalidated portal replay exported to workshop-share."
	if verified!=nil && verified.goal_checksum!=0 { editor_status="Room, portal replay and exact challenge proof exported." }
	editor_dialog=.Closed
	return true
}


editor_share_path :: proc(root:string) -> string {
	if root=="" { return "" }
	return fmt.aprintf("%s/workshop-share",root)
}

editor_rename_room :: proc(folder,old_name,new_name:string) -> bool {
	if old_name==new_name || !editor_catalog_dir_ok(folder) { return false }
	old,new_path:=editor_named_path(folder,old_name),editor_named_path(folder,new_name)
	defer delete(old)
	defer delete(new_path)
	if old=="" || new_path=="" { return false }
	r:Editor_Room
	p:Editor_Proof
	if !editor_read_file(old,&r,&p,verify_replay=false) { return false }
	// Create the new name without replacement, then remove the old link.
	// On a filesystem failure at removal, retaining both names is safe.
	if os.link(old,new_path)!=nil { return false }
	if os.remove(old)!=nil {
		_ = os.remove(new_path)
		return false
	}
	return true
}
editor_export_room :: proc(folder,name:string,r:^Editor_Room,tape:[]u8,metadata:^Editor_Metadata=nil,goal_checksum:u64=0) -> bool {
	if editor_check(r).problem!="" { return false }
	if goal_checksum!=0 {
		outcome:Challenge_Outcome
		if metadata==nil || goal_checksum!=editor_goal_checksum(r,metadata.rules) ||
		   !editor_replay(r,tape,editor_checksum(r),&metadata.rules,&outcome) || !outcome.passed { return false }
	} else if len(tape)>0 && !editor_replay(r,tape,editor_checksum(r)) { return false }
	return editor_named_save(folder,name,r,tape,true,metadata,goal_checksum)
}
editor_preview_file :: proc(folder,name:string,r:^Editor_Room,p:^Editor_Proof,metadata:^Editor_Metadata=nil) -> bool {
	if !editor_catalog_dir_ok(folder) { return false }
	path:=editor_named_path(folder,name)
	defer delete(path)
	return path!="" && editor_read_file(path,r,p,true,metadata)
}
editor_start_exchange :: proc(mode:Editor_Dialog) {
	editor_name_input={}
	if mode==.Rename && editor_current_name.len==0 {
		editor_status="Save this draft under a name before renaming."
		return
	}
	if mode==.Export {
		editor_export_replay=false
		editor_validate_draft()
	}
	if mode==.Export && editor_validation.problem!="" {
		editor_status="Fix the red geometry issue before exporting."
		return
	}
	if mode==.Rename || mode==.Export {
		editor_name_input=editor_current_name
		if mode==.Export && editor_name_input.len==0 { editor_name_set(&editor_name_input,"Workshop room") }
	}
	if mode==.Import_Copy {
		editor_name_input=editor_import_name
		editor_name_input.len=min(editor_name_input.len,ED_NAME_CAP-5)
		copy(editor_name_input.bytes[editor_name_input.len:],transmute([]byte)string(" copy"))
		editor_name_input.len+=5
	}
	editor_dialog=mode
	editor_dialog_note="Names are 1-32 letters, digits, spaces, dashes and underscores."
	if mode==.Export {
		editor_dialog_note="Default: room layout, author notes and goals only. No input replay."
	}
}
editor_commit_exchange :: proc(mode:Editor_Dialog) -> bool {
	name:=editor_name_text(&editor_name_input)
	if !editor_name_valid(name) {
		editor_dialog_note="Choose a valid name before continuing."
		return false
	}
	root:=rec_directory()
	defer delete(root)
	folder:=editor_catalog_path(root)
	defer delete(folder)
	switch mode {
	case .Rename:
		if !editor_rename_room(folder,editor_name_text(&editor_current_name),name) {
			editor_dialog_note="Not renamed: name exists, unchanged name, or storage issue."
			return false
		}
		editor_current_name=editor_name_input
		editor_status="Renamed the saved room only. Geometry and proof unchanged."
	case .Export:
		if !editor_export_replay { return editor_export_done(editor_name_input,&editor_draft,&editor_meta,nil) }
		reason:=editor_proof_export_reason(&editor_draft,&editor_certificate,editor_proof_stale)
		if reason!="" { editor_dialog_note=reason; return false }
		goals:=editor_certificate.goal_checksum if editor_has_goal_proof() else 0
		if !editor_job_begin(.Export,&editor_draft,&editor_certificate,&editor_meta,editor_name_input,goals) {
			editor_dialog_note="Could not begin checking this replay. No file created."
		}
		return false
	case .Import_Copy:
		if !editor_import_previewed || editor_check(&editor_import_room).problem!="" { return false }
		if !editor_named_save(folder,name,&editor_import_room,editor_import_proof.tape[:editor_import_proof.len],true,&editor_import_meta,editor_import_proof.goal_checksum) {
			editor_dialog_note="Not imported: name exists, room shelf full or storage unavailable."
			return false
		}
		editor_import_previewed=false
		editor_status="Imported a new room. Ctrl+O opens it. Your draft is unchanged."
	case .Closed,.New_Copy,.Open_Room,.Import_Picker,.Import_Preview,.Author,.Pack,.Draft: return false
	}
	return true
}
editor_preview_choice :: proc(i:int) -> bool {
	if i<0 || i>=editor_room_list.count { return false }
	editor_import_previewed=false
	root:=rec_directory()
	defer delete(root)
	share:=editor_share_path(root)
	defer delete(share)
	name:=editor_room_list.names[i]
	if !editor_catalog_dir_ok(share) { return false }
	path:=editor_named_path(share,editor_name_text(&name))
	defer delete(path)
	return editor_job_read(.Import,path,name)
}
editor_preview_draw :: proc(point:Vec) {
	rw_text("IMPORT PREVIEW ONLY",332,177,25,LIGHT)
	rw_text(editor_name_text(&editor_import_name),332,218,18,TEAL)
	for cell,i in editor_import_room.cells {
		x,y:=332+f32(i%ED_COLS*20),249+f32(i/ED_COLS*14)
		c:=alpha(LIGHT,32)
		brush:=editor_terrain_brush(cell)
		if cell!=.Empty { c=alpha(editor_brush_colors[brush],155) }
		block(x,y,19,13,c)
		if brush==.Ferry || brush==.Ferry_Left {
			rw_text(">" if brush==.Ferry else "<",i32(x+6),i32(y+1),13,INK)
		}
		if cell>=.Wind {
			glyph:=editor_wind_arrow(editor_import_room.device_tune[i]) if cell==.Wind else "C" if cell==.Crumble else "B"
			rw_text(glyph,i32(x+6),i32(y+1),13,INK)
		}
	}
	editor_draw_tide_layout(&editor_import_room,332,249,20,14,true)
	editor_draw_beat_layout(&editor_import_room,332,249,20,14,true)
	editor_draw_cable_layout(&editor_import_room,332,249,20,14,true)
	editor_draw_trace_layout(&editor_import_room,332,249,20,14,true)
	for marker,j in ([5]int{editor_import_room.spawn,editor_import_room.exit,
		editor_import_room.checkpoint,editor_import_room.switch_cell,editor_import_room.gate_cell}) {
		if !editor_cell_valid(marker) { continue }
		x,y:=332+i32(marker%ED_COLS*20),249+i32(marker/ED_COLS*14)
		labels:=[5]string{"S","X","C","E","G"}
		rw_text(labels[j],x+6,y+1,13,editor_brush_colors[j+4])
	}
	editor_draw_goal_caps(editor_import_meta.rules,754,248)
	proof:=editor_import_proof.len>0
	rw_text("Portal finish verified" if proof else "No finish replay",754,330,15,TEAL if proof else GOLD)
	if editor_has_challenge(editor_import_meta.rules) {
		goal:=editor_import_proof.goal_checksum!=0
		rw_text("Challenge verified" if goal else "Challenge not verified",754,350,15,TEAL if goal else GOLD)
	}
	if editor_import_meta.notes.len>0 {
		rw_text("Author note:",332,420,14,TEAL)
		ui_vi_draw(editor_notes_prefix(&editor_import_meta.notes,75),435,421,0.89,LIGHT)
	}
	caution:=editor_import_check.caution
	if caution=="" { caution=editor_goal_caution(&editor_import_room,editor_import_meta.rules) }
	if caution!="" { rw_text(caution,332,443,14,GOLD) }
	editor_draw_button({754,372,194,43},"IMPORT AS NEW",TEAL,true,point)
	rw_text("Enter chooses a new name. Your current draft stays open.",332,466,15,LIGHT)
}
