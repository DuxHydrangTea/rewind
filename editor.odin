package main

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
editor_validation: Editor_Check
editor_certificate: Editor_Proof
editor_recording: Editor_Proof
editor_previous: Game
editor_undo: [ED_UNDO_CAP]Editor_Room
editor_undo_at,editor_undo_count: int
editor_drag_cell: int
editor_drag_active: bool
editor_brush: Editor_Brush
editor_status: string

editor_brush_names :: [9]string{"ERASE","SOLID","THORNS","FERRY","SPAWN","EXIT","CHECKPOINT","SWITCH","GATE"}
editor_brush_colors := [9]rl.Color{
	LIGHT, rl.Color{130,169,212,255}, HOT, TEAL, rl.Color{178,242,180,255}, GOLD, rl.Color{204,172,251,255}, rl.Color{135,214,249,255}, rl.Color{249,147,148,255},
}

editor_init :: proc() {
	if editor_ready { return }
	editor_ready=true
	editor_brush=.Solid
	editor_draft=editor_default()
	editor_drag_cell=-1
	dir:=rec_directory()
	defer delete(dir)
	path:=editor_path(dir)
	defer delete(path)
	if editor_read_file(path,&editor_draft,&editor_certificate) { editor_status="Loaded local workshop room." }
	editor_validation=editor_check(&editor_draft)
}
editor_load :: proc(g:^Game) -> bool {
	if !editor_room_load(g,&editor_draft) { return false }
	editor_recording={checksum=editor_checksum(&editor_draft)}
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
	if n<=0 || n>ED_PROOF_CAP {
		editor_status="Run ended; replay exceeds the 90 s limit."
	} else if editor_replay(&editor_draft,editor_recording.tape[:n],editor_recording.checksum) {
		editor_certificate=editor_recording
		editor_status="Clear verified. Ctrl+S saves its proof."
	} else {
		editor_status="Finished; current input could not prove the clear."
	}
	editor_recording.len=0
}
editor_push_undo :: proc() {
	editor_undo[editor_undo_at]=editor_draft
	editor_undo_at=(editor_undo_at+1)%ED_UNDO_CAP
	editor_undo_count=min(editor_undo_count+1,ED_UNDO_CAP)
}
editor_pop_undo :: proc() {
	if editor_undo_count==0 { editor_status="Nothing to undo."; return }
	editor_undo_at=(editor_undo_at+ED_UNDO_CAP-1)%ED_UNDO_CAP
	editor_undo_count-=1
	editor_draft=editor_undo[editor_undo_at]
	editor_validation=editor_check(&editor_draft)
	editor_status="Undid last edit."
}
editor_has_proof :: proc() -> bool {
	return editor_certificate.len>0 && editor_certificate.checksum==editor_checksum(&editor_draft)
}

editor_save :: proc() {
	dir:=rec_directory()
	defer delete(dir)
	path:=editor_path(dir)
	defer delete(path)
	n:=editor_certificate.len if editor_has_proof() else 0
	if editor_write_file(dir,path,&editor_draft,editor_certificate.tape[:n]) {
		editor_status="Saved room and replay proof." if n>0 else "Saved workshop room locally."
	} else {
		editor_status="Not saved: invalid file or no write permission."
	}
}
editor_restore :: proc() {
	dir:=rec_directory()
	defer delete(dir)
	path:=editor_path(dir)
	defer delete(path)
	room:Editor_Room
	proof:Editor_Proof
	if !editor_read_file(path,&room,&proof) { editor_status="No valid saved workshop room."; return }
	editor_push_undo()
	editor_draft,editor_certificate=room,proof
	editor_validation=editor_check(&editor_draft)
	editor_status="Loaded room; replay checked." if proof.len>0 else "Loaded local workshop room."
}
editor_mouse_position :: proc() -> Vec {
	point:=rl.GetMousePosition()
	if ui_target.id==0 { return point }
	dst:=ui_letterbox(rl.GetScreenWidth(),rl.GetScreenHeight())
	if dst.width<=0 || dst.height<=0 { return {-1,-1} }
	return (point-Vec{dst.x,dst.y})*(f32(W)/dst.width)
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
	return {ED_PANEL_X+f32(i%2)*128,145+f32(i/2)*42,120,36}
}
editor_button_box :: proc(i:int) -> Rect {
	return {ED_PANEL_X+f32(i%2)*128,355+f32(i/2)*43,120,36}
}
editor_hover :: proc(p:Vec,b:Rect) -> bool { return rl.CheckCollisionPointRec(p,b) }

