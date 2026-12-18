package game

import "core:fmt"
import rl "vendor:raylib"

ED_TIDE_COLOR :: rl.Color{91,196,235,255}
ED_VALVE_COLOR :: rl.Color{176,217,242,255}
editor_tide_id:int
editor_tide_tune:u8=ED_TIDE_DEFAULT
editor_tide_alt:u8
editor_tide_live:bool
editor_tide_a,editor_tide_b,editor_tide_slot:int
editor_tide_drag_tune:u8

editor_tide_preset :: proc(brush:Editor_Brush,key:rl.KeyboardKey) -> bool {
	if brush!=.Water && brush!=.Valve { return false }
	#partial switch key {
	case .COMMA: editor_tide_id=(editor_tide_id+ED_TIDE_CAP-1)%ED_TIDE_CAP; return true
	case .PERIOD: editor_tide_id=(editor_tide_id+1)%ED_TIDE_CAP; return true
	}
	if brush==.Valve {
		if key==.LEFT_BRACKET { editor_tide_alt=(editor_tide_alt+2)%3 }
		else if key==.RIGHT_BRACKET { editor_tide_alt=(editor_tide_alt+1)%3 }
		else { return false }
		return true
	}
	#partial switch key {
	case .LEFT: editor_tide_tune=(editor_tide_tune&0xfc)|0
	case .RIGHT: editor_tide_tune=(editor_tide_tune&0xfc)|1
	case .UP: editor_tide_tune=(editor_tide_tune&0xfc)|2
	case .DOWN: editor_tide_tune=(editor_tide_tune&0xfc)|3
	case .LEFT_BRACKET,.RIGHT_BRACKET:
		delta:=u8(1) if key==.RIGHT_BRACKET else 2
		editor_tide_tune=(editor_tide_tune&0xf3)|((((editor_tide_tune>>2)&3)+delta)%3<<2)
	case .P:
		editor_tide_tune=(editor_tide_tune&0xcf)|((((editor_tide_tune>>4)&3)+1)%3<<4)
	case .F: editor_tide_tune~=64
	case: return false
	}
	return true
}

editor_tide_sample :: proc(hit:int,brush:Editor_Brush) -> bool {
	if !editor_cell_valid(hit) { return false }
	if brush==.Water {
		for z,i in editor_draft.tide {
			if editor_tide_contains(z,hit) {
				editor_tide_id,editor_tide_tune=i,z.tune
				return true
			}
		}
	} else if brush==.Valve {
		for v,i in editor_draft.valves {
			if int(v.cell)-1==hit {
				editor_tide_id,editor_tide_alt=i,v.depth
				return true
			}
		}
	}
	return false
}

// A full rectangle is one edit. Out-of-grid release cancels without mutating
// anything; a right-click over water can clear only that authored slot.
editor_tide_frame :: proc(hit:int,brush:Editor_Brush,tap,down,release,erase:bool) {
	if erase && editor_cell_valid(hit) {
		before:=editor_draft
		if editor_tide_sample(hit,brush) {
			if brush==.Water {
				editor_draft.tide[editor_tide_id],editor_draft.valves[editor_tide_id]={},{}
				editor_status="Removed this basin and its linked valve."
			} else {
				editor_draft.valves[editor_tide_id]={}
				editor_status="Removed this valve."
			}
			editor_commit(before)
		}
		editor_tide_live=false
		return
	}
	if brush==.Valve {
		if tap && editor_cell_valid(hit) {
			before:=editor_draft
			if editor_tide_valve(&editor_draft,editor_tide_id,hit,editor_tide_alt) {
				editor_commit(before)
				editor_status="Valve placed. E changes the linked basin in the test run."
			}
		}
		return
	}
	if tap {
		editor_tide_live=editor_cell_valid(hit)
		if editor_tide_live {
			editor_tide_a,editor_tide_b=hit,hit
			editor_tide_slot,editor_tide_drag_tune=editor_tide_id,editor_tide_tune
		}
	}
	if !editor_tide_live { return }
	if down && editor_cell_valid(hit) { editor_tide_b=hit }
	if release {
		editor_tide_live=false
		if !editor_cell_valid(hit) { editor_status="Water rectangle cancelled outside the board."; return }
		before:=editor_draft
		if editor_tide_paint(&editor_draft,editor_tide_slot,editor_tide_a,hit,editor_tide_drag_tune) {
			editor_commit(before)
			editor_status="Placed or resized the selected basin as one edit."
		}
	} else if !down && !tap {
		editor_tide_live=false
	}
}

