package game

import rl "vendor:raylib"

ED_GRID_X :: 24
ED_GRID_Y :: 108
ED_UI_CELL :: 48
ED_GRID_W :: ED_COLS*ED_UI_CELL
ED_GRID_H :: ED_ROWS*ED_UI_CELL
ED_PANEL_X :: 1004
ED_PANEL_W :: 252
ED_UNDO_CAP :: 32

editor_ready,editor_open,editor_have_previous: bool
editor_draft: Editor_Room
editor_meta := Editor_Metadata{rules=CHALLENGE_OPEN}
editor_validation: Editor_Check
editor_validation_pending:bool
editor_dirty_rows:u16
editor_legacy_pending:bool
editor_certificate: Editor_Proof
editor_recording: Editor_Proof
editor_previous: Game
editor_undo,editor_redo:Editor_History
editor_clipboard:Editor_Clipboard
editor_selected:Editor_Selection
editor_selection_start:int
editor_select_mode,editor_line_mode,editor_stroke_saved,editor_proof_stale:bool
editor_line_live:bool
editor_line_from,editor_line_to:int
editor_line_tool:Editor_Brush
editor_line_tune:u8
editor_drag_cell: int
editor_drag_active: bool
editor_pointer_view: Rect
editor_resize_hold: bool
editor_brush: Editor_Brush
editor_status: string

editor_brush_names :: [19]string{"ERASE","SOLID","THORNS","FERRY >","SPAWN","EXIT","CHECKPOINT","SWITCH","GATE","FERRY <","W WIND","C CRUMBLE","G BELT","U WATER","V VALVE","H SHUTTER","Y PHASE","X BRAKE","K CABLE"}
editor_brush_colors := [19]rl.Color{
	LIGHT, rl.Color{130,169,212,255}, HOT, TEAL, rl.Color{178,242,180,255}, GOLD, rl.Color{204,172,251,255}, rl.Color{135,214,249,255}, rl.Color{249,147,148,255}, TEAL, rl.Color{107,219,235,255}, GOLD, rl.Color{204,172,251,255}, ED_TIDE_COLOR, ED_VALVE_COLOR, ED_SHUTTER_COLOR, ED_PHASE_COLOR, ED_BRAKE_COLOR, ED_CABLE_COLOR,
}

editor_init :: proc() {
	if editor_ready { return }
	editor_ready=true
	editor_brush=.Solid
	editor_draft=editor_default()
	editor_meta=editor_default_metadata()
	editor_drag_cell,editor_selection_start=-1,-1
	editor_legacy_pending=true
	editor_validate_draft()
}
editor_load :: proc(g:^Game) -> bool {
	if !editor_room_load(g,&editor_draft) { return false }
	if editor_has_challenge(editor_meta.rules) && !challenge_attach(g,CHALLENGE_WORKSHOP,editor_meta.rules) { return false }
	editor_recording={checksum=editor_checksum(&editor_draft)}
	editor_live_verified,editor_live_goal_verified=false,false
	return true
}
editor_on_step :: proc(g:^Game,cmd:Controls) {
	if editor_verifying || g.editor_room==0 || !editor_ready || editor_open { return }
	if editor_recording.len>=ED_PROOF_CAP {
		editor_recording.len=ED_PROOF_CAP+1
		return
	}
	editor_recording.tape[editor_recording.len]=editor_encode(cmd)
	editor_recording.len+=1
}
editor_tick_done :: proc(g:^Game) {
	if editor_verifying || g.editor_room==0 || !editor_ready || editor_open ||
		(!g.finished_run && g.mode!=.Won) { return }
	n:=editor_recording.len
	if n==0 { return }
	if n>ED_PROOF_CAP { editor_status="Run ended; replay exceeds the 90 s limit." }
	else if !editor_job_start_live(&editor_recording) {
		editor_status="Finished; current input could not prove the clear."
	}
	editor_recording.len=0
}
editor_validate_draft :: proc() {
	editor_validation=editor_check(&editor_draft)
	editor_validation_pending=false
	editor_dirty_rows=0
}
editor_finish_stroke :: proc() {
	if editor_validation_pending { editor_validate_draft() }
}
editor_invalidate_proof :: proc() {
	editor_proof_stale=editor_proof_stale || editor_certificate.len>0
	editor_dirty=true
}
editor_refresh :: proc() {
	editor_validate_draft()
	editor_invalidate_proof()
}
editor_commit :: proc(before:Editor_Room) {
	if editor_draft==before { return }
	editor_history_push(&editor_undo,before)
	editor_redo={}
	editor_refresh()
}
editor_change_history :: proc(redo:bool) {
	before:=editor_draft
	source:=&editor_redo if redo else &editor_undo
	dest:=&editor_undo if redo else &editor_redo
	if !editor_history_pop(source,&editor_draft) {
		editor_status="Nothing to redo." if redo else "Nothing to undo."
		return
	}
	editor_history_push(dest,before)
	editor_refresh()
	editor_drag_active=false
	editor_status="Restored next edit." if redo else "Undid last edit."
}
editor_has_proof :: proc() -> bool {
	return !editor_proof_stale && editor_certificate.len>0 && editor_certificate.checksum==editor_checksum(&editor_draft)
}
editor_stroke :: proc(hit:int,brush:Editor_Brush) {
	if !editor_cell_valid(hit) { editor_drag_cell=-1; return }
	before:=editor_draft
	from:=editor_drag_cell if editor_drag_cell>=0 else hit
	editor_brush_line(&editor_draft,brush,from,hit,editor_brush_tuning(brush))
	if editor_draft!=before {
		if !editor_stroke_saved {
			editor_history_push(&editor_undo,before)
			editor_redo={}
			editor_stroke_saved=true
		}
		// Bresenham edits never leave the endpoints' row range. Recheck
		// all singleton markers separately because a brush can move one.
		for y in min(from,hit)/ED_COLS..=max(from,hit)/ED_COLS {
			editor_dirty_rows|=u16(1)<<u16(y)
		}
		editor_validation=editor_check_dirty(&editor_draft,editor_dirty_rows)
		editor_validation_pending=true
		editor_invalidate_proof()
		editor_status=""
	}
	editor_drag_cell=hit
}
editor_has_goal_proof :: proc() -> bool {
	return editor_has_proof() && editor_certificate.goal_checksum!=0 &&
	       editor_certificate.goal_checksum==editor_goal_checksum(&editor_draft,editor_meta.rules)
}
editor_apply_metadata :: proc(m:Editor_Metadata) -> bool {
	if !editor_room_rules_valid(m.rules) { return false }
	if editor_meta!=m {
		if editor_meta.rules!=m.rules { editor_certificate.goal_checksum=0 }
		editor_meta=m
		editor_dirty=true
	}
	return true
}

