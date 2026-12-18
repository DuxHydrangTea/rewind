package main

import rl "vendor:raylib"

editor_author_meta:Editor_Metadata
editor_author_focus,editor_note_scroll:int
editor_author_digits:bool

editor_open_author :: proc() {
	editor_author_meta=editor_meta
	editor_author_focus,editor_note_scroll=0,0
	editor_author_digits=false
	editor_dialog=.Author
	editor_dialog_note=""
}
editor_author_cap :: proc(rules:^Challenge_Rules,focus:int) -> ^int {
	if focus==1 { return &rules.max_echoes }
	if focus==2 { return &rules.max_jumps }
	return &rules.max_ticks
}
editor_cap_label :: proc(n:int) -> string {
	if n<0 { return "OPEN" }
	return string(rl.TextFormat("%d",i32(n)))
}
editor_author_card :: proc(i:int) -> Rect { return {238+f32(i-1)*273,182,251,75} }
editor_author_input :: proc(point:Vec,tap:bool) {
	if tap && editor_hover(point,{894,115,142,38}) { editor_dialog=.Closed; return }
	ctrl:=rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)
	shift:=rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
	enter:=rl.IsKeyPressed(.ENTER)
	if ctrl && enter || tap && editor_hover(point,{843,547,193,42}) {
		if editor_apply_metadata(editor_author_meta) {
			editor_dialog=.Closed
			editor_status="Author settings applied to draft. Ctrl+S saves this room."
		} else { editor_dialog_note="Invalid goal. Caps must be in the allowed range." }
		return
	}
	if rl.IsKeyPressed(.TAB) {
		editor_author_focus=(editor_author_focus+(3 if shift else 1))%4
		editor_author_digits=false
	}
	for i in 1..=3 {
		if tap && editor_hover(point,editor_author_card(i)) {
			editor_author_focus=i
			editor_author_digits=false
		}
	}
	if tap && editor_hover(point,{238,297,798,181}) { editor_author_focus=0 }
	if editor_author_focus==0 {
		if rl.IsKeyPressed(.PAGE_UP) { editor_note_scroll=max(0,editor_note_scroll-3) }
		if rl.IsKeyPressed(.PAGE_DOWN) { editor_note_scroll+=3 }
		if rl.IsKeyPressed(.BACKSPACE) { editor_notes_back(&editor_author_meta.notes) }
		if enter { editor_notes_add(&editor_author_meta.notes,'\n') }
		if ctrl && rl.IsKeyPressed(.V) {
			if clip:=rl.GetClipboardText(); clip!=nil {
				ptr:=cast([^]u8)clip
				stop:=0
				for stop<ED_NOTE_CAP*2 && ptr[stop]!=0 { stop+=1 }
				for cp in transmute(string)ptr[:stop] {
					if cp=='\r' { continue }
					if !editor_note_char(cp) { continue }
					if !editor_notes_add(&editor_author_meta.notes,cp) { break }
				}
			}
		}
		for {
			cp:=rl.GetCharPressed()
			if cp==0 { break }
			if !ctrl { editor_notes_add(&editor_author_meta.notes,rune(cp)) }
		}
	} else {
		value:=editor_author_cap(&editor_author_meta.rules,editor_author_focus)
		if rl.IsKeyPressed(.DELETE) || rl.IsKeyPressed(.MINUS) { value^=-1; editor_author_digits=false }
		if rl.IsKeyPressed(.BACKSPACE) && value^>=0 { value^/=10; editor_author_digits=true }
		delta:=int(rl.IsKeyPressed(.RIGHT))-int(rl.IsKeyPressed(.LEFT))
		if delta!=0 {
			stride:=120 if editor_author_focus==3 && shift else 1
			value^=clamp(value^+delta*stride,-1,ED_PROOF_CAP)
			editor_author_digits=false
		}
		for {
			cp:=rl.GetCharPressed()
			if cp==0 { break }
			if cp<'0' || cp>'9' || ctrl { continue }
			start:=max(0,value^) if editor_author_digits else 0
			value^=min(ED_PROOF_CAP,start*10+int(cp-'0'))
			editor_author_digits=true
		}
	}
}