editor_draw_tide_hint :: proc() {
	depths:=[3]string{"DRY","HALF","FULL"}
	rw_text(fmt.tprintf("%s  %d  /  , .  SELECT ID","VALVE" if editor_brush==.Valve else "WATER BASIN",editor_tide_id+1),ED_PANEL_X,533,15,ED_TIDE_COLOR)
	if editor_brush==.Valve {
		rw_text(fmt.tprintf("TARGET %s   [ / ]",depths[editor_tide_alt]),ED_PANEL_X,553,17,LIGHT)
		rw_text("Click to place; E in test run.",ED_PANEL_X,607,14,LIGHT)
	} else {
		strengths:=[3]string{"STILL","LIGHT","STRONG"}
		rw_text(fmt.tprintf("%s %s / %s / %s",editor_wind_arrow(editor_tide_tune),strengths[(editor_tide_tune>>2)&3],
			depths[(editor_tide_tune>>4)&3],"FLOAT" if editor_tide_tune&64!=0 else "-"),ED_PANEL_X,553,17,LIGHT)
		rw_text("Drag box. Arrows / [ ] / P / F.",ED_PANEL_X,607,14,LIGHT)
	}
	rw_text("Right-click removes; Q copies terrain.",ED_PANEL_X,628,12,LIGHT)
}
editor_draw_tide_layout :: proc(r:^Editor_Room,x,y,dx,dy:f32,preview:bool) {
	for z,i in r.tide {
		if z.first==0 || !editor_tide_box_valid(z) { continue }
		box:=editor_tide_box(z)
		display:=Rect{x+box.x*dx/ED_WORLD_CELL,y+box.y*dy/ED_WORLD_CELL,box.width*dx/ED_WORLD_CELL,box.height*dy/ED_WORLD_CELL}
		selected:=!preview && (editor_brush==.Water || editor_brush==.Valve) && editor_tide_id==i
		h:=display.height*f32((z.tune>>4)&3)*0.5
		if h>0 { block(display.x+1,display.y+display.height-h+1,max(1,display.width-2),max(1,h-2),alpha(ED_TIDE_COLOR,78 if selected else 52)) }
		rl.DrawRectangleLinesEx(display,2 if selected else 1,alpha(ED_TIDE_COLOR,255 if selected else 178))
		arrow:=editor_wind_arrow(z.tune) if z.tune&12!=0 else ""
		if !preview {
			rw_text(fmt.tprintf("B%d %s",i+1,arrow),i32(display.x+5),i32(display.y+3),15,ED_TIDE_COLOR)
		}
	}
	for v,i in r.valves {
		cell:=int(v.cell)-1
		if !editor_cell_valid(cell) { continue }
		xx:=x+f32(cell%ED_COLS)*dx
		yy:=y+f32(cell/ED_COLS)*dy
		rl.DrawRectangleLinesEx({xx+2,yy+2,dx-4,dy-4},1,ED_VALVE_COLOR)
		rw_text(fmt.tprintf("V%d",i+1),i32(xx+3),i32(yy+2),10 if preview else 15,ED_VALVE_COLOR)
	}
	if editor_tide_live && !preview {
		q:=editor_selection(editor_tide_a,editor_tide_b)
		display:=Rect{x+f32(q.x)*dx,y+f32(q.y)*dy,f32(q.w)*dx,f32(q.h)*dy}
		block(display.x,display.y,display.width,display.height,alpha(ED_TIDE_COLOR,62))
		rl.DrawRectangleLinesEx(display,3,ED_TIDE_COLOR)
	}
}
