package game

import "core:fmt"
import narrative "../story"
import ui "../ui"
import rl "vendor:raylib"

STORY_HUB_RECT :: Rect{86,20,249,38}
STORY_CARD_RECT :: Rect{105,123,1070,261}
STORY_NEXT :: Rect{924,321,248,46}
STORY_SKIP :: Rect{658,321,248,46}
STORY_FINAL_OFFSET :: f32(313)
STORY_PAPER :: rl.Color{17,27,43,255}
STORY_KHA_COAT :: rl.Color{170,143,108,255}
STORY_KHA_PAPER :: rl.Color{230,194,146,255}
STORY_MAI_PAPER :: rl.Color{128,223,216,255}

story_hub_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,STORY_HUB_RECT)
}

draw_story_hub_link :: proc() {
	r:=STORY_HUB_RECT
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else GOLD
	rw_card(r,c,248)
	if hover { ui_card_focus(r) }
	ui.Draw_Story_Identity(.Radio,{r.x+21,r.y+18},12,c,INK)
	ui_copy_fit("Story","Câu chuyện",i32(r.x)+42,i32(r.y)+7,19,LIGHT,113)
	ui_secondary("CTRL+F3","CTRL+F3",r.x+158,r.y+15,84,1.45,c)
}

story_panel_offset :: proc() -> f32 {
	return STORY_FINAL_OFFSET if story_session.beat==.Contact_5 || story_session.beat==.Finale else 0
}
story_shift_rect :: proc(r:Rect,offset:f32) -> Rect { return {r.x,r.y+offset,r.width,r.height} }

story_dialogue_mouse :: proc() -> (advance,skip:bool) {
	if !rl.IsMouseButtonPressed(.LEFT) { return }
	p,ok:=ui_pointer()
	if !ok { return }
	offset:=story_panel_offset()
	return rl.CheckCollisionPointRec(p,story_shift_rect(STORY_NEXT,offset)),rl.CheckCollisionPointRec(p,story_shift_rect(STORY_SKIP,offset))
}

story_visual_ink :: proc(speaker:narrative.Speaker) -> rl.Color {
	if ui_high_contrast() { return LIGHT }
	switch speaker {
	case .Linh: return LIGHT
	case .Mai: return STORY_MAI_PAPER
	case .Kha: return STORY_KHA_PAPER
	}
	return LIGHT
}

story_speaker_look :: proc(s:narrative.Speaker,at_gate:bool) -> (name,en,vi:string,kind:ui.Story_Identity) {
	switch s {
	case .Linh: return "Linh","At the station","Tại nhà ga",.Linh
	case .Mai: return "Mai","Station intercom","Loa nhà ga",.Radio
	case .Kha:
		if at_gate { return "Kha","At the service gate","Bên cổng kỹ thuật",.Kha }
		return "Kha","Maintenance radio","Bộ đàm kỹ thuật",.Radio
	}
	return "","","",.Radio
}

// Fixed prop, not a physical actor; Mai speaks through this little speaker.
// The cutout grille is visible without a glow or motion.
story_world_receiver :: proc(a:Story_Anchor,s:int) {
	x,y:=a.pos.x,a.pos.y
	c:=story_visual_ink(a.speaker)
	z:=Vec{x,y-48}
	r:=Rect{x-24,y-74,48,45}
	if a.optional { z.y=y-43; r={x-23,y-67,46,44} }
	block(x-7,r.y+r.height,14,y-(r.y+r.height),INK)
	block(x-4,r.y+r.height,8,y-(r.y+r.height),SLATE)
	block(x-12,y-4,24,4,INK)
	rl.DrawRectangleRounded(r,0.16,5,INK)
	rl.DrawRectangleRoundedLinesEx(r,0.16,5,2,c)
	ui.Draw_Story_Identity(.Radio,z,16,c,INK)
	mode:=rl.Color{78,100,104,255} if a.used else c
	block(r.x+6,r.y+r.height-7,6,2,mode)
	if s==0 || a.optional {
		// A worn hanging tally strip, not a second light/device.
		block(x+15,y-29,8,15,SLATE)
		block(x+17,y-22,4,1,alpha(c,110))
	} else if s==2 || s==3 { line(x+9,y-19,x+18,y-2,2,SLATE) }
}

