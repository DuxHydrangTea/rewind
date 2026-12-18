package game

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

RHYTHM_WALL :: rl.Color{14,29,46,255}
RHYTHM_METAL :: rl.Color{42,64,79,255}
RHYTHM_DIM :: rl.Color{27,48,65,255}

Rhythm_Deadline :: struct {solid:bool,next,span:int}

rhythm_ui_deadline :: proc(phase,period,from,ticks:int) -> Rhythm_Deadline {
	if period<=0 || ticks<=0 { return {false,-1,0} }
	if ticks>=period { return {true,-1,0} }
	elapsed:=(phase-from)%period
	if elapsed<0 { elapsed+=period }
	// The transition tick itself is already in the new half-open state.
	if elapsed<ticks { return {true,ticks-elapsed,ticks} }
	return {false,period-elapsed,period-ticks}
}

Rhythm_Cue :: struct {
	solid,held,paused:bool,
	next,span:int,
}
rhythm_ui_cue :: proc(g:^Game,b:Rhythm_Block,solid,held:bool) -> Rhythm_Cue {
	c:=Rhythm_Cue{solid=solid,held=held,next=-1}
	if b.group<0 || b.group>=g.rhythm.layout.group_count { return c }
	c.paused=g.rhythm.braked[b.group] || g.mode!=.Play
	d:=rhythm_ui_deadline(rhythm_phase(g,b.group),g.rhythm.layout.groups[b.group].period,b.from,b.ticks)
	// Jam/occupancy and pause are facts, not promises. Do not show a
	// deadline that implies a currently held collider is safe to enter.
	if !held && !c.paused && d.solid==solid { c.next,c.span=d.next,d.span }
	return c
}

rhythm_clock_face :: proc(p:Vec,r:f32,c:rl.Color) {
	rl.DrawRing(p,r-1.2,r+1.2,0,360,38,c)
	rl.DrawRing(p,r*0.80,r*0.82,0,360,34,alpha(c,140))
	for i in 0..<12 {
		a:=f32(i)*math.PI/6
		d:=Vec{math.cos(a),math.sin(a)}
		rl.DrawLineEx(p+d*r*(0.70 if i%3==0 else 0.83),p+d*r*0.94,1.6,c)
	}
}
rhythm_gear :: proc(p:Vec,r,angle:f32,c:rl.Color) {
	rl.DrawRing(p,r*0.78,r,0,360,28,c)
	rl.DrawRing(p,r*0.28,r*0.38,0,360,16,c)
	for i in 0..<8 {
		a:=angle+f32(i)*math.PI/4
		d:=Vec{math.cos(a),math.sin(a)}
		rl.DrawLineEx(p+d*r,p+d*r*1.15,max(1,r*0.12),c)
		if i%2==0 { rl.DrawLineEx(p+d*r*0.37,p+d*r*0.82,max(1,r*0.055),c) }
	}
}

draw_rhythm_backdrop :: proc(g:^Game) {
	v:=render_view_at(ui_room_scroll(g))
	rl.DrawRectangleGradientV(i32(math.floor(v.left)),0,W+8,H,RHYTHM_WALL,INK)
	block(v.left,181,W+8,5,RHYTHM_DIM)
	block(v.left,389,W+8,8,RHYTHM_DIM)
	block(v.left,405,W+8,2,RHYTHM_METAL)
	movement:=!ui_reduce_motion() && perf_parallax_enabled()
	t:=g.time*0.11 if movement else 0
	first:=int(math.floor((v.left-16)/251))
	for i in first..=first+6 {
		x:=f32(i*251)+16
		block(x,182,7,367,RHYTHM_DIM)
		block(x+9,211,1,311,RHYTHM_METAL)
		// Ornamental open ribs are below actual footing values; no bright
		// horizontal line in the scene is pretending to be a floor.
		line(x+13,392,x+122,470,5,RHYTHM_DIM)
		line(x+122,470,x+245,391,5,RHYTHM_DIM)
		if i%4==2 {
			p:=Vec{x+147,263}
			rhythm_clock_face(p,100,RHYTHM_METAL)
			line(p.x,p.y,p.x+21,p.y-36,3,RHYTHM_METAL)
			line(p.x,p.y,p.x+47,p.y+18,3,RHYTHM_METAL)
			rl.DrawCircleV(p,4,RHYTHM_METAL)
		} else if i%4==1 || i%4==3 {
			rhythm_gear({x+133,321},52,t,RHYTHM_DIM)
			rhythm_gear({x+197,277},29,-t*1.77,RHYTHM_DIM)
		}
	}
}

