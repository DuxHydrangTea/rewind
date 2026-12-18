package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

TRIP_HUB_RECT :: Rect{852,537,165,28}
TRIP_PAPER :: rl.Color{15,26,39,255}
TRIP_INSET :: rl.Color{9,20,31,255}
TRIP_SHADE :: rl.Color{47,68,81,255}
TRIP_OFFER :: Rect{474,108,747,245}
TRIP_GO :: Rect{696,305,256,37}
TRIP_NO :: Rect{963,305,239,37}
TRIP_RETURN :: Rect{993,165,211,35}
TRIP_PRACTICE :: Rect{785,111,435,99}
TRIP_TEXT_W :: f32(501)

trip_hub_click :: proc() -> bool { return false } // opt-in is the deliberate shortcut, not a surprise mouse action

draw_trip_hub :: proc(g:^Game) {
	v:=trip_view(g)
	if !v.enabled || g.mode!=.Menu { return }
	r:=TRIP_HUB_RECT
	rw_card(r,TEAL,249)
	ui.Draw_Icon(.Continue,{r.x+14,r.y+14},6,LIGHT)
	ui_secondary("Trip coach on","Tập chỗ vấp: Bật",r.x+26,r.y+7,r.width-28,1.50,LIGHT)
}

draw_trip_help :: proc(g:^Game) {
	v:=trip_view(g)
	if g.mode!=.Pause || !trip_toggle_available(g,false) { return }
	rw_card({897,219,328,63},TEAL,250)
	ui_secondary("Practice What Tripped You","Tập lại đúng chỗ vấp",911,228,300,1.68,LIGHT)
	if v.enabled { ui_secondary("Ctrl+Shift+Y / Turn off","Ctrl+Shift+Y / Tắt",911,252,300,1.48,TEAL if !ui_high_contrast() else LIGHT) }
	else { ui_secondary("Ctrl+Shift+Y / Turn on","Ctrl+Shift+Y / Bật",911,252,300,1.48,LIGHT) }
}

trip_offer_offset :: proc(chapter:Trip_Chapter) -> f32 {
	#partial switch chapter {
	case .Ferry: return 108
	case .Momentum: return 27
	}
	return 0
}

trip_shift_y :: proc(r:Rect,dy:f32) -> Rect { return {r.x,r.y+dy,r.width,r.height} }

trip_offer_hit :: proc(p:Vec,chapter:Trip_Chapter=.Campaign) -> Trip_Action {
	dy:=trip_offer_offset(chapter)
	if rl.CheckCollisionPointRec(p,trip_shift_y(TRIP_GO,dy)) { return .Practice }
	if rl.CheckCollisionPointRec(p,trip_shift_y(TRIP_NO,dy)) { return .Dismiss }
	return .None
}
trip_offer_click :: proc() -> Trip_Action {
	if !rl.IsMouseButtonPressed(.LEFT) { return .None }
	p,ok:=ui_pointer()
	return trip_offer_hit(p,trip_state.lane.chapter) if ok else .None
}
trip_practice_return_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,TRIP_RETURN)
}

trip_copy :: proc(e:Trip_Evidence,vi:bool,buf:[]u8) -> (fact,try_it:string) {
	switch e.kind {
	case .None:
		return "",""
	case .No_Jump:
		fact="Linh rời mép rồi rơi mà không có cú bật nhảy." if vi else "Linh left the edge and fell without a jump."
		if e.late_press {
			fact="Lệnh nhảy đến sau khoảng cho phép bật khi rời mép." if vi else "The jump input arrived after the short jump window at the lip."
		}
		return fact,"Thử bật nhảy trước mép rồi giữ hướng về chỗ đáp." if vi else "Try jumping just before the edge, then steer toward the landing."
	case .Departed_Ferry:
		return "Phà đã rời chỗ đứng cũ. Tua ngược chọn chỗ khác." if vi else "The ferry had left the old footing. Rewind chose another place.",
		       "Thử nhìn mặt phà hiện tại trước khi nhảy, không dựa vào dấu nét đứt." if vi else "Check where the ferry is now before jumping. Dashes mark only the old footing."
	case .Slick_Coast:
		if abs(e.distance)>0.5 {
			fact=fmt.bprintf(buf,"Không có lệnh di chuyển, Linh vẫn trượt %.0f px trước khi rời mép.",abs(e.distance)) if vi else
			     fmt.bprintf(buf,"With no directional input, Linh slid %.0f px before leaving the edge.",abs(e.distance))
		} else { fact="Không có lệnh di chuyển, Linh vẫn trượt trên nền trơn." if vi else "With no directional input, Linh kept sliding on slick ground." }
		return fact,"Thử hãm bằng hướng ngược lại khi còn cách mép." if vi else "Try pressing the opposite direction to brake before the edge."
	case .Beam_Shutter:
		if !e.laser { return "Chưa đủ dữ kiện." if vi else "Not enough evidence.","" }
		return "Linh chạm tia khi tia đang bật." if vi else "Linh touched the beam while it was active.",
		       "Thử quan sát lúc đường qua thật sự trống rồi hãy đi." if vi else "Watch for a clear path before crossing."
	}
	return "",""
}

