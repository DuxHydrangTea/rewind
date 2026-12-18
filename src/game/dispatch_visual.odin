package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

DISPATCH_PAPER :: rl.Color{17,27,40,255}
DISPATCH_STEEL :: rl.Color{29,46,59,255}
DISPATCH_RIB :: rl.Color{53,72,81,255}
DISPATCH_CABIN :: rl.Color{126,163,173,255}
DISPATCH_STATUS :: Rect{690,70,535,131}

// No support is inferred from the visual hull, the target marker, or a
// departed ferry. This checks the currently colliding deck rectangle.
dispatch_supported :: proc(p:Player,r:Rect,tile:int) -> bool {
	return tile>=0 && p.ground==tile && abs(p.body.y+p.body.height-r.y)<0.75 &&
		p.body.x+p.body.width>r.x && p.body.x<r.x+r.width
}

dispatch_riding :: proc(g:^Game) -> bool {
	i:=g.ferry.layout.tile
	if g.ferry_id<=0 || i<0 || i>=g.level.count || g.mode==.Rewinding { return false }
	return dispatch_supported(g.hero,g.level.tiles[i].box,i)
}

dispatch_dock_letter :: proc(id:int) -> string {
	docks:=[3]string{"A","B","C"}
	return docks[id-1] if id>=1 && id<=len(docks) else ""
}

// The large iron change tower and cables remain behind ordinary cliff tops.
// The cable path is not solid and deliberately stays much darker than a deck.
draw_dispatch_backdrop :: proc(g:^Game) {
	s:=&g.ferry
	layout:=&s.layout
	if g.ferry_id<=0 || g.mode==.Ferry_Menu || g.mode==.Menu || layout.count<2 ||
	   layout.tile<0 || layout.tile>=g.level.count { return }
	vw:=render_view_at(ui_room_scroll(g))
	r:=g.level.tiles[layout.tile].box
	x1,x2:=layout.docks[0],layout.docks[layout.count-1]+r.width
	x:=x1+(x2-x1)*0.58
	rl.DrawRectangleGradientV(i32(vw.left)-3,62,W+8,638,rl.Color{17,27,40,224},rl.Color{27,37,44,247})
	// Gantry silhouette: two straight pillars, crossed braces, hanging weight.
	for a in ([2]f32{x-87,x+87}) {
		block(a-14,135,28,582,DISPATCH_STEEL)
		block(a+8,135,3,582,alpha(DISPATCH_RIB,180))
		block(a-24,124,48,15,DISPATCH_STEEL)
		block(a-29,426,58,11,DISPATCH_STEEL)
	}
	block(x-124,109,248,35,DISPATCH_STEEL)
	block(x-98,116,196,4,alpha(DISPATCH_RIB,138))
	line(x-87,168,x+87,359,9,DISPATCH_STEEL)
	line(x+87,168,x-87,359,9,DISPATCH_STEEL)
	line(x-87,359,x+87,495,8,DISPATCH_STEEL)
	line(x+87,359,x-87,495,8,DISPATCH_STEEL)
	for d in ([2]f32{-1,1}) {
		p:=Vec{x+d*56,197}
		rl.DrawCircleV(p,31,DISPATCH_STEEL)
		rl.DrawRing(p,23,26,0,360,24,alpha(DISPATCH_RIB,156))
		line(p.x,p.y+23,p.x,405,3,alpha(DISPATCH_RIB,165))
		block(p.x-9,393,18,49,DISPATCH_STEEL)
		block(p.x-9,396,18,4,alpha(DISPATCH_RIB,172))
	}
	rail:=r.y+r.height+45
	line(x1,rail,x2,rail,4,DISPATCH_RIB)
	line(x1,rail+12,x2,rail+12,3,DISPATCH_STEEL)
	for a:=x1; a<=x2; a+=39 {
		if render_x_seen(vw,a-5,a+8) { line(a,rail-3,a+7,rail+12,2,DISPATCH_RIB) }
	}
	for i in 0..<layout.count {
		cx:=layout.docks[i]+r.width/2
		if !render_x_seen(vw,cx-32,cx+32) { continue }
		block(cx-6,r.y-162,12,70,DISPATCH_STEEL)
		p:=Vec{cx,r.y-102}
		back:=Rect{cx-19,p.y-18,38,36}
		rl.DrawRectangleRounded(back,0.22,4,DISPATCH_PAPER)
		rl.DrawRectangleRoundedLinesEx(back,0.22,4,2,DISPATCH_RIB)
		ink:=LIGHT if ui_high_contrast() else (GOLD if s.target==i+1 && s.current!=i+1 else DISPATCH_CABIN)
		ui.Draw_Dispatch_Dock(i,p,8,ink)
		if s.current==i+1 { block(p.x-9,p.y+13,18,2,LIGHT) }
		else if s.target==i+1 { block(p.x-7,p.y+13,14,2,ink); block(p.x-2,p.y+10,4,5,ink) }
	}
}