story_world_handwheel :: proc(p:Vec,face:f32) {
	x,y:=p.x+28*face,p.y-42
	c:=story_visual_ink(.Kha)
	block(x-3,p.y-41,6,40,INK)
	block(x-1,p.y-41,2,40,SLATE)
	rl.DrawCircleV({x,y},11,INK)
	rl.DrawRing({x,y},7,10,0,360,25,c)
	line(x-7,y,x+7,y,1.8,c)
	line(x,y-7,x,y+7,1.8,c)
}

story_world_kha :: proc(p:Vec,face:f32,open:bool) {
	x,y:=p.x,p.y
	light:=story_visual_ink(.Kha)
	coat:=STORY_KHA_COAT if !ui_high_contrast() else rl.Color{179,181,176,255}
	head:=Vec{x+2*face,y-56}
	shoulder:=Vec{x+5*face,y-38}
	hip:=Vec{x-3*face,y-23}
	line(x-10,y-2,x+18,y-2,4,INK)
	for side in ([2]f32{-1,1}) {
		knee:=Vec{x+side*8,y-14}
		boot:=Vec{x+side*10,y-4}
		line(hip.x,hip.y,knee.x,knee.y,9,INK)
		line(knee.x,knee.y,boot.x,boot.y,8,INK)
		line(hip.x,hip.y,knee.x,knee.y,5,SLATE)
		line(knee.x,knee.y,boot.x,boot.y,4,light)
		line(boot.x-3,boot.y,boot.x+5*face,boot.y,4,light)
	}
	rl.DrawRectangleRounded({x-13,y-44,27,24},0.34,5,INK)
	rl.DrawRectangleRounded({x-10,y-41,21,18},0.27,5,coat)
	block(x-6,y-36,7,5,INK) // work badge, not Linh's trailing scarf
	block(x-5,y-35,5,2,light)
	elbow:=Vec{x+14*face,y-31}
	hand:=Vec{x+24*face,y-(22 if open else 42)}
	line(shoulder.x,shoulder.y,elbow.x,elbow.y,8,INK)
	line(elbow.x,elbow.y,hand.x,hand.y,8,INK)
	line(shoulder.x,shoulder.y,elbow.x,elbow.y,4,coat)
	line(elbow.x,elbow.y,hand.x,hand.y,4,light)
	rl.DrawCircleV(hand,3.2,light)
	rl.DrawRectangleRounded({head.x-11,head.y-12,22,25},0.43,5,INK)
	rl.DrawRectangleRounded({head.x-8,head.y-6,16,15},0.31,5,light)
	block(head.x-9,head.y-11,18,6,SLATE)
	block(head.x-10,head.y-6,22,3,coat)
	block(head.x+3*face-2,head.y-1,4,2,INK)
}

// Paint within the authoritative door, not a new collision bound. When the
// passage is open only the jambs remain; the lamp and visible gap do the work.
story_world_gate :: proc(r:Rect,open,ended,has_latch:bool) {
	if r.width<1 || r.height<1 { return }
	w:=min(f32(4),r.width/3)
	x,y:=r.x,r.y
	floor:=r.y+r.height
	c:=story_visual_ink(.Kha)
	if !open {
		block(x,y,r.width,r.height,INK)
		for at:=y+12; at+8<floor; at+=17 { line(x+w,at+7,x+r.width-w,at,1.6,alpha(c,153)) }
	}
	block(x,y,w,r.height,c)
	block(x+r.width-w,y,w,r.height,c)
	block(x,y,r.width,min(f32(5),r.height),c)
	lamp:=Vec{x+r.width/2,y-12}
	if open {
		rl.DrawTriangle({lamp.x-6,lamp.y-6},{lamp.x-6,lamp.y+6},{lamp.x+7,lamp.y},c)
		if ended { line(x+w,floor-2,x+r.width-w,floor-2,2,alpha(c,160)) }
	} else {
		rl.DrawRectangleLinesEx({lamp.x-5,lamp.y-5,10,10},2,c)
		if has_latch {
			p:=Vec{x-6,floor-39}
			block(p.x-10,p.y-8,19,16,INK)
			ui.Draw_Mechanism(.Switch,p,8,c)
		}
	}
}

