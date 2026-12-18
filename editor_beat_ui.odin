package main

import "core:fmt"
import rl "vendor:raylib"

ED_SHUTTER_COLOR :: rl.Color{244,160,118,255}
ED_PHASE_COLOR :: rl.Color{184,160,246,255}
ED_BRAKE_COLOR :: rl.Color{252,213,110,255}
editor_beat_id,editor_beat_offset:int
editor_beat_period:int=120
editor_beat_half:bool

editor_beat_is_brush :: proc(b:Editor_Brush) -> bool { return b>=.Shutter && b<=.Brake }
editor_beat_sync_group :: proc() {
	g:=editor_draft.beat_groups[editor_beat_id]
	if g.period>0 { editor_beat_period,editor_beat_offset=int(g.period),int(g.offset) }
}
editor_beat_select_group :: proc(i:int) {
	editor_beat_id=i
	editor_beat_period,editor_beat_offset=120,0
	editor_beat_sync_group()
}
editor_beat_preset :: proc(b:Editor_Brush,key:rl.KeyboardKey) -> bool {
	if !editor_beat_is_brush(b) { return false }
	#partial switch key {
	case .COMMA: editor_beat_select_group((editor_beat_id+ED_BEAT_GROUPS-1)%ED_BEAT_GROUPS); return true
	case .PERIOD: editor_beat_select_group((editor_beat_id+1)%ED_BEAT_GROUPS); return true
	case .F:
		if b==.Brake { return false }
		editor_beat_half=!editor_beat_half
		return true
	case .LEFT_BRACKET,.RIGHT_BRACKET:
		editor_beat_sync_group()
		dir:=1 if key==.RIGHT_BRACKET else -1
		editor_beat_period=clamp(editor_beat_period+dir*24,24,1200)
		editor_beat_offset%=editor_beat_period
	case .LEFT,.RIGHT,.UP,.DOWN:
		editor_beat_sync_group()
		delta:=0
		#partial switch key {
		case .LEFT: delta=-6
		case .RIGHT: delta=6
		case .UP: delta=1
		case .DOWN: delta=-1
		}
		editor_beat_offset=(editor_beat_offset+editor_beat_period+delta)%editor_beat_period
	case: return false
	}
	// Once a group exists, tuning the clock is one actual edit, and makes
	// its previous proof stale. A new group uses the knobs upon placement.
	if editor_draft.beat_groups[editor_beat_id].period>0 {
		before:=editor_draft
		editor_draft.beat_groups[editor_beat_id]={u16(editor_beat_period),u16(editor_beat_offset)}
		editor_commit(before)
	}
	return true
}
editor_beat_sample :: proc(hit:int) -> bool {
	b,i,ok:=editor_beat_find(&editor_draft,hit)
	if !ok { return false }
	part:=editor_beat_parts(&editor_draft,b)[i]
	editor_brush=b
	editor_beat_select_group(int(part.group))
	editor_beat_half=part.half!=0
	return true
}
editor_beat_click :: proc(hit:int,b:Editor_Brush,tap,erase:bool) {
	if !editor_cell_valid(hit) || (!tap && !erase) { return }
	before:=editor_draft
	if erase {
		if !editor_beat_erase(&editor_draft,hit) { return }
		editor_beat_select_group(editor_beat_id)
		editor_status="Rhythm device removed."
	} else {
		editor_beat_sync_group()
		if !editor_beat_put(&editor_draft,b,hit,editor_beat_id,editor_beat_half,editor_beat_period,editor_beat_offset) {
			editor_status="Rhythm device limit or occupied rhythm cell."
			return
		}
		editor_status="Rhythm device placed in the selected group."
	}
	editor_commit(before)
}
editor_draw_beat_hint :: proc() {
	rw_text(fmt.tprintf("RHYTHM GROUP %d  /  , .",editor_beat_id+1),ED_PANEL_X,533,15,ED_PHASE_COLOR)
	current:=editor_draft.beat_groups[editor_beat_id]
	period,offset:=editor_beat_period,editor_beat_offset
	if current.period>0 { period,offset=int(current.period),int(current.offset) }
	rw_text(fmt.tprintf("%d TICKS  |  PHASE %d",period,offset),ED_PANEL_X,553,17,LIGHT)
	rw_text("[ / ] cadence; arrows phase in ticks.",ED_PANEL_X,607,13,LIGHT)
	if editor_brush==.Brake { rw_text("E in test marks echo; echo holds plate.",ED_PANEL_X,628,12,LIGHT) }
	else { rw_text("F: solid in first half" if !editor_beat_half else "F: solid in second half",ED_PANEL_X,628,12,LIGHT) }
}
editor_draw_beat_layout :: proc(r:^Editor_Room,x,y,dx,dy:f32,preview:bool) {
	for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
		for p in editor_beat_parts(r,b) {
			if p.cell==0 || !editor_beat_part_ok(p,b) { continue }
			box:=editor_beat_box(p,b)
			display:=Rect{x+box.x*dx/ED_WORLD_CELL,y+box.y*dy/ED_WORLD_CELL,box.width*dx/ED_WORLD_CELL,box.height*dy/ED_WORLD_CELL}
			color:=ED_SHUTTER_COLOR if b==.Shutter else ED_PHASE_COLOR if b==.Phase else ED_BRAKE_COLOR
			block(display.x,display.y,display.width,display.height,alpha(color,112))
			rl.DrawRectangleLinesEx(display,1,color)
			label:=fmt.tprintf("%s%d%s","S" if b==.Shutter else "P" if b==.Phase else "B",int(p.group)+1,"+" if p.half!=0 else "")
			rw_text(label,i32(display.x+1),i32(display.y-7 if b==.Brake else display.y+1),10 if preview else 14,color)
		}
	}
}