editor_menu :: proc(g:^Game) -> bool {
	editor_init()
	if rl.IsKeyPressed(.F2) {
		if editor_open {
			editor_open=false
			if editor_have_previous { g^=editor_previous }
			editor_have_previous=false
			return true
		}
		if g.editor_room==0 {
			editor_previous=g^
			editor_have_previous=true
		}
		editor_open=true
		editor_drag_active=false
		return true
	}
	if g.editor_room>0 && !editor_open && rl.IsKeyPressed(.T) {
		editor_open=true
		editor_drag_active=false
		return true
	}
	if !editor_open { return false }
	keys := [9]rl.KeyboardKey{.ZERO,.ONE,.TWO,.THREE,.FOUR,.FIVE,.SIX,.SEVEN,.EIGHT}
	for key,i in keys { if rl.IsKeyPressed(key) { editor_brush=Editor_Brush(i) } }
	point:=editor_mouse_position()
	left:=rl.IsMouseButtonDown(.LEFT)
	right:=rl.IsMouseButtonDown(.RIGHT)
	tap:=rl.IsMouseButtonPressed(.LEFT)
	ctrl:=rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)
	undo:=rl.IsKeyPressed(.Z) || tap && editor_hover(point,editor_button_box(0))
	save:=ctrl && rl.IsKeyPressed(.S) || tap && editor_hover(point,editor_button_box(1))
	load:=ctrl && rl.IsKeyPressed(.O) || tap && editor_hover(point,editor_button_box(2))
	play:=rl.IsKeyPressed(.T) || tap && editor_hover(point,editor_button_box(3))
	for i in 0..<len(editor_brush_names) {
		if tap && editor_hover(point,editor_palette_box(i)) { editor_brush=Editor_Brush(i) }
	}
	if undo { editor_pop_undo() }
	if save { editor_save() }
	if load { editor_restore() }
	if rl.IsKeyPressed(.N) {
		editor_push_undo()
		editor_draft=editor_default()
		editor_validation=editor_check(&editor_draft)
		editor_status="Starter floor restored. Z can undo."
	}
	if play {
		if editor_validation.problem!="" { editor_status="Fix the red issue before testing." }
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
	hit:=editor_grid_at(point)
	if !left && !right {
		editor_drag_active=false
		editor_drag_cell=-1
	} else if hit>=0 {
		if !editor_drag_active {
			editor_push_undo()
			editor_drag_active=true
			editor_drag_cell=hit
		}
		if left || right {
			brush:=Editor_Brush.Erase if right else editor_brush
			before:=editor_draft
			editor_brush_line(&editor_draft,brush,editor_drag_cell,hit)
			if editor_draft!=before {
				editor_validation=editor_check(&editor_draft)
				editor_status=""
			}
		}
		editor_drag_cell=hit
	}
	return true
}