trip_text_lines :: proc(s:string,x,y,w:f32) {
	l:=ui.Wrap_Two(s,ui_label_scale(1.94 if !ui_large_hud() else 2.04,10.3),w)
	ui.Draw(l.first,x,y,l.scale,LIGHT,w)
	if l.second!="" { ui.Draw(l.second,x,y+23,l.scale,LIGHT,w) }
}

trip_figure :: proc(r:Rect,on_support,has_lip:bool) -> (sole:Vec,lip:Rect) {
	x,y:=r.x,r.y
	if on_support { return {x+r.width*0.51,y+64},{x+13,y+64,r.width-26,16} }
	if has_lip { return {x+r.width*0.75,y+57},{x+12,y+66,r.width*0.54,15} }
	return {x+r.width*0.52,y+64},{}
}

trip_inset :: proc(v:Trip_View,dy:f32) {
	r:=Rect{493,155+dy,181,140}
	block(r.x,r.y,r.width,r.height,TRIP_INSET)
	ink:=LIGHT if ui_high_contrast() else TEAL
	x,y:=r.x,r.y
	switch v.kind {
	case .Departed_Ferry:
		if v.evidence.former_deck.width>0 {
			ui.Draw_Trip_Runner({x+47,y+48},21,LIGHT)
			ui.Draw_Trip_Absent_Deck({x+22,y+59,52,12},LIGHT)
			ui_secondary("Old footing","Chỗ đứng cũ",x+8,y+79,78,1.42,LIGHT)
		}
		if v.evidence.current_deck.width>0 {
			ui.Draw_Trip_Solid({x+98,y+58,69,13},ink,TRIP_SHADE)
			ui_secondary("Ferry now","Phà hiện tại",x+94,y+79,81,1.41,LIGHT)
		}
	case .No_Jump,.Slick_Coast:
		if v.evidence.supported && v.evidence.support.width>0 {
			left,right:=Rect{x+3,y,84,99},Rect{x+95,y,82,99}
			a,edge:=trip_figure(left,true,true)
			b,prior:=trip_figure(right,false,true)
			ui.Draw_Trip_Solid(edge,ink,TRIP_SHADE)
			ui.Draw_Trip_Solid(prior,ink,TRIP_SHADE)
			ui.Draw_Trip_Runner(a,22,LIGHT)
			ui.Draw_Trip_Runner(b,22,LIGHT)
			line(x+84,y+40,x+95,y+40,1.6,LIGHT)
			line(x+91,y+36,x+95,y+40,1.6,LIGHT)
			line(x+95,y+40,x+91,y+44,1.6,LIGHT)
			ui_secondary("On lip","Còn đỡ",x+12,y+88,70,1.42,LIGHT)
			ui_secondary("Off lip","Rời mép",x+99,y+88,76,1.42,LIGHT)
		} else {
			sole,lip:=trip_figure(r,false,v.evidence.support.width>0)
			if lip.width>0 { ui.Draw_Trip_Solid(lip,ink,TRIP_SHADE) }
			ui.Draw_Trip_Runner(sole,25,LIGHT)
			ui_secondary("No support","Không có mặt đỡ",x+12,y+88,157,1.49,LIGHT)
		}
	case .Beam_Shutter:
		ui.Draw_Trip_Runner({x+55,y+76},24,LIGHT)
		if v.evidence.laser {
			line(x+84,y+52,x+158,y+52,3,LIGHT)
			line(x+111,y+43,x+122,y+61,1.7,ink)
			line(x+122,y+43,x+111,y+61,1.7,ink)
			ui_secondary("Live beam","Tia đang bật",x+79,y+85,97,1.45,LIGHT)
		}
	case .None: break
	}
	line(x+9,y+110,x+r.width-9,y+110,1,TRIP_SHADE)
	if v.kind==.Departed_Ferry {
		ui_secondary("Dashes: not solid","Nét đứt: không đỡ",x+11,y+119,158,1.45,LIGHT)
	} else { ui_secondary("Diagram only","Chỉ là sơ đồ",x+11,y+119,158,1.45,LIGHT) }
}