rhythm_small_bar :: proc(r:Rect,cue:Rhythm_Cue,c:rl.Color) {
	if cue.next<0 || cue.span<=0 { return }
	w:=r.width*f32(cue.next)/f32(cue.span)
	block(r.x,r.y,r.width,r.height,INK)
	block(r.x,r.y,w,r.height,c)
}

rhythm_device_mark :: proc(p:Vec,floor:bool,cue:Rhythm_Cue,c:rl.Color) {
	x,y:=p.x,p.y
	if floor {
		if cue.solid { block(x-9,y+1,18,5,c) }
		else {
			block(x-9,y+1,4,3,c); block(x-2,y+1,4,3,c); block(x+5,y+1,4,3,c)
		}
	} else {
		rl.DrawRectangleLinesEx({x-6,y-7,12,14},1.5,c)
		if cue.solid {
			block(x-3,y-4,2,10,c)
			block(x+1,y-4,2,10,c)
		} else { line(x-2,y,x+7,y,2,c); line(x+4,y-3,x+7,y,2,c); line(x+7,y,x+4,y+3,2,c) }
	}
	if cue.paused || cue.held {
		block(x+11,y-6,2,10,c)
		block(x+16,y-6,2,10,c)
	}
}

rhythm_draw_block :: proc(b:Rect,floor:bool,cue:Rhythm_Cue) {
	c:=TEAL
	if cue.solid { c=GOLD if !floor else LIGHT }
	if ui_high_contrast() { c=LIGHT }
	if cue.solid {
		block(b.x,b.y,b.width,b.height,alpha(RHYTHM_METAL,244))
		if floor {
			block(b.x,b.y,b.width,min(4,b.height),c)
			for j in 0..<min(18,int(b.width/12)) {
				x:=b.x+f32(j*12)+3
				line(x,b.y+b.height-2,x+5,b.y+4,1.3,alpha(c,155))
			}
		} else {
			rl.DrawRectangleLinesEx(b,2,c)
			for j in 1..<min(10,int(b.height/14)) {
				y:=b.y+f32(j*14)
				line(b.x+4,y,b.x+b.width-4,y,1.5,alpha(c,155))
			}
		}
	} else if floor {
		// Empty phase floors have separated dots and endpoint hooks, never a walkable-looking rail.
		for j in 0..<min(36,int(b.width/11)) { block(b.x+f32(j*11)+2,b.y+2,4,2,c) }
		block(b.x,b.y,2,min(8,b.height),c)
		block(b.x+b.width-2,b.y,2,min(8,b.height),c)
	} else { rw_brackets(b,c) }
	xx:=b.x+b.width*0.5
	// In-world symbol separates devices; numeric deadline is displayed once for the nearest device.
	p:=Vec{xx,b.y-17}
	rl.DrawCircleV(p,12,INK)
	rhythm_device_mark(p,floor,cue,c)
	rhythm_small_bar({xx-16,b.y-5,32,2},cue,c)
}

draw_rhythm_world :: proc(g:^Game) {
	s:=&g.rhythm
	view:=render_view_at(ui_room_scroll(g))
	for b,i in s.layout.shutters[:s.layout.shutter_count] {
		if render_rect_seen(view,b.box) {
			rhythm_draw_block(b.box,false,rhythm_ui_cue(g,b,s.shutter_live[i],s.shutter_held[i]))
		}
	}
	for b,i in s.layout.platforms[:s.layout.platform_count] {
		if render_rect_seen(view,b.box) {
			rhythm_draw_block(b.box,true,rhythm_ui_cue(g,b,s.platform_live[i],s.platform_held[i]))
		}
	}
	for b in s.layout.brakes[:s.layout.brake_count] {
		r:=b.box
		if !render_rect_seen(view,r) { continue }
		c:=GOLD if s.braked[b.group] else TEAL
		block(r.x,r.y,r.width,r.height,INK)
		block(r.x,r.y,r.width,2,c)
		center:=Vec{r.x+r.width*0.5,r.y-7}
		block(center.x-4,center.y-7,2,9,c)
		block(center.x+2,center.y-7,2,9,c)
	}
	for b,i in s.layout.switches[:s.layout.switch_count] {
		r:=b.box
		if !render_rect_seen(view,r) { continue }
		c:=GOLD if s.flipped[b.group] else TEAL
		p:=Vec{r.x+r.width*0.5,r.y+r.height*0.5}
		rl.DrawCircleV(p,14,INK)
		rhythm_clock_face(p,11,c)
		if s.flipped[b.group] { line(p.x,p.y,p.x-7,p.y+3,2,c) }
		else { line(p.x,p.y,p.x+7,p.y-3,2,c) }
		if g.mode==.Play && !g.mixed.enabled && rhythm_switch_near(g,g.hero.body)==i {
			b:[84]u8
			caption:=ui_interact_caption(ui_words("Flip phase","Đổi pha"),b[:])
			rw_card({p.x-75,p.y-51,150,27},c,247)
			ui_copy(caption,caption,i32(p.x)-66,i32(p.y)-45,16,LIGHT)
		}
	}
}