draw_dispatch_ferry :: proc(g:^Game) {
	i:=g.ferry.layout.tile
	if g.ferry_id<=0 || i<0 || i>=g.level.count || g.mode==.Ferry_Menu || g.mode==.Menu { return }
	r:=g.level.tiles[i].box
	if !render_x_seen(render_view_at(ui_room_scroll(g)),r.x,r.x+r.width) { return }
	// The renderer is shared by both native and reduced passes, not a proxy
	// outline that could claim some other place is safe to stand on.
	ui.Draw_Dispatch_Ferry(r,DISPATCH_PAPER,DISPATCH_STEEL,LIGHT if ui_high_contrast() else DISPATCH_CABIN,LIGHT)
}

draw_dispatch_pads :: proc(g:^Game) {
	if g.ferry_id<=0 || g.ferry_mode!=.Solo || g.mode==.Ferry_Menu { return }
	for pad in g.ferry.layout.pads[:g.ferry.layout.pad_count] {
		y:=g.level.tiles[pad.tile].box.y
		block(pad.left,y+4,pad.right-pad.left,17,DISPATCH_PAPER)
		line(pad.left,y+6,pad.left+6,y+6,2,LIGHT)
		line(pad.right-6,y+6,pad.right,y+6,2,LIGHT)
		ui.Draw_Dispatch_Dock(int(pad.dock)-1,{(pad.left+pad.right)/2,y+12},6,LIGHT)
	}
}

// Only room 801 uses this existing visual language for a closed teaching gate.
// The engine owns both the world rectangle and the passenger-arrival decision.
draw_dispatch_interlock :: proc(g:^Game) {
	if g.ferry_id!=FERRY_FIRST || g.mode==.Ferry_Menu || g.mode==.Menu { return }
	r:=g.ferry.layout.exit_gate
	if r.width<10 || r.height<10 || !render_x_seen(render_view_at(ui_room_scroll(g)),r.x,r.x+r.width) { return }
	front:=LIGHT if ui_high_contrast() else DISPATCH_CABIN
	jamb:=max(f32(2),min(f32(4),r.width*0.13))
	x,y,w,h:=r.x,r.y,r.width,r.height
	if !g.ferry.ride_approved {
		block(x,y,w,h,DISPATCH_PAPER)
		for at:=y+8; at+8<y+h; at+=18 {
			line(x+jamb,at,x+w-jamb,at+8,2.4,front)
		}
	}
	block(x,y,jamb,h,front)
	block(x+w-jamb,y,jamb,h,front)
	lamp:=Vec{x+w/2,y+h-88}
	block(lamp.x-13,lamp.y-13,26,26,DISPATCH_PAPER)
	ui.Draw_Dispatch_Signal(.Settled if g.ferry.ride_approved else .Conflict,lamp,8,0,LIGHT)
}

dispatch_motion_state :: proc(s:^Ferry_State) -> (sig:ui.Dispatch_Signal,dir:i32,en,vi:string) {
	if s.blocked { return .Conflict,0,"Blocked","Vướng lối" }
	if abs(s.speed)>0.02 { return .Moving,1 if s.speed>0 else -1,"Moving","Đang chạy" }
	if s.current>0 && s.arrivals==0 { return .Parked,0,"Parked","Đỗ chờ" }
	if s.current>0 { return .Settled,0,"Docked","Đã cập bến" }
	return .Parked,0,"Waiting","Đang chờ"
}

dispatch_status_row :: proc(y:f32,a,b:string,dock:int,target:bool) {
	r:=DISPATCH_STATUS
	ui_secondary(a,b,r.x+17,y,122,1.51,TEAL if !ui_high_contrast() else LIGHT)
	if dock<=0 {
		ui_secondary("Between docks","Giữa hai bến",r.x+146,y,138,1.52,LIGHT)
		return
	}
	c:=GOLD if target && !ui_high_contrast() else LIGHT
	ui.Draw_Dispatch_Dock(dock-1,{r.x+157,y+9},7,c)
	s:=dispatch_dock_letter(dock)
	ui_secondary(s,s,r.x+176,y,99,1.61,c)
}