trip_button :: proc(r:Rect,icon:ui.Action_Icon,en,vi:string,binding:UI_Action) {
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else TEAL
	rw_card(r,c,255)
	if hover { ui_card_focus(r) }
	ui.Draw_Icon(icon,{r.x+16,r.y+r.height/2},7,LIGHT)
	key:[25]u8
	msg:[125]u8
	label:=fmt.bprintf(msg[:],"%s / %s",ui_input_label(binding,key[:]),ui_words(en,vi))
	ui_secondary(label,label,r.x+30,r.y+(r.height-13)*0.5,r.width-37,1.55,LIGHT)
}

draw_trip_offer :: proc(g:^Game) {
	v:=trip_view(g)
	if !v.active || v.practicing || v.kind==.None { return }
	dy:=trip_offer_offset(trip_state.lane.chapter)
	r:=trip_shift_y(TRIP_OFFER,dy)
	rw_card(r,TEAL,255)
	block(r.x+4,r.y+4,r.width-8,r.height-8,TRIP_PAPER)
	ui_copy_fit("Practice What Tripped You","Tập lại đúng chỗ vấp",493,119+i32(dy),24,LIGHT,497)
	trip_inset(v,dy)
	ui_secondary("What happened","Chuyện gì xảy ra",690,160+dy,TRIP_TEXT_W,1.70,TEAL if !ui_high_contrast() else LIGHT)
	buf:[180]u8
	e:=v.evidence
	e.kind=v.kind
	a,b:=trip_copy(e,ui_settings().vietnamese,buf[:])
	trip_text_lines(a,690,183+dy,TRIP_TEXT_W)
	ui_secondary("What to try","Thử lại thế nào",690,231+dy,TRIP_TEXT_W,1.70,TEAL if !ui_high_contrast() else LIGHT)
	trip_text_lines(b,690,254+dy,TRIP_TEXT_W)
	if v.can_practice {
		if v.drill==.Turn { ui_secondary("Turn practice","Tập đổi hướng",493,317+dy,186,1.47,LIGHT) }
		else if v.drill==.Ferry { ui_secondary("Ferry practice","Tập canh nhịp phà",493,317+dy,186,1.47,LIGHT) }
		trip_button(trip_shift_y(TRIP_GO,dy),.Continue,"Start practice","Vào luyện tập",.Practice)
	} else { ui_secondary("Tip only","Chỉ có gợi ý",707,317+dy,239,1.54,LIGHT) }
	trip_button(trip_shift_y(TRIP_NO,dy),.Back,"Dismiss","Bỏ qua",.Back)
}

draw_trip_practice :: proc(g:^Game) {
	v:=trip_view(g)
	if !v.practicing { return }
	r:=TRIP_PRACTICE
	rw_card(r,TEAL,250)
	ui_copy_fit("Practice copy","Bản luyện tập",800,122,21,LIGHT,387)
	ui_secondary("Run unchanged","Lượt chính không đổi",800,172,192,1.44,TEAL if !ui_high_contrast() else LIGHT)
	trip_button(TRIP_RETURN,.Back,"Return to run","Về lượt chính",.Back)
}