editor_draw_button :: proc(b:Rect,name:string,tint:rl.Color,active:bool,point:Vec) {
	lit:=active || editor_hover(point,b)
	rl.DrawRectangleRounded(b,0.19,5,alpha(tint,46 if lit else 18))
	rl.DrawRectangleRoundedLinesEx(b,0.19,5,1,tint if lit else alpha(tint,85))
	rw_text(name,i32(b.x+10),i32(b.y+10),15,tint)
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
			caption:="WORKSHOP TEST  |  F2 / T: return to editor"
			if g.mode==.Won || g.finished_run {
				caption="CLEAR VERIFIED  |  F2 / T: editor, then Ctrl+S" if editor_has_proof() else "ROOM CLEAR  |  F2 / T: editor"
			}
			r:=Rect{24,82,556,30}
			rl.DrawRectangleRounded(r,0.22,5,alpha(INK,227))
			rw_text(caption,38,89,17,TEAL)
		}
		return
	}
	block(0,0,W,H,INK)
	rw_text("REWIND  /  LOCAL WORKSHOP",24,20,31,LIGHT)
	rw_text("Paint a room, then prove it with a real run.",25,60,18,TEAL)
	rw_text("F2   CLOSE WORKSHOP",1006,29,17,LIGHT)
	block(ED_GRID_X,ED_GRID_Y,ED_GRID_W,ED_GRID_H,rl.Color{17,33,53,255})
	point:=editor_mouse_position()
	for cell,i in editor_draft.cells {
		b:=editor_grid_box(i)
		#partial switch cell {
		case .Solid: block(b.x+1,b.y+1,b.width-2,b.height-2,alpha(editor_brush_colors[1],110)); block(b.x+2,b.y+2,b.width-4,3,editor_brush_colors[1])
		case .Thorns: spike_belt(b.x+1,b.y+b.height-7,b.width-2)
		case .Ferry:
			w:=min(b.width*3,ED_GRID_X+ED_GRID_W-b.x)
			block(b.x+1,b.y+4,b.width-2,17,alpha(TEAL,140))
			for j in 0..<int(w/9) { block(b.x+f32(j*9),b.y+24,5,2,alpha(TEAL,160)) }
		}
		rl.DrawRectangleLinesEx(b,1,alpha(LIGHT,25))
	}
	hit:=editor_grid_at(point)
	if hit>=0 { rl.DrawRectangleLinesEx(editor_grid_box(hit),2,editor_brush_colors[editor_brush]) }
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
	rw_text("BRUSHES   /   0-8",ED_PANEL_X,112,17,LIGHT)
	for name,i in editor_brush_names { editor_draw_button(editor_palette_box(i),name,editor_brush_colors[i],int(editor_brush)==i,point) }
	for name,i in ([4]string{"UNDO  Z","SAVE","LOAD","TEST  T"}) {
		editor_draw_button(editor_button_box(i),name,TEAL,false,point)
	}
	rw_text("L-drag paints / R-drag erases",ED_PANEL_X,453,15,LIGHT)
	rw_text("Ctrl+S save / Ctrl+O load",ED_PANEL_X,476,15,LIGHT)
	rw_text("N starter / ferry goes right",ED_PANEL_X,499,15,LIGHT)
	rw_text("E: trigger switch in test",ED_PANEL_X,522,14,LIGHT)
	if editor_has_proof() { rw_text("SOLUTION REPLAY VERIFIED",ED_PANEL_X,568,16,TEAL) }
	else { rw_text("NO VERIFIED SOLUTION",ED_PANEL_X,568,16,GOLD) }
	rw_text("Only this exact room is certified.",ED_PANEL_X,594,14,LIGHT)
	status:="Layout check passed. Complete a test run to prove the route."
	color:=TEAL
	if editor_validation.problem!="" { status,color=editor_validation.problem,HOT }
	else if editor_validation.caution!="" { status,color=editor_validation.caution,GOLD }
	rw_text(status,24,645,21,color)
	rw_text(editor_status,24,679,17,LIGHT)
}

editor_mechanism_step :: proc(g:^Game, cmd:Controls) {
	if g.editor_room>0 && cmd.action && overlap(g.hero.body,g.level.editor_switch) {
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
	indicator(g.level.editor_switch,"E / OPEN GATE",on)
}
