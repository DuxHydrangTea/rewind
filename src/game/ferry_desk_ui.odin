package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

FERRY_DESK_LINK :: Rect{85,630,366,55}
FERRY_DESK_CLEAR :: Rect{746,640,210,48}
FERRY_DESK_BACK :: Rect{973,640,228,48}
FERRY_DESK_PAPER :: rl.Color{12,20,30,255}
FERRY_DESK_EN :: "Two-role Input Test"
FERRY_DESK_VI :: "Bàn thử hai vai"

ferry_desk_link_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,FERRY_DESK_LINK)
}

ferry_desk_at :: proc(p:Vec) -> Ferry_Desk_Action {
	if rl.CheckCollisionPointRec(p,FERRY_DESK_BACK) { return .Back }
	if rl.CheckCollisionPointRec(p,FERRY_DESK_CLEAR) { return .Clear }
	return .None
}

ferry_desk_click :: proc() -> Ferry_Desk_Action {
	if !rl.IsMouseButtonPressed(.LEFT) { return .None }
	p,ok:=ui_pointer()
	return ferry_desk_at(p) if ok else .None
}

ferry_desk_role :: proc(p:Vec,dispatcher:bool,c:rl.Color) {
	if dispatcher {
		// Dispatcher has a squared radio with a diagonal antenna and dial.
		rl.DrawRectangleLinesEx({p.x-12,p.y-7,24,18},2.3,c)
		line(p.x+4,p.y-8,p.x+10,p.y-16,2.2,c)
		line(p.x-8,p.y-1,p.x-1,p.y-1,2,c)
		line(p.x-8,p.y+4,p.x-1,p.y+4,2,c)
		rl.DrawCircleV({p.x+5,p.y+2},3.2,c)
		return
	}
	// Runner uses a circular head and two feet, distinct even without hue.
	rl.DrawCircleV({p.x,p.y-8},4.5,c)
	line(p.x,p.y-4,p.x,p.y+4,3,c)
	line(p.x-8,p.y,p.x+8,p.y,2.2,c)
	line(p.x,p.y+4,p.x-6,p.y+11,2.3,c)
	line(p.x,p.y+4,p.x+6,p.y+11,2.3,c)
}

draw_ferry_desk_link :: proc(g:^Game) {
	if ferry_menu_mode(g)!=.Duo { return }
	r:=FERRY_DESK_LINK
	p,ok:=ui_pointer()
	hot:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hot || ui_high_contrast() else TEAL
	rw_card(r,c,250)
	if hot { ui_card_focus(r) }
	ferry_desk_role({r.x+25,r.y+28},true,c)
	ui_secondary(FERRY_DESK_EN,FERRY_DESK_VI,r.x+45,r.y+8,307,1.9,LIGHT)
	ui_secondary("F8 / Test both sets of keys","F8 / Thử hai nhóm phím",r.x+45,r.y+31,307,1.58,c)
}

ferry_desk_key :: proc(k:rl.KeyboardKey,out:[]u8) -> string {
	if int(k)>=int(rl.KeyboardKey.ZERO) && int(k)<=int(rl.KeyboardKey.NINE) {
		out[0]=u8(k); return string(out[:1])
	}
	return ui_key_name(k,out)
}

ferry_desk_runner_key :: proc(s:^UI_Bindings,a:UI_Action,out:[]u8) -> string {
	k,b:[24]u8
	main:=ferry_desk_key(s.keys[a],k[:])
	alias:=ui_alias_key(a)
	if s.aliases && alias!=.KEY_NULL && alias!=s.keys[a] {
		return fmt.bprintf(out,"%s / %s",main,ferry_desk_key(alias,b[:]))
	}
	return fmt.bprintf(out,"%s",main)
}

ferry_desk_axis_words :: proc(axis:int) -> (string,string) {
	if axis<0 { return "Net: left","Hướng gộp: trái" }
	if axis>0 { return "Net: right","Hướng gộp: phải" }
	return "Net: neutral","Hướng gộp: đứng yên"
}

ferry_desk_preview :: proc(axis:int,reduced:bool) -> (Player,bool) {
	// The sample only reads the merged axis. A dispatcher input, jump, or
	// stale previous facing cannot induce a move pose or redraw as motion.
	p:=Player{body={489,287,28,44},ground=0,face=1}
	if axis==0 { return p,false }
	p.face=-1 if axis<0 else 1
	if !reduced { p.stride=1.05 }
	return p,true
}

