package game

import "core:fmt"
import "core:math"
import ui "../ui"
import rl "vendor:raylib"

TRACE_GLASS_EDGE :: rl.Color{48,83,99,255}
TRACE_GLASS_BEAM :: rl.Color{33,61,77,255}
TRACE_GLASS_SHADOW :: rl.Color{19,37,55,255}
TRACE_VIOLET :: rl.Color{213,222,250,255}

trace_room_visible :: proc(g:^Game) -> bool {
	return g.trace_id>0 && g.trace.layout.zone_count>0
}
trace_art_ink :: proc() -> rl.Color { return LIGHT if ui_high_contrast() else TRACE_VIOLET }

// An original corridor of fixed bevels/set-back windows, not a reflection of
// the character or a second moving actor. Deep vertical ribs show depth while
// the actual support surfaces in front retain the brightest horizontal edge.
draw_trace_backdrop :: proc(g:^Game) {
	if !trace_room_visible(g) { return }
	scroll:=ui_room_scroll(g)
	lo:=max(0,int(math.floor(scroll/232))-1)
	hi:=min(int(math.ceil(g.level.width/232))+1,int(math.ceil((scroll+W)/232))+1)
	for i in lo..<hi {
		x:=f32(i*232)+12
		top:=f32(148+18*(i%2))
		xr:=x+199
		block(x+9,top+15,184,359,alpha(TRACE_GLASS_SHADOW,227))
		block(x+23,top+31,154,324,alpha(TRACE_GLASS_BEAM,102))
		line(x+6,top+58,x+58,top+4,5,TRACE_GLASS_EDGE)
		line(x+58,top+4,xr-48,top+4,5,TRACE_GLASS_EDGE)
		line(xr-48,top+4,xr,top+52,5,TRACE_GLASS_EDGE)
		line(x+6,top+54,x+6,top+388,5,TRACE_GLASS_EDGE)
		line(xr,top+50,xr,top+390,6,TRACE_GLASS_BEAM)
		line(x+28,top+315,x+168,top+112,7,alpha(TRACE_GLASS_EDGE,112))
		line(x+55,top+337,x+175,top+163,2.5,alpha(TRACE_GLASS_EDGE,140))
		line(x+101,top+37,x+101,top+342,2,alpha(TRACE_GLASS_EDGE,153))
		block(x+202,top+36,14,352,TRACE_GLASS_SHADOW)
		for b in 0..<4 { block(x+205,top+57+f32(b*71),5,12,TRACE_GLASS_EDGE) }
	}
}

Trace_Gate_Visual :: enum {Closed,Timed,Held,Latched}
trace_gate_visual :: proc(g:^Game,i:int) -> (Trace_Gate_Visual,int) {
	if i<0 || i>=g.trace.layout.gate_count || !g.trace.open[i] { return .Closed,0 }
	if g.trace.latched[i] { return .Latched,0 }
	if g.trace.held[i] { return .Held,0 }
	return .Timed,max(0,g.trace.until[i]-g.ticks)
}
trace_tenths :: proc(ticks:int) -> int { return (max(0,ticks)+11)/12 }

trace_gate_copy :: proc(state:Trace_Gate_Visual,ticks:int,buf:[]u8) -> string {
	switch state {
	case .Closed: return ui_words("Gate closed","Cửa đóng")
	case .Held: return ui_words("Keeping passage clear","Chờ lối trống")
	case .Latched: return ui_words("Gate stays open","Cửa giữ mở")
	case .Timed:
		ds:=trace_tenths(ticks)
		if ui_words("en","vi")=="vi" { return fmt.bprintf(buf,"Mở %d,%d s",ds/10,ds%10) }
		return fmt.bprintf(buf,"Open %d.%d s",ds/10,ds%10)
	}
	return ""
}

trace_gate_draw :: proc(g:^Game,i:int) {
	gate:=g.trace.layout.gates[i]
	r:=gate.box
	st,_:=trace_gate_visual(g,i)
	c:=trace_art_ink()
	if st==.Closed {
		// Dense darker panel only when actually solid. No horizontal floor
		// sticks out beyond the exact hit box.
		block(r.x,r.y,r.width,r.height,TRACE_GLASS_SHADOW)
		block(r.x+1,r.y,2.6,r.height,c)
		block(r.x+r.width-3,r.y,2.6,r.height,c)
		for y:=r.y+13; y+6<r.y+r.height; y+=18 {
			line(r.x+3,y+7,r.x+r.width-3,y,1.65,c)
		}
	} else {
		// Discontinuous jambs read as empty. They remain in place under Pause,
		// muted audio, no-flashes, and reduced motion.
		for y:=r.y; y<r.y+r.height; y+=19 {
			block(r.x,y,2,min(f32(8),r.y+r.height-y),c)
			block(r.x+r.width-2,y,2,min(f32(8),r.y+r.height-y),c)
		}
	}
}

trace_gate_caption :: proc(g:^Game,i:int) {
	a:=g.trace.layout.gates[i]
	r:=a.box
	st,left:=trace_gate_visual(g,i)
	c:=trace_art_ink()
	if st==.Closed {
		p:=Vec{r.x+r.width/2,max(f32(170),r.y-15)}
		rl.DrawCircleV(p,12,INK)
		ui.Draw_Trace_Channel(a.channel,p,8.5,c)
		return
	}
	label:[62]u8
	word:=trace_gate_copy(st,left,label[:])
	w:=max(f32(125),ui_face_measure(word,1.37)+44)
	x,y:=r.x+r.width/2-w/2,max(f32(171),r.y-40)
	rw_card({x,y,w,31},c,248)
	ui.Draw_Trace_Channel(a.channel,{x+17,y+15},7.7,c,true)
	ui_secondary(word,word,x+33,y+8,w-39,1.39,LIGHT)
}