Rhythm_Cue_Target :: struct {cue:Rhythm_Cue, index:int, floor:bool}

rhythm_cue_pick :: proc(g:^Game) -> (out:Rhythm_Cue_Target) {
	out.index=-1
	body:=g.hero.body if g.mode!=.Rewinding else rewind_pose(g).body
	p:=rw_box_center(body)
	best:=f32(455)
	s:=&g.rhythm
	for a,i in s.layout.shutters[:s.layout.shutter_count] {
		x:=clamp(p.x,a.box.x,a.box.x+a.box.width)
		y:=clamp(p.y,a.box.y,a.box.y+a.box.height)
		d:=abs(p.x-x)+0.55*abs(p.y-y)
		if d>=best { continue }
		best=d
		out={rhythm_ui_cue(g,a,s.shutter_live[i],s.shutter_held[i]),i,false}
	}
	for a,i in s.layout.platforms[:s.layout.platform_count] {
		x:=clamp(p.x,a.box.x,a.box.x+a.box.width)
		y:=clamp(p.y,a.box.y,a.box.y+a.box.height)
		d:=abs(p.x-x)+0.55*abs(p.y-y)
		if d>=best { continue }
		best=d
		out={rhythm_ui_cue(g,a,s.platform_live[i],s.platform_held[i]),i,true}
	}
	return
}

draw_rhythm_hud :: proc(g:^Game) {
	t:=rhythm_cue_pick(g)
	if t.index<0 { return }
	info:=t.cue
	col:=TEAL
	if info.solid { col=GOLD }
	if ui_high_contrast() { col=LIGHT }
	r:=Rect{835,218,394,80} if g.water.layout.basin_count>0 || g.mode==.Pause else {835,125,394,80}
	rw_card(r,col,250)
	rhythm_device_mark({r.x+25,r.y+25},t.floor,info,col)
	buf:[106]u8
	what:=ui_words("GATE","CỬA") if !t.floor else ui_words("FLOOR","BỤC")
	state:=""
	if t.floor { state=ui_words("SOLID","ĐANG RẮN") if info.solid else ui_words("GONE","ĐÃ BIẾN MẤT") }
	else { state=ui_words("CLOSED","ĐANG ĐÓNG") if info.solid else ui_words("OPEN","ĐANG MỞ") }
	msg:=fmt.bprintf(buf[:],"%s %d / %s",what,t.index+1,state)
	ui_copy(msg,msg,i32(r.x)+52,i32(r.y)+15,21,LIGHT)
	row:=i32(r.y)+47
	if info.held {
		ui_copy("Waiting for space","Đợi chỗ trống",i32(r.x)+19,row,18,LIGHT)
	} else if info.paused {
		ui_copy("Clock paused","Đồng hồ tạm dừng",i32(r.x)+19,row,18,LIGHT)
	} else if info.next>=0 {
		word:=""
		if t.floor { word=ui_words("Vanishes","Biến mất") if info.solid else ui_words("Returns","Xuất hiện") }
		else { word=ui_words("Opens","Mở") if info.solid else ui_words("Closes","Đóng") }
		// Never round the advertised interval upward, especially the last tick.
		tenths:=info.next/12
		s:=""
		if tenths==0 {
			s=fmt.bprintf(buf[:],"%s / chưa tới 0.1 S" if ui_settings().vietnamese else "%s in under 0.1 S",word)
		} else { s=fmt.bprintf(buf[:],"%s %d.%d S",word,tenths/10,tenths%10) }
		ui_copy(s,s,i32(r.x)+19,row,18,LIGHT)
		if tenths>0 { rhythm_small_bar({r.x+253,r.y+54,121,8},info,col) }
	} else {
		ui_copy("No timed change","Không đổi theo nhịp",i32(r.x)+19,row,18,LIGHT)
	}
}
