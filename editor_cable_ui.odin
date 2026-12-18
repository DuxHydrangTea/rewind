package main

import "core:fmt"
import rl "vendor:raylib"

ED_CABLE_COLOR :: rl.Color{125,229,211,255}
ED_CABLE_ALT_COLOR :: rl.Color{243,190,100,255}
Editor_Cable_Tool :: enum u8 {Start, Main, Alt, Manual, Echo}
editor_cable_tool:Editor_Cable_Tool
editor_cable_slot,editor_cable_group:int
editor_cable_ticks:int=ED_CABLE_DEFAULT
editor_cable_tool_names :: [5]string{"START","MAIN LANDING","ALT LANDING","MANUAL SELECTOR","ECHO HOLDER"}

editor_cable_focus :: proc(i:int) {
	editor_cable_slot=i
	rail:=editor_draft.cable_rails[i]
	editor_cable_ticks=int(rail.ticks) if rail.ticks>0 else ED_CABLE_DEFAULT
	if rail.group>0 { editor_cable_group=int(rail.group)-1 }
}
editor_cable_preset :: proc(key:rl.KeyboardKey) -> bool {
	#partial switch key {
	case .J:
		editor_cable_tool=Editor_Cable_Tool((int(editor_cable_tool)+1)%5)
	case .COMMA,.PERIOD:
		d:=1 if key==.PERIOD else -1
		editor_cable_focus((editor_cable_slot+ED_CABLE_RAILS+d)%ED_CABLE_RAILS)
	case .UP,.DOWN:
		d:=1 if key==.UP else -1
		editor_cable_group=(editor_cable_group+ED_CABLE_GROUPS+d)%ED_CABLE_GROUPS
		if editor_cable_tool==.Alt && editor_draft.cable_rails[editor_cable_slot].alt!=0 {
			before:=editor_draft
			editor_draft.cable_rails[editor_cable_slot].group=u8(editor_cable_group+1)
			editor_commit(before)
		}
	case .LEFT_BRACKET,.RIGHT_BRACKET:
		d:=12 if key==.RIGHT_BRACKET else -12
		rail:=&editor_draft.cable_rails[editor_cable_slot]
		if rail.ticks>0 { editor_cable_ticks=int(rail.ticks) }
		editor_cable_ticks=clamp(editor_cable_ticks+d,ED_CABLE_MIN,ED_CABLE_MAX)
		if rail.ticks>0 {
			before:=editor_draft
			rail.ticks=u16(editor_cable_ticks)
			editor_commit(before)
		}
	case: return false
	}
	return true
}
editor_cable_pick :: proc(hit:int) -> bool {
	if !editor_cell_valid(hit) { return false }
	cell:=u8(hit+1)
	for rail,i in editor_draft.cable_rails {
		for c,j in ([3]u8{rail.start,rail.main,rail.alt}) {
			if c!=cell { continue }
			editor_cable_focus(i)
			editor_cable_tool=Editor_Cable_Tool(j)
			return true
		}
	}
	for c,i in editor_draft.cable_switch {
		if c==cell || editor_draft.cable_echo[i]==cell {
			editor_cable_group=i
			editor_cable_tool=.Manual if c==cell else .Echo
			return true
		}
	}
	return false
}
editor_cable_set :: proc(r:^Editor_Room,tool:Editor_Cable_Tool,cell,slot,group,ticks:int,erase:=false) -> bool {
	if !editor_cell_valid(cell) || slot<0 || slot>=ED_CABLE_RAILS || group<0 || group>=ED_CABLE_GROUPS ||
	   ticks<ED_CABLE_MIN || ticks>ED_CABLE_MAX { return false }
	pos:=u8(cell+1)
	if tool==.Manual || tool==.Echo {
		link:=&r.cable_switch[group] if tool==.Manual else &r.cable_echo[group]
		if erase { if link^!=pos { return false }; link^=0 }
		else { link^=pos }
		return true
	}
	rail:=&r.cable_rails[slot]
	field:=&rail.start if tool==.Start else &rail.main if tool==.Main else &rail.alt
	if erase {
		if field^!=pos { return false }
		field^=0
		if tool==.Alt { rail.group=0 }
		if rail.start==0 && rail.main==0 && rail.alt==0 { rail^={} }
		return true
	}
	field^=pos
	if rail.ticks==0 { rail.ticks=u16(ticks) }
	if tool==.Alt { rail.group=u8(group+1) }
	return true
}
editor_cable_click :: proc(hit:int,tap,erase:bool) {
	if !tap && !erase { return }
	before:=editor_draft
	if !editor_cable_set(&editor_draft,editor_cable_tool,hit,editor_cable_slot,editor_cable_group,editor_cable_ticks,erase) { return }
	editor_commit(before)
	editor_status="Cable marker removed." if erase else "Cable marker placed. Inspect the room check or test both branches."
}
editor_draw_cable_hint :: proc() {
	rail:=editor_draft.cable_rails[editor_cable_slot]
	ticks:=int(rail.ticks) if rail.ticks>0 else editor_cable_ticks
	rw_text(fmt.tprintf("CABLE %d  |  BRANCH %d",editor_cable_slot+1,editor_cable_group+1),ED_PANEL_X,533,16,ED_CABLE_COLOR)
	names:=editor_cable_tool_names
	rw_text(fmt.tprintf("%s  %d TICKS",names[editor_cable_tool],ticks),ED_PANEL_X,552,13,LIGHT)
	rw_text("J mode / , . rail / Up Down branch",ED_PANEL_X,606,12,LIGHT)
	rw_text("[ ] duration / right click removes",ED_PANEL_X,626,12,LIGHT)
}
editor_cable_screen :: proc(c:u8,x,y,dx,dy:f32) -> Vec {
	p:=editor_cable_point(c)
	return {x+p.x*dx/ED_WORLD_CELL,y+p.y*dy/ED_WORLD_CELL}
}
editor_draw_cable_layout :: proc(r:^Editor_Room,x,y,dx,dy:f32,preview:bool) {
	for rail,i in r.cable_rails {
		if rail.start>0 {
			at:=editor_cable_screen(rail.start,x,y,dx,dy)
			for goal,j in ([2]u8{rail.main,rail.alt}) {
				if goal==0 { continue }
				b:=editor_cable_screen(goal,x,y,dx,dy)
				line(at.x,at.y,b.x,b.y,2,alpha(ED_CABLE_COLOR if j==0 else ED_CABLE_ALT_COLOR,144))
			}
		}
		for c,j in ([3]u8{rail.start,rail.main,rail.alt}) {
			if c==0 || !editor_cable_coord(c) { continue }
			p:=editor_cable_screen(c,x,y,dx,dy)
			color:=ED_CABLE_ALT_COLOR if j==2 else ED_CABLE_COLOR
			rl.DrawCircleLinesV(p,4 if preview else 7,color)
			if !preview { rw_text(fmt.tprintf("%s%d","S" if j==0 else "M" if j==1 else "A",i+1),i32(p.x+8),i32(p.y-7),13,color) }
		}
	}
	for c,i in r.cable_switch {
		for link,j in ([2]u8{c,r.cable_echo[i]}) {
			if link==0 || !editor_cable_coord(link) { continue }
			p:=editor_cable_screen(link,x,y,dx,dy)
			rw_text(fmt.tprintf("%s%d","V" if j==0 else "E",i+1),i32(p.x-8),i32(p.y+dy/2),10 if preview else 14,ED_CABLE_ALT_COLOR)
		}
	}
}