// Compact operational readback, with an explicit distinction between the
// last fully settled position and the requested destination while travelling.
draw_dispatch_hud :: proc(g:^Game) {
	if g.ferry_id<=0 || g.mode!=.Play { return }
	r:=DISPATCH_STATUS
	rw_card(r,TEAL,250)
	s:=&g.ferry
	x:=r.x+17
	line(r.x+286,r.y+17,r.x+286,r.y+111,1,SLATE)
	dispatch_status_row(r.y+12,"Current dock","Bến hiện tại",s.current,false)
	dispatch_status_row(r.y+40,"Target dock","Bến đích",s.target,true)
	sig,dir,en,vi:=dispatch_motion_state(s)
	ui.Draw_Dispatch_Signal(sig,{x+8,r.y+94},8,dir,LIGHT)
	ui_secondary(en,vi,x+25,r.y+85,244,1.69,LIGHT)
	if g.ferry_id==FERRY_FIRST {
		if g.ferry.ride_approved { ui_secondary("Exit open","Lối ra đã mở",x,r.y+109,265,1.46,LIGHT) }
		else { ui_secondary("Ride A to B to open the exit","Đi phà từ A đến B để mở lối",x,r.y+109,265,1.46,LIGHT) }
	}
	draw_dispatch_roles(g,{r.x+300,r.y+11,r.width-311,r.height-18})
}

dispatch_key_list :: proc(out:[]u8,count:int) -> string {
	if count>=3 { return fmt.bprintf(out,"1 / 2 / 3") }
	return fmt.bprintf(out,"1 / 2")
}

draw_dispatch_roles :: proc(g:^Game,r:Rect) {
	buf:[94]u8
	key:[24]u8
	if g.ferry_mode==.Solo {
		ui_secondary("SOLO / RUNNER","MỘT NGƯỜI / NGƯỜI CHẠY",r.x+2,r.y+1,r.width-3,1.63,LIGHT)
		to:=ferry_solo_target(g)
		if to>0 {
			ui.Draw_Dispatch_Dock(to-1,{r.x+11,r.y+41},7,LIGHT)
			l:=dispatch_dock_letter(to)
			text:=fmt.bprintf(buf[:],"%s / %s %s",ui_input_label(.Action,key[:]),ui_words("Call dock","Gọi bến"),l)
			if to==g.ferry.target {
				if to==g.ferry.current { text=fmt.bprintf(buf[:],"%s %s",ui_words("At dock","Đang ở bến"),l) }
				else { text=fmt.bprintf(buf[:],"%s %s",ui_words("Already called","Đã gọi bến"),l) }
			}
			ui_secondary(text,text,r.x+25,r.y+32,r.width-26,1.61,LIGHT)
		} else if dispatch_riding(g) {
			if g.ferry.current==0 || g.ferry.blocked { ui_secondary("Wait for docking","Chờ phà cập bến",r.x+2,r.y+32,r.width-3,1.56,TEAL) }
			else { ui_secondary("Stand at deck center","Đứng giữa mặt phà",r.x+2,r.y+32,r.width-3,1.56,TEAL) }
		} else { ui_secondary("No call in reach","Ngoài tầm gọi",r.x+2,r.y+32,r.width-3,1.56,TEAL) }
		return
	}
	ui_secondary("DUO / RUNNER","HAI NGƯỜI / NGƯỜI CHẠY",r.x+2,r.y+1,r.width-3,1.63,LIGHT)
	ui_secondary("Dispatcher","Người điều độ",r.x+2,r.y+30,r.width-3,1.53,LIGHT)
	keys:=dispatch_key_list(key[:],g.ferry.layout.count)
	ui_secondary(keys,keys,r.x+2,r.y+53,r.width-3,1.55,GOLD if !ui_high_contrast() else LIGHT)
	if !ferry_operator_ready(g) {
		ui.Draw_Icon(.Warning,{r.x+9,r.y+88},6,LIGHT)
		msg:=dispatch_conflict_text(buf[:])
		if msg=="" { msg=ui_words("Refocus window","Lấy lại tiêu điểm") if !rl.IsWindowFocused() else ui_words("Release dispatcher keys","Nhả phím điều phà") }
		ui_secondary(msg,msg,r.x+23,r.y+81,r.width-24,1.45,LIGHT)
	}
}

draw_dispatch_runner_controls :: proc() {
	a,b,c,d:[24]u8
	buf:[160]u8
	text:=fmt.bprintf(buf[:],"%s / %s: %s   |   %s: %s   |   %s: %s",
		ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),ui_words("Move","Đi"),
		ui_input_label(.Jump,c[:]),ui_words("Jump","Nhảy"),ui_input_label(.Pause,d[:]),ui_words("Pause","Tạm dừng"))
	rw_card({231,680,818,32},TEAL,232)
	ui_copy_fit(text,text,249,682,18,LIGHT,774)
}