ferry_desk_runner :: proc(v:Ferry_Desk_View,accent:rl.Color) {
	x:=f32(95)
	ferry_desk_role({111,165},false,LIGHT)
	ui_secondary("P1 / Runner","P1 / Người chạy",x+37,153,441,2.19,LIGHT)
	s:=ui_settings()
	a,b,c,d:[34]u8
	left,right:=ferry_desk_runner_key(s,.Left,a[:]),ferry_desk_runner_key(s,.Right,b[:])
	jump,action:=ferry_desk_runner_key(s,.Jump,c[:]),ferry_desk_runner_key(s,.Action,d[:])
	ui_secondary("Left","Trái",x,194,128,1.72,LIGHT)
	ui_secondary("Right","Phải",x,225,128,1.72,LIGHT)
	ui_secondary("Jump held","Giữ nhảy",x,256,130,1.72,LIGHT)
	ui_secondary("Interact press","Bấm tương tác",x,287,155,1.72,LIGHT)
	ui_secondary(left,left,264,194,165,1.76,LIGHT)
	ui_secondary(right,right,264,225,165,1.76,LIGHT)
	ui_secondary(jump,jump,264,256,165,1.76,accent if v.sample.jump else LIGHT)
	ui_secondary(action,action,264,287,165,1.76,accent if v.sample.interact else LIGHT)
	if v.sample.jump { rl.DrawCircleV({434,267},3,LIGHT) }
	if v.sample.interact { rl.DrawCircleV({434,298},3,LIGHT) }
	en,vi:=ferry_desk_axis_words(v.sample.axis)
	ui_secondary(en,vi,417,199,174,1.54,LIGHT)
	if v.sample.axis!=0 { ui.Draw_Momentum_Direction({503,250},19,i32(v.sample.axis),LIGHT) }
	else { rl.DrawRing({503,250},3,5,0,360,20,LIGHT) }
	line(459,333,549,333,2.3,accent)
	p,moving:=ferry_desk_preview(v.sample.axis,ui_reduce_motion())
	draw_hero_avatar(p,0,moving,false)
}

ferry_desk_dispatcher :: proc(v:Ferry_Desk_View,accent:rl.Color) {
	ferry_desk_role({678,165},true,LIGHT)
	ui_secondary("P2 / Dispatcher","P2 / Người điều độ",714,153,446,2.19,LIGHT)
	ui_secondary("Top-row digits; recessed mark = held","Phím số hàng trên; gạch dưới = đang giữ",658,198,521,1.79,LIGHT)
	docks:=clamp(v.docks,0,len(v.sample.held))
	for i in 0..<docks {
		x:=f32(662+i*174)
		r:=Rect{x,229,152,68}
		rw_card(r,accent,252)
		ui.Draw_Dispatch_Dock(i,{x+30,257},10,LIGHT)
		buf:[30]u8
		s:=fmt.bprintf(buf[:],"%d / %s",i+1,dispatch_dock_letter(i+1))
		ui_secondary(s,s,x+56,246,85,1.85,LIGHT)
		if v.sample.held[i] { block(x+22,285,108,4,LIGHT) }
	}
	if v.sample.last>0 && int(v.sample.last)<=docks {
		i:=int(v.sample.last)
		ui.Draw_Dispatch_Dock(i-1,{670,335},8,LIGHT)
		buf:[73]u8
		s:=fmt.bprintf(buf[:],"%s: %d / %s",ui_words("Last accepted","Lần nhận gần nhất"),i,dispatch_dock_letter(i))
		ui_secondary(s,s,690,326,481,1.79,LIGHT)
	} else { ui_secondary("Last accepted: none yet","Lần nhận gần nhất: chưa có",659,326,507,1.79,LIGHT) }
}

ferry_desk_verdict :: proc(p:Vec,done:bool) {
	if done {
		line(p.x-9,p.y-1,p.x-3,p.y+6,3,LIGHT)
		line(p.x-3,p.y+6,p.x+10,p.y-7,3,LIGHT)
	} else { rl.DrawRing(p,6.5,9,0,360,22,LIGHT) }
}

ferry_desk_expected :: proc(i:int,docks:int,en:bool) -> (runner:string,number:int) {
	switch i {
	case 0: return ("Hold right" if en else "Giữ hướng phải"),1
	case 1: return ("Hold left" if en else "Giữ hướng trái"),2
	case: return ("Hold right + jump" if en else "Giữ phải + nhảy"),clamp(docks,2,3)
	}
}