editor_line_frame :: proc(hit:int,brush:Editor_Brush,press,down,release:bool) {
	if press {
		editor_line_live=editor_cell_valid(hit)
		if editor_line_live { editor_line_from,editor_line_to,editor_line_tool,editor_line_tune=hit,hit,brush,editor_brush_tuning(brush) }
	}
	if !editor_line_live { return }
	if down && editor_cell_valid(hit) { editor_line_to=hit }
	if release {
		editor_line_live=false
		if !editor_cell_valid(hit) { editor_status="Line cancelled outside the board."; return }
		before:=editor_draft
		editor_brush_line(&editor_draft,editor_line_tool,editor_line_from,hit,editor_line_tune)
		editor_commit(before)
		editor_status="Line applied as one edit."
	} else if !down && !press {
		editor_line_live=false
	}
}
editor_enter :: proc(g:^Game) {
	editor_init()
	if !editor_open && g.editor_room==0 {
		editor_previous=g^
		editor_have_previous=true
	}
	editor_open=true
	editor_drag_active,editor_line_live,editor_tide_live=false,false,false
	editor_drag_cell,editor_selection_start=-1,-1
	editor_pointer_view,editor_resize_hold=ui_window_rect(),false
	editor_trace_drag=false
	if editor_legacy_pending {
		editor_legacy_pending=false
		dir:=rec_directory()
		defer delete(dir)
		path:=editor_path(dir)
		defer delete(path)
		editor_job_read(.Legacy,path,{})
	}
}
editor_start_copy :: proc(kind:Editor_Template) {
	editor_draft=editor_mixed_template(kind)
	editor_meta=editor_default_metadata()
	editor_undo,editor_redo={},{}
	editor_current_name,editor_certificate={},{}
	editor_local_draft_name={}
	editor_proof_stale=false
	editor_dirty=true
	editor_selected={}
	editor_validate_draft()
	switch kind {
	case .Ferry: editor_status=ui_words("Ferry copy: E opens gate; ride and jump.","Mẫu phà: E mở cổng, đi phà rồi nhảy.")
	case .Basin_Cable: editor_status=ui_words("Basin + Cable copy: E opens valve; E boards at cable start.","Mẫu Nước + Cáp: E mở van; E móc cáp ở đầu tuyến.")
	case .Wind_Shutter: editor_status=ui_words("Wind + Shutter copy: use the open half of the cycle.","Mẫu Gió + Cửa Nhịp: qua cửa lúc cửa mở.")
	case .Trace_Cable: editor_status=ui_words("Trace + Cable copy: play the recorded path, then ride through its gate.","Mẫu Dấu Vọng + Cáp: phát đoạn ghi, rồi đi cáp qua cổng.")
	case .Trace_Valve: editor_status=ui_words("Trace + Valve copy: play the trace; the valve feeds the pool ahead.","Mẫu Dấu Vọng + Van: phát dấu vọng; van cấp nước cho bể phía trước.")
	case .Blank: editor_status=ui_words("New starter. Ctrl+S to name it.","Bản mới. Ctrl+S để đặt tên.")
	}
}
editor_mouse_position :: proc() -> Vec {
	p,ok:=ui_pointer()
	return p if ok else {-1,-1}
}
editor_grid_at :: proc(p:Vec) -> int {
	x,y:=p.x-ED_GRID_X,p.y-ED_GRID_Y
	if x<0 || y<0 || x>=ED_GRID_W || y>=ED_GRID_H { return -1 }
	return int(y)/ED_UI_CELL*ED_COLS+int(x)/ED_UI_CELL
}
editor_grid_box :: proc(i:int) -> Rect {
	return {ED_GRID_X+f32(i%ED_COLS*ED_UI_CELL), ED_GRID_Y+f32(i/ED_COLS*ED_UI_CELL), ED_UI_CELL,ED_UI_CELL}
}
editor_palette_box :: proc(i:int) -> Rect {
	return {ED_PANEL_X+f32(i%2)*128,136+f32(i/2)*21,120,20}
}
editor_button_box :: proc(i:int) -> Rect {
	return {ED_PANEL_X+f32(i%2)*128,355+f32(i/2)*43,120,36}
}
editor_hover :: proc(p:Vec,b:Rect) -> bool { return rl.CheckCollisionPointRec(p,b) }