editor_draw_notes :: proc(n:^Editor_Notes,x,y:i32,cols,rows,skip:int) {
	s:=editor_notes_text(n)
	start,width,line_no:=0,0,0
	for r,at in s {
		if r=='\n' || width>=cols {
			if line_no>=skip && line_no<skip+rows {
				ui_vi_draw(s[start:at],f32(x),f32(y+i32(line_no-skip)*17),1.05,LIGHT)
			}
			line_no+=1
			width=0
			start=at
			if r=='\n' { start+=1; continue }
		}
		width+=1
	}
	if line_no>=skip && line_no<skip+rows {
		ui_vi_draw(s[start:],f32(x),f32(y+i32(line_no-skip)*17),1.05,LIGHT)
	}
}
editor_draw_tags :: proc(tags:Editor_Tags,x,y,max_w:i32) {
	left:=x
	for tag in Editor_Tag {
		if tag not_in tags { continue }
		label,_:=editor_tag_text(tag)
		width:=i32(len(label)*7+12)
		if left+width>x+max_w { break }
		block(f32(left),f32(y),f32(width),17,alpha(TEAL,36))
		rw_text(label,left+5,y+2,13,TEAL)
		left+=width+6
	}
}
editor_author_draw :: proc(p:Vec) {
	block(0,0,W,H,alpha(INK,205))
	r:=Rect{210,96,860,520}
	rl.DrawRectangleRounded(r,0.1,6,INK)
	rl.DrawRectangleRoundedLinesEx(r,0.1,6,2,TEAL)
	rw_text("WORKSHOP AUTHORS / NOTES AND CAPS",238,123,23,LIGHT)
	editor_draw_button({894,115,142,38},"CANCEL",LIGHT,false,p)
	for i in 1..=3 {
		b:=editor_author_card(i)
		name:="MAX ECHOES" if i==1 else "MAX JUMPS" if i==2 else "MAX ACTIVE TICKS"
		editor_draw_button(b,"",TEAL,editor_author_focus==i,p)
		rw_text(name,i32(b.x+12),198,16,LIGHT)
		v:=editor_author_cap(&editor_author_meta.rules,i)^
		rw_text(editor_cap_label(v),i32(b.x+12),225,19,TEAL)
		if i==3 { rw_text("120 TICKS / SEC",i32(b.x+102),228,13,LIGHT) }
	}
	rw_text("AUTHOR NOTE  /  OPTIONAL  /  UTF-8",238,271,17,LIGHT)
	block(238,297,798,181,alpha(TEAL,16))
	rl.DrawRectangleLinesEx({238,297,798,181},1,TEAL if editor_author_focus==0 else SLATE)
	if editor_author_meta.notes.len==0 {
		rw_text("What should a first-time player notice?",251,312,16,LIGHT)
	} else { editor_draw_notes(&editor_author_meta.notes,251,309,102,9,editor_note_scroll) }
	rw_text(string(rl.TextFormat("%d / %d bytes",i32(editor_author_meta.notes.len),i32(ED_NOTE_CAP))),902,460,13,TEAL)
	caution:=editor_goal_caution(&editor_draft,editor_author_meta.rules)
	if caution!="" { rw_text(caution,238,491,15,GOLD) }
	rw_text("TAB field / digits or arrows for caps / DEL removes cap",238,522,15,LIGHT)
	rw_text("Notes: Enter newline / Ctrl+V paste / PageUp/Down scroll",238,545,15,LIGHT)
	rw_text("An open goal has no cap. Zero is an actual limit.",238,573,15,TEAL)
	editor_draw_button({843,547,193,42},"APPLY  CTRL+ENTER",TEAL,true,p)
}
editor_draw_goal_caps :: proc(rules:Challenge_Rules,x,y:i32) {
	if !editor_has_challenge(rules) { rw_text("No authored caps",x,y,15,LIGHT); return }
	rw_text("AUTHORED CHALLENGE",x,y,16,TEAL)
	rw_text("Echoes:",x,y+23,14,LIGHT)
	rw_text(editor_cap_label(rules.max_echoes),x+112,y+23,14,GOLD)
	rw_text("Jumps:",x,y+43,14,LIGHT)
	rw_text(editor_cap_label(rules.max_jumps),x+112,y+43,14,GOLD)
	rw_text("Active ticks:",x,y+63,14,LIGHT)
	rw_text(editor_cap_label(rules.max_ticks),x+112,y+63,14,GOLD)
}

editor_draw_live_goals :: proc(g:^Game) {
	if g.challenge.id!=CHALLENGE_WORKSHOP { return }
	o:=challenge_outcome(g)
	block(620,81,639,32,alpha(INK,228))
	rules:=g.challenge.rules
	live:=[3]int{o.echoes,o.jumps,o.ticks}
	caps:=[3]int{rules.max_echoes,rules.max_jumps,rules.max_ticks}
	labels:=[3]string{"ECHOES","JUMPS","TICKS"}
	for label,i in labels {
		x:=632+i32(i)*205
		c:=TEAL if challenge_metric_ok(caps[i],live[i]) else GOLD
		rw_text(label,x,89,15,LIGHT)
		rw_text(string(rl.TextFormat("%d /",i32(live[i]))),x+79,89,15,c)
		rw_text(editor_cap_label(caps[i]),x+129,89,15,c)
	}
}