trace_link_center :: proc(r:Rect) -> Vec { return {r.x+r.width/2,r.y+r.height/2} }

// Sensors aren't platforms. A geometric receptor marks the exact channel,
// surrounded by spaced ticks; only a live admitted sample can fill it.
trace_sensor_draw :: proc(g:^Game,a:Trace_Link,i:int) {
	r:=a.box
	c:=trace_art_ink()
	p:=trace_link_center(r)
	pose,live:=trace_pose(g,a.channel)
	contact:=live && overlap(trace_box(pose),r) && g.trace.tracks[a.channel].seen & (u8(1)<<uint(i))!=0
	if contact {
		rl.DrawCircleV(p,20,INK)
		rl.DrawRing(p,18,20,0,360,32,c)
	} else { rl.DrawCircleV(p,14,alpha(INK,230)) }
	ui.Draw_Trace_Channel(a.channel,p,9.5,c,contact)
	line(p.x-20,p.y-9,p.x-16,p.y-9,1.5,c)
	line(p.x+16,p.y+9,p.x+20,p.y+9,1.5,c)
}

trace_button_draw :: proc(g:^Game,a:Trace_Link) {
	p:=trace_link_center(a.box)
	state:=g.trace.tracks[a.channel].state
	c:=trace_art_ink()
	b:=Rect{p.x-15,p.y-15,30,30}
	rl.DrawRectangleRounded(b,0.42,5,alpha(INK,239))
	rl.DrawRectangleRoundedLinesEx(b,0.42,5,1.5,c)
	ui.Draw_Trace_Channel(a.channel,p,9.2,c,state==.Ready)
	if state==.Playing {
		for k in -1..=1 { rl.DrawCircleV({p.x+f32(k*5),p.y+21},f32(2),c) }
	} else if state==.Spent {
		line(p.x-5,p.y+19,p.x+5,p.y+19,2,c)
	}
}

trace_zone_draw :: proc(a:Trace_Link) {
	r:=a.box
	c:=trace_art_ink()
	y:=r.y+9
	// Broken corner brackets and an optical mark, not a horizontal ledge.
	ends:=[2]f32{r.x+2,r.x+r.width-2}
	for x in ends {
		dx:=f32(8) if x<r.x+r.width/2 else -8
		line(x,y,x+dx,y,1.65,c)
		for j in 0..<3 { block(x-1,y+f32(j*10),2,6,c) }
	}
	p:=Vec{r.x+r.width/2,y}
	rl.DrawCircleV(p,13,INK)
	ui.Draw_Trace_Channel(a.channel,p,8.4,c)
}

// At 50/75% the sensor, trace and useful edges also render at native frame
// scale, before solid echoes/hero. The background still uses the reduced pass.
draw_trace_marks :: proc(g:^Game) {
	l:=&g.trace.layout
	v:=render_view_at(ui_room_scroll(g))
	if trace_room_visible(g) || echo_links_active(g) {
		for t,i in g.level.tiles[:g.level.count] {
			r:=t.box
			x0,x1:=r.x+2,r.x+r.width-t.spikes-2
			if r.height<=0 || x1<=x0 || !tile_active(g,i) || !render_x_seen(v,x0,x1) { continue }
			block(x0,r.y+1,x1-x0,2,LIGHT)
		}
	}
	for a in l.zones[:l.zone_count] { if render_rect_seen(v,a.box) { trace_zone_draw(a) } }
	for a in l.buttons[:l.button_count] { if render_rect_seen(v,a.box) { trace_button_draw(g,a) } }
	for a,i in l.sensors[:l.sensor_count] { if render_rect_seen(v,a.box) { trace_sensor_draw(g,a,i) } }
	for a,i in l.gates[:l.gate_count] { if render_rect_seen(v,a.box) { trace_gate_caption(g,i) } }
	for c in 0..<len(g.trace.tracks) {
		p,active:=trace_pose(g,c)
		if !active { continue }
		b:=trace_box(p)
		if !render_rect_seen(v,{b.x-12,b.y-8,b.width+24,b.height+8}) { continue }
		ui.Draw_Trace_Pose({b.x+b.width/2,b.y},b.height,f32(p.face),trace_art_ink(),INK,isolated=echo_links_cable_crossing(g,b))
	}
}

draw_trace_devices :: proc(g:^Game,low_detail:bool=false) {
	l:=&g.trace.layout
	v:=render_view_at(ui_room_scroll(g))
	for a,i in l.gates[:l.gate_count] { if render_rect_seen(v,a.box) { trace_gate_draw(g,i) } }
	if !low_detail { draw_trace_marks(g) }
}

draw_trace_hud :: proc(g:^Game) {
	if g.mode!=.Play || g.trace.layout.button_count==0 || g.mixed.enabled { return }
	i:=trace_button_near(g,g.hero.body,ready_only=true)
	if i<0 || i>=g.trace.layout.button_count { return }
	c:=trace_art_ink()
	badge:=Rect{938,177,281,51}
	rw_card(badge,c,249)
	ui.Draw_Trace_Channel(g.trace.layout.buttons[i].channel,{955,202},9,c,true)
	buf:[25]u8
	rw_key(ui_input_label(.Action,buf[:]),974,187,68,c)
	ui_copy_fit("Play trace","Phát dấu vọng",1053,188,21,LIGHT,154)
}