ferry_desk_rows :: proc(v:Ferry_Desk_View,accent:rl.Color) {
	ui_secondary("Hold P1, then press P2 once.","Giữ thao tác P1, rồi bấm phím P2 một lần.",86,394,557,1.96,LIGHT)
	ui_secondary("Pending means not observed here.","Chưa thấy chỉ có nghĩa là chưa ghi nhận ở đây.",668,396,528,1.69,accent)
	for i in 0..<len(v.sample.observed) {
		y:=f32(447+i*55)
		rw_card({76,y,1125,46},accent,252)
		number(i+1,91,y+11,1.8,LIGHT)
		runner,n:=ferry_desk_expected(i,v.docks,!ui_settings().vietnamese)
		ui_secondary(runner,runner,148,y+12,444,1.86,LIGHT)
		ui.Draw_Dispatch_Dock(n-1,{643,y+22},8,LIGHT)
		buf:[74]u8
		s:=fmt.bprintf(buf[:],"%s %d / %s",ui_words("Fresh press","Bấm mới"),n,dispatch_dock_letter(n))
		ui_secondary(s,s,663,y+12,250,1.82,LIGHT)
		ferry_desk_verdict({965,y+23},v.sample.observed[i])
		if v.sample.observed[i] { ui_secondary("Observed","Đã thấy",986,y+12,195,1.82,LIGHT) }
		else { ui_secondary("Not seen yet","Chưa thấy",986,y+12,195,1.82,LIGHT) }
	}
}

draw_ferry_desk :: proc(g:^Game) {
	v:=ferry_desk_view(g)
	if !v.open { return }
	block(0,0,W,H,FERRY_DESK_PAPER)
	accent:=LIGHT if ui_high_contrast() else TEAL
	// Restrained bench frame belongs to this panel, not to game scenery.
	line(77,119,1200,119,2,accent)
	for x in ([4]f32{80,97,1179,1196}) { rl.DrawCircleV({x,120},2,LIGHT) }
	ui_label(FERRY_DESK_EN,FERRY_DESK_VI,79,52,4.7,LIGHT)
	inner:[92]u8
	sub:=fmt.bprintf(inner[:],"%s %d  |  %s",ui_words("Room","Phòng"),v.room,ui_words("Keyboard only / No saves","Chỉ thử bàn phím / Không lưu"))
	ui_secondary(sub,sub,82,100,670,1.62,accent)
	rw_card({76,136,529,234},accent,252)
	rw_card({638,136,563,234},accent,252)
	ferry_desk_runner(v,accent)
	ferry_desk_dispatcher(v,accent)
	ferry_desk_rows(v,accent)
	if v.conflict {
		conflict:[105]u8
		key,action,_:=ferry_key_conflict(ui_settings())
		k:[24]u8
		actions,actions_vi:=UI_ACTIONS,UI_ACTIONS_VI
		msg:=fmt.bprintf(conflict[:],"%s / %s %s",ferry_desk_key(key,k[:]),
			ui_words("conflicts with","trùng với"),ui_words(actions[action],actions_vi[action]))
		ui.Draw_Icon(.Warning,{90,650},8,LIGHT)
		ui_secondary(msg,msg,109,640,612,1.8,LIGHT)
		ui_secondary("Back, then F1 to change the runner key.","Quay lại, dùng F1 để đổi phím người chạy.",109,664,615,1.65,accent)
	} else if v.rearm {
		ui_secondary("Release keys, then click Re-arm.","Nhả phím rồi bấm Bật lại.",78,649,640,1.79,LIGHT)
	} else if !v.sample.armed {
		ui_secondary("Focus the window and release all controls.","Đưa cửa sổ lên trước và nhả các nút.",78,649,640,1.79,LIGHT)
	} else {
		ui_secondary("Only inputs seen by the game are shown.","Chỉ hiện thao tác trò chơi đã nhận.",78,650,641,1.79,LIGHT)
	}
	p,ok:=ui_pointer()
	for r in ([2]Rect{FERRY_DESK_CLEAR,FERRY_DESK_BACK}) {
		hover:=ok && rl.CheckCollisionPointRec(p,r)
		rw_card(r,LIGHT if hover else accent,252)
		if hover { ui_card_focus(r) }
	}
	rl.DrawRing({769,663},7,9,25,339,23,LIGHT)
	line(777,660,777,652,2,LIGHT)
	if v.rearm && !v.conflict { ui_secondary("Re-arm","Bật lại",789,651,150,1.73,LIGHT) }
	else { ui_secondary("Clear results","Xóa kết quả",789,651,150,1.73,LIGHT) }
	ui.Draw_Icon(.Back,{994,663},8,LIGHT)
	k:[24]u8
	nav:[82]u8
	back:=fmt.bprintf(nav[:],"%s / F8",ferry_desk_key(ui_settings().keys[.Back],k[:]))
	ui_secondary(back,back,1011,648,177,1.53,LIGHT)
	ui_secondary("Back","Quay lại",1011,670,177,1.5,accent)
}