// A drag cannot span two viewport maps: the same physical pointer
// coordinate could otherwise paint a line through unrelated cells.
editor_resize_pointer :: proc(held:bool) -> bool {
	view:=ui_window_rect()
	moved:=view!=editor_pointer_view
	editor_pointer_view=view
	if moved && (editor_drag_active || editor_line_live || editor_tide_live || editor_trace_drag || editor_selection_start>=0) {
		editor_drag_active,editor_line_live,editor_tide_live=false,false,false
		editor_drag_cell,editor_selection_start=-1,-1
		editor_finish_stroke() // retain the painted portion as one undo
		editor_trace_drag=false
		editor_status=ui_words("Window resized. Start a new drag.","Cửa sổ đã đổi kích thước. Hãy kéo lại.")
		editor_resize_hold=held
		return true // never commit a preview on this release edge
	}
	if !editor_resize_hold { return false }
	editor_resize_hold=held
	return true
}

editor_menu :: proc(g:^Game) -> bool {
	editor_init()
	if editor_job_busy() {
		point:=editor_mouse_position()
		cancel:=rl.IsKeyPressed(.BACKSPACE) || rl.IsKeyPressed(.F2) || rl.IsKeyPressed(.T) ||
			(rl.IsMouseButtonPressed(.LEFT) && editor_hover(point,ED_CANCEL_PROOF))
		editor_job_frame(cancel)
		return true
	}
	if rl.IsKeyPressed(.F2) {
		if editor_open {
			editor_finish_stroke()
			editor_dialog=.Closed
			editor_open=false
			if editor_have_previous { g^=editor_previous }
			editor_have_previous=false
			return true
		}
		editor_enter(g)
		return true
	}
	if g.editor_room>0 && !editor_open && rl.IsKeyPressed(.T) {
		editor_enter(g)
		return true
	}
	if !editor_open { return false }
	// Early-return shortcuts either commit now or finalize the stroke here.
	defer { if !editor_drag_active { editor_finish_stroke() } }
	point:=editor_mouse_position()
	left,right:=rl.IsMouseButtonDown(.LEFT),rl.IsMouseButtonDown(.RIGHT)
	tap:=rl.IsMouseButtonPressed(.LEFT)
	right_tap:=rl.IsMouseButtonPressed(.RIGHT)
	if editor_resize_pointer(left || right) { return true }
	if (!left && !right) || tap || right_tap { editor_finish_stroke() }
	if editor_dialog!=.Closed { editor_dialog_input(point,tap); return true }
	ctrl:=rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)
	shift:=rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
	button:=-1
	for i in 0..<8 {
		if tap && editor_hover(point,editor_button_box(i)) { button=i }
	}
	if button==0 || rl.IsKeyPressed(.Z) && !shift {
		editor_change_history(false)
		return true
	}
	if button==1 || ctrl && rl.IsKeyPressed(.Y) || shift && rl.IsKeyPressed(.Z) {
		editor_change_history(true)
		return true
	}
	if button==2 || ctrl && rl.IsKeyPressed(.S) {
		if editor_current_name.len==0 || shift { editor_new_name_dialog(false) }
		else { editor_store_current(false) }
		return true
	}
	if button==3 || ctrl && rl.IsKeyPressed(.D) { editor_new_name_dialog(true); return true }
	if button==4 || ctrl && rl.IsKeyPressed(.O) { editor_open_room_dialog(); return true }
	if ctrl && rl.IsKeyPressed(.F7) { editor_draft_open(true); return true }
	if ctrl && rl.IsKeyPressed(.F8) { editor_draft_open(false); return true }
	if ctrl && rl.IsKeyPressed(.J) { editor_open_author(); return true }
	if ctrl && rl.IsKeyPressed(.P) { editor_pack_first(); return true }
	if ctrl && rl.IsKeyPressed(.R) { editor_start_exchange(.Rename); return true }
	if ctrl && rl.IsKeyPressed(.E) { editor_start_exchange(.Export); return true }
	if ctrl && rl.IsKeyPressed(.I) { editor_open_room_dialog(true); return true }
	if button==6 || rl.IsKeyPressed(.Q) {
		editor_select_mode=!editor_select_mode
		editor_drag_active,editor_line_mode,editor_line_live,editor_tide_live=false,false,false,false
		editor_selection_start=-1
		editor_status="Drag a region; Ctrl+C then Ctrl+V at the destination." if editor_select_mode else "Paint mode restored."
		return true
	}
	if ctrl && rl.IsKeyPressed(.L) {
		editor_trace_mode=!editor_trace_mode
		editor_drag_active,editor_line_live,editor_tide_live,editor_trace_drag=false,false,false,false
		if editor_trace_mode { editor_trace_focus(editor_trace_id) }
		return true
	}
	if ctrl && rl.IsKeyPressed(.M) {
		before:=editor_draft
		editor_draft.mix=!editor_draft.mix
		editor_commit(before)
		editor_status=ui_words("Mixed E arbitration enabled.","Đã bật E phối hợp.") if editor_draft.mix else
			ui_words("Original E behavior restored.","Đã phục hồi cách dùng E cũ.")
		return true
	}
	if button==7 || rl.IsKeyPressed(.B) || rl.IsKeyPressed(.N) {
		b:=button==7 || rl.IsKeyPressed(.B)
		kind:=Editor_Template.Blank
		if ctrl && shift { kind=.Trace_Cable if b else .Trace_Valve }
		else if b { kind=.Basin_Cable if ctrl else .Wind_Shutter if shift else .Ferry }
		prompt:string
		switch kind {
		case .Trace_Cable: prompt=ui_words("Unsaved draft. Repeat Ctrl+Shift+B for Trace + Cable.","Chưa lưu. Lặp lại Ctrl+Shift+B để mở mẫu Dấu Vọng + Cáp.")
		case .Trace_Valve: prompt=ui_words("Unsaved draft. Repeat Ctrl+Shift+N for Trace + Valve.","Chưa lưu. Lặp lại Ctrl+Shift+N để mở mẫu Dấu Vọng + Van.")
		case .Blank: prompt=ui_words("Unsaved draft. Press N again to replace.","Chưa lưu. Nhấn N lần nữa để thay.")
		case .Ferry: prompt=ui_words("Unsaved draft. Repeat B or Template to replace.","Chưa lưu. Lặp lại B hoặc Mẫu để thay.")
		case .Basin_Cable: prompt=ui_words("Unsaved draft. Repeat Ctrl+B for Basin + Cable.","Chưa lưu. Lặp lại Ctrl+B để mở mẫu Nước + Cáp.")
		case .Wind_Shutter: prompt=ui_words("Unsaved draft. Repeat Shift+B for Wind + Shutter.","Chưa lưu. Lặp lại Shift+B để mở mẫu Gió + Cửa Nhịp.")
		}
		if editor_dirty && editor_status!=prompt { editor_status=prompt }
		else { editor_start_copy(kind) }
		return true
	}
	if button==5 || rl.IsKeyPressed(.T) {
		editor_finish_stroke()
		if editor_validation.problem!="" { editor_status="Fix the outlined red issue before testing." }
		else {
			launch_editor_game(g)
			if g.editor_room>0 {
				editor_open=false
				editor_recording.len=0
				editor_status="Test run started."
			}
		}
		return true
	}
	if editor_trace_mode {
		editor_trace_input(editor_grid_at(point),tap,left,rl.IsMouseButtonReleased(.LEFT),right_tap)
		return true
	}
	keys := [19]rl.KeyboardKey{.ZERO,.ONE,.TWO,.THREE,.FOUR,.FIVE,.SIX,.SEVEN,.EIGHT,.NINE,.W,.C,.G,.U,.V,.H,.Y,.X,.K}
	for key,i in keys {
		if !ctrl && rl.IsKeyPressed(key) || tap && editor_hover(point,editor_palette_box(i)) {
			editor_brush=Editor_Brush(i)
			if editor_beat_is_brush(editor_brush) { editor_beat_select_group(editor_beat_id) }
			if editor_brush==.Cable { editor_cable_focus(editor_cable_slot) }
			editor_select_mode=false
			editor_drag_active,editor_line_live,editor_tide_live=false,false,false
			return true
		}
	}
	for key in ([11]rl.KeyboardKey{.LEFT,.RIGHT,.UP,.DOWN,.LEFT_BRACKET,.RIGHT_BRACKET,.COMMA,.PERIOD,.P,.F,.J}) {
		if !ctrl && rl.IsKeyPressed(key) && editor_brush==.Cable && editor_cable_preset(key) {
			editor_status="Cable tool settings updated. Test after changing a placed route."
			return true
		}
		if !ctrl && rl.IsKeyPressed(key) && (editor_tide_preset(editor_brush,key) || editor_device_preset(editor_brush,key) || editor_beat_preset(editor_brush,key)) {
			editor_status="Brush setting changed. Paint to apply it to the room."
			if editor_beat_is_brush(editor_brush) && editor_draft.beat_groups[editor_beat_id].period>0 &&
			   key!=.F && key!=.COMMA && key!=.PERIOD { editor_status="Group timing updated. Playtest to renew the exact proof." }
			return true
		}
	}
	hit:=editor_grid_at(point)
	if !ctrl && rl.IsKeyPressed(.L) {
		editor_line_mode=!editor_line_mode
		editor_select_mode,editor_drag_active,editor_line_live=false,false,false
		editor_status="Straight line: hold, preview and release. L returns to freehand." if editor_line_mode else "Freehand restored."
		return true
	}
	if !ctrl && rl.IsKeyPressed(.I) || rl.IsMouseButtonPressed(.MIDDLE) {
		if editor_brush==.Cable {
			editor_status="Picked cable marker, rail or branch." if editor_cable_pick(hit) else "Point at a cable marker."
			return true
		}
		if editor_beat_is_brush(editor_brush) {
			editor_status="Picked the rhythm device, group and solid half." if editor_beat_sample(hit) else "Point at a rhythm device."
			return true
		}
		if editor_brush==.Water || editor_brush==.Valve {
			editor_status="Picked ID and settings of the hovered water tool." if editor_tide_sample(hit,editor_brush) else "Point at a basin or valve of the current brush."
			return true
		}
		if sampled,ok:=editor_brush_at(&editor_draft,hit); ok {
			editor_brush=sampled
			editor_sample_tuning(sampled,editor_draft.device_tune[hit])
			editor_select_mode=false
			editor_status="Picked the hovered cell's brush."
		} else { editor_status="Point at a tile before sampling." }
		return true
	}
	if !ctrl && rl.IsKeyPressed(.M) {
		editor_status="Clipboard mirrored, including ferry direction and marker positions." if editor_mirror_clipboard(&editor_clipboard) else "Copy a rectangle before mirroring."
		return true
	}
	if ctrl && rl.IsKeyPressed(.C) {
		if editor_copy_rectangle(&editor_draft,editor_selected,&editor_clipboard) { editor_status="Copied region including empty cells and markers." }
		else { editor_status="Press Q and drag a grid region to copy." }
		return true
	}
	if ctrl && rl.IsKeyPressed(.V) {
		before:=editor_draft
		if editor_paste_rectangle(&editor_draft,&editor_clipboard,hit) {
			editor_commit(before)
			editor_status="Pasted. Included unique markers moved here."
		} else { editor_status="Paste needs a copied region that fits at the pointer." }
		return true
	}
	if !editor_select_mode && editor_brush==.Cable {
		editor_cable_click(hit,tap,right_tap)
		return true
	}
	if !editor_select_mode && editor_beat_is_brush(editor_brush) {
		editor_beat_click(hit,editor_brush,tap,right_tap)
		return true
	}
	if !editor_select_mode && (editor_brush==.Water || editor_brush==.Valve) {
		editor_tide_frame(hit,editor_brush,tap,left,rl.IsMouseButtonReleased(.LEFT),right_tap)
		return true
	}
	if editor_line_mode {
		up:=rl.IsMouseButtonReleased(.LEFT) || rl.IsMouseButtonReleased(.RIGHT)
		editor_line_frame(hit,Editor_Brush.Erase if right || right_tap else editor_brush,tap||right_tap,left||right,up)
		return true
	}
	if !left && !right {
		editor_drag_active=false
		editor_drag_cell,editor_selection_start=-1,-1
	} else if editor_select_mode && !right {
		if tap { editor_selection_start=hit }
		if hit>=0 && editor_selection_start>=0 { editor_selected=editor_selection(editor_selection_start,hit) }
	} else {
		if tap || right_tap {
			editor_stroke_saved=false
			editor_drag_active=hit>=0
			editor_drag_cell=hit
		}
		if editor_drag_active { editor_stroke(hit,Editor_Brush.Erase if right else editor_brush) }
	}
	return true
}