draw_story_world :: proc(g:^Game) {
	if !story_live(g) { return }
	v:=render_view_at(ui_room_scroll(g))
	gate,open:=story_gate(g)
	if gate.width>0 && render_rect_seen(v,{gate.x-7,gate.y-22,gate.width+14,gate.height+22}) {
		story_world_gate(gate,open,story_session.ended,g.stage==4)
	}
	main:=story_primary(g)
	if render_x_seen(v,main.pos.x-47,main.pos.x+47) {
		if main.speaker==.Kha && g.stage==4 {
			face:=f32(1) if gate.x>=main.pos.x else -1
			story_world_handwheel(main.pos,face)
			story_world_kha(main.pos,face,open)
		} else { story_world_receiver(main,g.stage) }
	}
	if extra,ok:=story_optional(g); ok && render_x_seen(v,extra.pos.x-42,extra.pos.x+42) { story_world_receiver(extra,g.stage) }
}

story_caption_wrap :: proc(line:string,large:bool) -> (ui.Story_Paragraph,f32) {
	s:=f32(2.35) if large else 2.18
	layout:=ui.Wrap_Story(line,s,878)
	for _ in 0..<5 {
		if !layout.overflow { break }
		s-=0.11
		layout=ui.Wrap_Story(line,s,878)
	}
	return layout,s
}

story_card_button :: proc(r:Rect,kind:ui.Action_Icon,en,vi,key:string,c:rl.Color) {
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	rw_card(r,LIGHT if hover else c,248)
	if hover { ui_card_focus(r) }
	ui.Draw_Icon(kind,{r.x+24,r.y+23},7.7,LIGHT)
	word:=ui_words(en,vi)
	buf:[108]u8
	text:=fmt.bprintf(buf[:],"%s / %s",key,word)
	ui_copy_fit(text,text,i32(r.x)+44,i32(r.y)+9,18,LIGHT,i32(r.width)-56)
}

story_caption :: proc(g:^Game,ln:narrative.Line,i,n:int) {
	offset:=story_panel_offset()
	dy:=i32(offset)
	r:=story_shift_rect(STORY_CARD_RECT,offset)
	c:=story_visual_ink(ln.speaker)
	rw_card(r,c,250)
	block(r.x+5,r.y+5,r.width-10,r.height-10,STORY_PAPER)
	line(r.x+14,r.y+3,r.x+r.width-14,r.y+3,2,c)
	portrait:=Rect{130,156+offset,112,108}
	rw_card(portrait,c,246)
	name,en,vi,identity:=story_speaker_look(ln.speaker,g.stage==4)
	ui.Draw_Story_Identity(identity,{186,208+offset},42,c,INK)
	ui_copy_fit(name,name,262,151+dy,29,LIGHT,148)
	ui_secondary(en,vi,265,183+offset,394,1.68,c)
	vi_mode:=ui_settings().vietnamese
	title:=narrative.Title(vi_mode)
	chapter:=narrative.Chapter(g.stage,vi_mode)
	ui_copy_fit(title,title,717,149+dy,22,LIGHT,399)
	ui_copy_fit(chapter,chapter,720,181+dy,17,c,331)
	counter:[27]u8
	x:=fmt.bprintf(counter[:],"%d / %d",i,n)
	ui_copy_fit(x,x,1071,184+dy,17,LIGHT,76)
	bodies,s:=story_caption_wrap(ui_words(ln.en,ln.vi),ui_large_hud())
	for j in 0..<bodies.n { ui.Draw(bodies.lines[j],264,219+offset+f32(j*24),s,LIGHT,878) }
	a,b:[26]u8
	story_card_button(story_shift_rect(STORY_NEXT,offset),.Continue,"Next","Tiếp",ui_input_label(.Confirm,a[:]),c)
	story_card_button(story_shift_rect(STORY_SKIP,offset),.Back,"Skip dialogue","Bỏ qua thoại",ui_input_label(.Jump,b[:]),TEAL)
}