editor_ui_caption :: proc(text:string) -> string {
	switch text {
	case "ERASE": return "Tẩy"
	case "SOLID": return "Nền đặc"
	case "THORNS": return "Gai nhọn"
	case "FERRY >": return "Phà sang phải"
	case "FERRY <": return "Phà sang trái"
	case "SPAWN": return "Xuất phát"
	case "EXIT": return "Lối ra"
	case "CHECKPOINT": return "Điểm lưu"
	case "SWITCH": return "Công tắc"
	case "GATE": return "Cổng chắn"
	case "W WIND": return "W Gió"
	case "C CRUMBLE": return "C Bục sụp"
	case "G BELT": return "G Băng chuyền"
	case "U WATER": return "U Nước"
	case "V VALVE": return "V Van nước"
	case "H SHUTTER": return "H Cửa nhịp"
	case "Y PHASE": return "Y Pha"
	case "X BRAKE": return "X Phanh"
	case "K CABLE": return "K Dây cáp"
	case "UNDO Z": return "Hoàn tác Z"
	case "REDO ^Y": return "Làm lại Ctrl+Y"
	case "SAVE": return "Lưu"
	case "DUPLICATE": return "Nhân bản"
	case "OPEN": return "Mở"
	case "CANCEL": return "Hủy"
	case "BACK": return "Quay lại"
	case "TEST T": return "Chơi thử T"
	case "SELECT Q": return "Chọn vùng Q"
	case "TEMPLATE B": return "Mẫu B"
	case "LAYOUT SAVED": return "Đã lưu bố cục"
	}
	return text
}