story_status_card :: proc(g:^Game) {
	en,vi:="Paused","Tạm dừng"
	a,b:[27]u8
	out:[160]u8
	if story_session.ended {
		en,vi="Shift's over","Hết ca rồi"
		key:=ui_input_label(.Confirm,a[:])
		go:=ui_words("Return to menu","Về menu")
		if story_rehearsal_done(g) {
			en,vi="Chapter rehearsal complete","Đã tập lại chương"
			go=ui_words("Return to log","Về sổ trạm")
		}
		text:=fmt.bprintf(out[:],"%s / %s",key,go)
		rw_card({407,133,466,96},GOLD,251)
		ui_face_center(en,vi,640,149,2.8,LIGHT)
		ui_face_center(text,text,640,193,1.78,LIGHT)
		return
	}
	if g.mode==.Over { en,vi="Try this chapter again","Thử lại chương này" }
	rw_card({368,124,544,96},TEAL,250)
	ui_face_center(en,vi,640,141,2.63,LIGHT)
	main:=ui_input_label(.Pause,a[:]) if g.mode==.Pause else ui_input_label(.Confirm,a[:])
	word:=ui_words("Resume","Tiếp tục") if g.mode==.Pause else ui_words("Retry","Thử lại")
	text:=fmt.bprintf(out[:],"%s / %s    %s / %s",main,word,
		ui_input_label(.Back,b[:]),ui_words("Menu","Về menu"))
	ui_face_center(text,text,640,181,1.76,LIGHT)
}

draw_story_hud :: proc(g:^Game) {
	if !story_live(g) { return }
	if ln,i,n,ok:=story_line(g); ok { story_caption(g,ln,i,n); return }
	if story_session.ended || g.mode==.Pause || g.mode==.Over { story_status_card(g); return }
	if g.mode!=.Play { return }
	a,ok:=story_anchor(g)
	if !ok { return }
	p:=a.pos-Vec{ui_room_scroll(g),0}
	if p.x<25 || p.x>W-25 { return }
	c:=story_visual_ink(a.speaker)
	center:=clamp(p.x,166,W-166)
	x,y:=center-143,max(f32(160),p.y-129)
	r:=Rect{x,y,286,43}
	rw_card(r,c,249)
	key:[24]u8
	rw_key(ui_input_label(.Action,key[:]),x+9,y+8,60,c)
	_,_,_,kind:=story_speaker_look(a.speaker,g.stage==4)
	if a.latch { ui.Draw_Mechanism(.Switch,{x+89,y+21},11,c) }
	else { ui.Draw_Story_Identity(kind,{x+89,y+21},11,c,INK) }
	en,vi:="Use the intercom","Nghe loa nhà ga"
	if a.speaker==.Kha && g.stage==4 { en,vi="Talk to Kha","Nói với Kha" }
	if a.optional { en,vi="Listen in","Nghe thêm" }
	if a.latch { en,vi="Release the latch","Mở chốt cửa" }
	ui_copy_fit(en,vi,i32(x)+108,i32(y)+8,19,LIGHT,166)
	line(center,y+r.height,center,p.y-76,1.5,c)
}