editor_draw_button :: proc(b:Rect,name:string,tint:rl.Color,active:bool,point:Vec) {
	lit:=active || editor_hover(point,b)
	rl.DrawRectangleRounded(b,0.19,5,alpha(tint,46 if lit else 18))
	rl.DrawRectangleRoundedLinesEx(b,0.19,5,1,tint if lit else alpha(tint,85))
	x:=b.x+10
	if name=="SAVE" || name=="BACK" || name=="CANCEL" {
		ui_action_icon(.Save if name=="SAVE" else .Back,{b.x+12,b.y+b.height/2},5.6,tint)
		x+=13
	}
	ui_copy_fit(name,editor_ui_caption(name),i32(x),i32(b.y+(b.height-15)/2),15,tint,i32(b.width-(x-b.x)-7))
}
editor_draw_marker :: proc(i:int,label:string,tint:rl.Color) {
	if !editor_cell_valid(i) { return }
	b:=editor_grid_box(i)
	c:=Vec{b.x+b.width*0.5,b.y+b.height*0.5}
	rl.DrawCircleV(c,18,alpha(tint,55))
	rl.DrawCircleLinesV(c,18,tint)
	rw_text(label,i32(c.x-5),i32(c.y-9),18,tint)
}
editor_draw :: proc(g:^Game) {
	if !editor_open {
		if g.editor_room>0 {
			caption,vi:="Workshop test  |  F2 / T: return to editor","Chơi thử trong xưởng  |  F2 / T: về xưởng"
			if g.mode==.Won || g.finished_run {
				caption="Portal verified  |  F2 / T then Ctrl+S" if editor_live_verified else "Room clear  |  F2 / T: editor"
				vi="Đã kiểm chứng lối ra  |  F2 / T rồi Ctrl+S" if editor_live_verified else "Đã qua màn  |  F2 / T: về xưởng"
				if editor_live_goal_verified { caption,vi="Challenge verified  |  F2 / T then Ctrl+S","Đã kiểm chứng thử thách  |  F2 / T rồi Ctrl+S" }
				else if editor_live_verified && editor_has_challenge(editor_meta.rules) { caption,vi="Portal only / cap missed  |  F2 / T","Đã tới lối ra; chưa đạt chỉ tiêu  |  F2 / T" }
			}
			if editor_job_busy() { caption,vi="Room clear  |  checking inputs…","Đã qua màn  |  đang kiểm tra thao tác…" }
			r:=Rect{24,82,556,30}
			rl.DrawRectangleRounded(r,0.22,5,alpha(INK,227))
			ui_copy_fit(caption,vi,38,89,17,TEAL,531)
			if !editor_job_busy() && !editor_live_verified && g.finished_run {
				rw_text(editor_status,38,120,15,GOLD)
			}
			editor_draw_live_goals(g)
		}
		editor_job_draw()
		return
	}
	block(0,0,W,H,INK)
	ui_copy("Rewind / Local Workshop","Rewind / Xưởng màn chơi",24,20,33,LIGHT)
	ui_copy("Paint a room, then prove it with a real run.","Vẽ màn, rồi chơi thật để kiểm chứng lối đi.",25,60,18,TEAL)
	room_title:=ui_words("Untitled draft","Bản nháp chưa đặt tên") if editor_current_name.len==0 else editor_name_text(&editor_current_name)
	if editor_local_draft_name.len>0 && editor_current_name.len==0 {
		ui_copy("Local draft:","Nháp cục bộ:",550,62,17,GOLD)
		rw_text(editor_name_text(&editor_local_draft_name),688,62,17,GOLD if editor_dirty else LIGHT)
	} else { rw_text(room_title,550,62,19,GOLD if editor_dirty else LIGHT) }
	ui_action_icon(.Back,{1009,38},7,LIGHT)
	ui_copy_fit("F2 / Close Workshop","F2 / Đóng xưởng",1023,28,18,LIGHT,235)
	block(ED_GRID_X,ED_GRID_Y,ED_GRID_W,ED_GRID_H,rl.Color{17,33,53,255})
	editor_draw_tide_layout(&editor_draft,ED_GRID_X,ED_GRID_Y,ED_UI_CELL,ED_UI_CELL,false)
	editor_draw_beat_layout(&editor_draft,ED_GRID_X,ED_GRID_Y,ED_UI_CELL,ED_UI_CELL,false)
	editor_draw_cable_layout(&editor_draft,ED_GRID_X,ED_GRID_Y,ED_UI_CELL,ED_UI_CELL,false)
	editor_draw_trace_layout(&editor_draft,ED_GRID_X,ED_GRID_Y,ED_UI_CELL,ED_UI_CELL,false)
	point:=editor_mouse_position()
	for cell,i in editor_draft.cells {
		b:=editor_grid_box(i)
		#partial switch cell {
		case .Solid: block(b.x+1,b.y+1,b.width-2,b.height-2,alpha(editor_brush_colors[1],110)); block(b.x+2,b.y+2,b.width-4,3,editor_brush_colors[1])
		case .Thorns: spike_belt(b.x+1,b.y+b.height-7,b.width-2)
		case .Ferry,.Ferry_Left:
			left:=b.x if cell==.Ferry else max(ED_GRID_X,b.x-b.width*2)
			right:=min(ED_GRID_X+ED_GRID_W,b.x+b.width*3) if cell==.Ferry else b.x+b.width
			block(b.x+1,b.y+4,b.width-2,17,alpha(TEAL,140))
			for j in 0..<int((right-left)/9) { block(left+f32(j*9),b.y+24,5,2,alpha(TEAL,160)) }
		}
		editor_draw_gale_cell(b,cell,editor_draft.device_tune[i])
		if editor_validation.marked[i] {
			color:=HOT if editor_validation.problem!="" else GOLD
			block(b.x+2,b.y+2,b.width-4,b.height-4,alpha(color,55))
			rl.DrawRectangleLinesEx({b.x+2,b.y+2,b.width-4,b.height-4},2,color)
		}
		rl.DrawRectangleLinesEx(b,1,alpha(LIGHT,25))
	}
	hit:=editor_grid_at(point)
	if hit>=0 { rl.DrawRectangleLinesEx(editor_grid_box(hit),2,editor_brush_colors[editor_brush]) }
	if editor_line_live {
		a,b:=editor_grid_box(editor_line_from),editor_grid_box(editor_line_to)
		p,q:=Vec{a.x+a.width/2,a.y+a.height/2},Vec{b.x+b.width/2,b.y+b.height/2}
		rl.DrawLineEx(p,q,5,editor_brush_colors[editor_line_tool])
		rl.DrawCircleV(p,5,TEAL); rl.DrawCircleV(q,5,TEAL)
	}
	q:=editor_selected
	if q.w>0 && q.h>0 {
		b:=Rect{ED_GRID_X+f32(q.x*ED_UI_CELL),ED_GRID_Y+f32(q.y*ED_UI_CELL),f32(q.w*ED_UI_CELL),f32(q.h*ED_UI_CELL)}
		rl.DrawRectangleLinesEx(b,3,TEAL)
	}
	if hit>=0 && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)) && editor_clipboard.box.w>0 {
		b:=editor_grid_box(hit)
		b.width,b.height=f32(editor_clipboard.box.w*ED_UI_CELL),f32(editor_clipboard.box.h*ED_UI_CELL)
		color:=TEAL if b.x+b.width<=ED_GRID_X+ED_GRID_W && b.y+b.height<=ED_GRID_Y+ED_GRID_H else HOT
		rl.DrawRectangleLinesEx(b,2,alpha(color,190))
	}
	editor_draw_marker(editor_draft.spawn,"S",editor_brush_colors[4])
	editor_draw_marker(editor_draft.exit,"X",editor_brush_colors[5])
	editor_draw_marker(editor_draft.checkpoint,"C",editor_brush_colors[6])
	editor_draw_marker(editor_draft.switch_cell,"E",editor_brush_colors[7])
	if editor_cell_valid(editor_draft.gate_cell) {
		gate:=editor_grid_box(editor_draft.gate_cell)
		top:=max(ED_GRID_Y,gate.y-ED_UI_CELL)
		rl.DrawRectangleLinesEx({gate.x+2,top+2,ED_UI_CELL-4,gate.y+ED_UI_CELL-top-4},2,editor_brush_colors[8])
		editor_draw_marker(editor_draft.gate_cell,"G",editor_brush_colors[8])
	}
	ui_copy("Brushes / 0–9 and letters","Cọ vẽ / phím 0–9 và chữ",ED_PANEL_X,112,17,LIGHT)
	for name,i in editor_brush_names { editor_draw_button(editor_palette_box(i),name,editor_brush_colors[i],int(editor_brush)==i,point) }
	for name,i in ([8]string{"UNDO Z","REDO ^Y","SAVE","DUPLICATE","OPEN","TEST T","SELECT Q","TEMPLATE B"}) {
		editor_draw_button(editor_button_box(i),name,TEAL,i==6 && editor_select_mode,point)
	}
	if editor_trace_mode { editor_draw_trace_hint() } else { editor_draw_gale_brush_hint() }
	if editor_has_goal_proof() { ui_copy("Challenge verified","Đã kiểm chứng thử thách",ED_PANEL_X,582,16,TEAL) }
	else if editor_has_proof() {
		txt:="PORTAL FINISH VERIFIED" if !editor_has_challenge(editor_meta.rules) else "PORTAL ONLY / GOAL UNPROVEN"
		ui_copy(txt,"Đã kiểm chứng lối ra" if !editor_has_challenge(editor_meta.rules) else "Đã tới lối ra; chưa kiểm chứng mục tiêu",ED_PANEL_X,582,15,TEAL)
	}
	else if editor_proof_stale { ui_copy("Proof outdated / play again","Bằng chứng đã cũ / thử lại",ED_PANEL_X,582,16,GOLD) }
	else { ui_copy("No verified solution","Chưa kiểm chứng lời giải",ED_PANEL_X,582,16,GOLD) }
	status,vi:="Layout check passed. Complete a test run to prove the route.","Bố cục hợp lệ. Chơi thử hết màn để kiểm chứng lối đi."
	color:=TEAL
	if editor_validation.problem!="" { status,vi,color=editor_validation.problem,"Bố cục chưa hợp lệ. Xem các ô được đánh dấu.",HOT }
	else if editor_validation_pending { status,vi,color="Release to run the full layout check.","Thả chuột để chạy kiểm tra toàn bộ bố cục.",GOLD }
	else if editor_validation.caution!="" { status,vi,color=editor_validation.caution,"Xem các điểm đang được đánh dấu trước khi thử.",GOLD }
	if editor_validation.problem=="" && !editor_validation_pending {
		if editor_validation.mixed_trace_action_warning {
			status,vi,color="Trace console shares E reach with another action. An eligible nearest target wins.","Nút phát Dấu Vọng chung vùng E với thiết bị khác. Mục hợp lệ gần nhất nhận E.",GOLD
		} else if editor_validation.mixed_action_warning && editor_validation.mixed_restart_warning {
			status,vi,color="E ranges overlap; restart can be flooded, pushed, or blocked in another phase.","Vùng E giao nhau; điểm hồi có thể ngập, bị đẩy hoặc kẹt ở nhịp khác.",GOLD
		} else if editor_validation.mixed_action_warning {
			status,vi,color="E ranges overlap. One eligible target wins; move the marked devices apart if needed.","Vùng E giao nhau. Chỉ một thiết bị sẽ nhận E; có thể tách các ô được đánh dấu.",GOLD
		} else if editor_validation.mixed_restart_warning {
			status,vi,color="Restart may flood, drift, or be blocked in another phase. Playtest each state.","Điểm hồi có thể ngập, bị đẩy hoặc kẹt ở nhịp khác. Hãy thử từng trạng thái.",GOLD
		}
	}
	if !editor_validation_pending && editor_validation.trace_note!=.None &&
	   (editor_validation.problem!="" || !editor_validation.mixed_trace_action_warning) {
		status,vi=editor_trace_message(editor_validation.trace_note)
		color=GOLD if editor_validation.problem=="" else HOT
	}
	ui_copy_fit(status,vi,24,645,21,color,957)
	rw_text(editor_status,24,679,17,LIGHT)
	ui_copy_fit("Ctrl+B Basin+CABLE / Shift+B Wind+SHUTTER","Ctrl+B Nước+Cáp / Shift+B Gió+Cửa Nhịp",25,83,15,TEAL,523)
	ui_copy_fit("Ctrl+Shift+B Trace+CABLE / N Trace+VALVE","Ctrl+Shift+B Dấu Vọng+Cáp / N Dấu Vọng+Van",550,83,14,ED_TRACE_ZONE_COLOR,445)
	ui_copy("Ctrl+L Trace tools","Ctrl+L Cọ Dấu Vọng",1023,80,14,ED_TRACE_ZONE_COLOR)
	if editor_draft.mix { ui_copy("Mixed E on / Ctrl+M","E phối hợp bật / Ctrl+M",1023,57,14,TEAL) }
	else { ui_copy("Mixed E off / Ctrl+M","E phối hợp tắt / Ctrl+M",1023,57,14,LIGHT) }
	ui_copy_fit("Ctrl+F7 Save draft / F8 Open","Ctrl+F7 Lưu nháp / F8 Mở",1004,658,14,TEAL,250)
	ui_copy_fit("Ctrl+J Notes / Ctrl+P Packs","Ctrl+J Ghi chú / Ctrl+P Gói",1004,680,14,TEAL,250)
	if editor_dialog!=.Closed { editor_dialog_draw(point) }
	editor_job_draw()
}

editor_mechanism_step :: proc(g:^Game, cmd:Controls) {
	if custom_physics(g) && cmd.action && overlap(g.hero.body,g.level.editor_switch) {
		g.mechanisms.shortcut=true
	}
}

editor_mechanism_draw :: proc(g:^Game) {
	b:=g.level.editor_gate
	if b.width<=0 { return }
	on:=g.mechanisms.shortcut
	tint:=TEAL if on else HOT
	if !on {
		block(b.x,b.y,b.width,b.height,alpha(HOT,85))
		for i in 0..<5 { block(b.x+f32(i)*12,b.y,4,b.height,HOT) }
	}
	rl.DrawRectangleLinesEx(b,2,alpha(tint,140))
	indicator(g.level.editor_switch,"" if g.mixed.enabled else "E / OPEN GATE",on)
}
