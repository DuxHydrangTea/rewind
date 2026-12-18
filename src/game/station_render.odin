package game

import "core:fmt"
import rl "vendor:raylib"

Station_Device_Icon :: enum {Air,Light_Belt,Cargo_Belt,Crack,Gap}
STATION_AIR  :: rl.Color{138,224,229,255}
STATION_METAL :: rl.Color{225,195,133,255}
STATION_CRACK :: rl.Color{250,178,112,255}

station_arrow :: proc(p,dir:Vec,span:f32,c:rl.Color) {
	n:=Vec{-dir.y,dir.x}
	a,b:=p-dir*span*0.53,p+dir*span*0.53
	thickness:f32=2.65 if ui_high_contrast() else 1.8
	rl.DrawLineEx(a,b,thickness,c)
	rl.DrawLineEx(b,b-dir*span*0.34+n*span*0.21,thickness,c)
	rl.DrawLineEx(b,b-dir*span*0.34-n*span*0.21,thickness,c)
}

station_wind_vec :: proc(dir:Device_Direction) -> Vec {
	switch dir {
	case .Left: return {-1,0}
	case .Right: return {1,0}
	case .Up: return {0,-1}
	case .Down: return {0,1}
	}
	return {}
}

station_wind_en :: proc(dir:Device_Direction) -> string {
	switch dir {
	case .Left: return "LEFT"
	case .Right: return "RIGHT"
	case .Up: return "UP"
	case .Down: return "DOWN"
	}
	return "-"
}

station_wind_vi :: proc(dir:Device_Direction) -> string {
	switch dir {
	case .Left: return "TRÁI"
	case .Right: return "PHẢI"
	case .Up: return "LÊN"
	case .Down: return "XUỐNG"
	}
	return "-"
}

station_wind_strength :: proc(strong:bool) -> int { return 3 if strong else 1 }

station_wind_arrows :: proc(p:Vec,dir:Device_Direction,strong:bool,scale:f32,c:rl.Color) {
	u:=station_wind_vec(dir)
	n:=Vec{-u.y,u.x}
	count:=station_wind_strength(strong)
	for i in 0..<count {
		offset:=f32(i-(count-1)/2)*10*scale
		station_arrow(p+n*offset,u,34*scale,c)
	}
}

station_dash :: proc(a,b:Vec,c:rl.Color) {
	v:=b-a
	n:=clamp(int(max(abs(v.x),abs(v.y))/13),1,52)
	for i in 0..<n {
		u:=f32(i)/f32(n)
		rl.DrawLineEx(a+v*u,a+v*(u+0.53/f32(n)),1.4,c)
	}
}

station_wind_draw :: proc(w:Device_Wind) {
	r:=w.box
	if r.width<=0 || r.height<=0 { return }
	col:=LIGHT if ui_high_contrast() else STATION_AIR
	a:=f32(10) if !w.strong else 18
	block(r.x,r.y,r.width,r.height,alpha(col,a))
	station_dash({r.x,r.y},{r.x+r.width,r.y},alpha(col,128))
	station_dash({r.x,r.y+r.height},{r.x+r.width,r.y+r.height},alpha(col,128))
	station_dash({r.x,r.y},{r.x,r.y+r.height},alpha(col,128))
	station_dash({r.x+r.width,r.y},{r.x+r.width,r.y+r.height},alpha(col,128))
	nx:=clamp(int(r.width/108),1,7)
	ny:=clamp(int(r.height/90),1,4)
	scale:=clamp(min(r.width,r.height)/74,0.40,1.1)
	for y in 0..<ny {
		for x in 0..<nx {
			p:=Vec{r.x+(f32(x)+0.5)*r.width/f32(nx),r.y+(f32(y)+0.5)*r.height/f32(ny)}
			station_wind_arrows(p,w.dir,w.strong,scale,alpha(col,220 if ui_high_contrast() else 154))
		}
	}
}

station_belt_badge :: proc(p:Vec,carry:bool,c:rl.Color,scale:f32=1) {
	if carry {
		a,b,e,d:=p+Vec{0,-11}*scale,p+Vec{12,0}*scale,p+Vec{0,11}*scale,p+Vec{-12,0}*scale
		rl.DrawLineEx(a,b,2.4,c); rl.DrawLineEx(b,e,2.4,c)
		rl.DrawLineEx(e,d,2.4,c); rl.DrawLineEx(d,a,2.4,c)
		block(p.x-2*scale,p.y-2*scale,4*scale,4*scale,c)
	} else {
		rl.DrawRing(p,8*scale,10*scale,0,360,24,c)
		block(p.x-4*scale,p.y-2.5*scale,2.5*scale,5*scale,c)
		block(p.x+1.5*scale,p.y-2.5*scale,2.5*scale,5*scale,c)
	}
}

station_belt_draw :: proc(r:Rect,b:Device_Belt,show_action:=true) {
	if r.width<=0 || r.height<=0 { return }
	c:=LIGHT if ui_high_contrast() else STATION_METAL
	y:=r.y+min(13,r.height*0.47)
	block(r.x,y-7,r.width,14,alpha(INK,228))
	line(r.x,y-7,r.x+r.width,y-7,2,c)
	line(r.x,y+7,r.x+r.width,y+7,2,c)
	u:=Vec{1 if b.speed>=0 else -1,0}
	for i in 0..<max(0,int((r.width-40)/31)) {
		station_arrow({r.x+25+f32(i)*31,y},u,15,alpha(c,171))
	}
	caption_size:=f32(1.36) if !ui_large_hud() else 1.70
	if r.width>=186 {
		key_en,key_vi:[44]u8
		txt:=(ui_interact_caption("PLACE ECHO",key_en[:]) if show_action else "ECHO CARGO") if b.carry else "HERO ONLY"
		vi:=(ui_interact_caption("ĐỂ LẠI BÓNG",key_vi[:]) if show_action else "CHỞ BÓNG") if b.carry else "CHỈ NGƯỜI"
		space:=min(f32(219),r.width-12)
		rw_card({r.x+6,y+12,space,34},c,240)
		station_belt_badge({r.x+25,y+29},b.carry,c,0.72)
		fit:=caption_size
		// Avoid overprinting the physical edge if the rebound key has a long name.
		if len(txt)>17 || len(vi)>24 { fit=min(fit,1.13) }
		ui_label(txt,vi,r.x+46,y+24,fit,c)
	} else {
		p:=Vec{r.x+r.width/2,y+22}
		rl.DrawCircleV(p,13,INK)
		station_belt_badge(p,b.carry,c,0.72)
	}
}

station_crack_progress :: proc(configured,remaining:int) -> f32 {
	total:=configured if configured>0 else CRUMBLE_TICKS
	return clamp(1-f32(remaining)/f32(total),0,1)
}

station_crack :: proc(p:Vec,depth,severity:f32,c:rl.Color) {
	s:=depth*severity
	if s<=0 { return }
	dx:=min(7,s*0.32)
	a:=p+Vec{dx,s*0.32}
	b:=a+Vec{-dx*1.25,s*0.29}
	d:=b+Vec{dx*1.6,s*0.39}
	t:f32=2.7 if ui_high_contrast() else 1.8
	rl.DrawLineEx(p,a,t,c)
	rl.DrawLineEx(a,b,t,c)
	rl.DrawLineEx(b,d,t,c)
	if severity>=0.45 { rl.DrawLineEx(a,a+Vec{dx*1.45,s*0.32},t,c) }
	if severity>=0.72 { rl.DrawLineEx(b,b+Vec{-dx*1.5,s*0.25},t,c) }
}

station_crumble_draw :: proc(r:Rect,progress:f32,started,open:bool) {
	if r.width<=0 || r.height<=0 { return }
	c:=LIGHT if ui_high_contrast() else STATION_CRACK
	if open {
		// Jagged ends and disconnected debris sit below the old surface. Never
		// paint an intact line over a gap the simulation no longer supports.
		y:=r.y+18
		w:=min(f32(14),r.width/5)
		line(r.x,y,r.x+w,y+8,2,alpha(c,160))
		line(r.x+r.width,y,r.x+r.width-w,y+8,2,alpha(c,160))
		for i in 0..<min(4,max(1,int(r.width/28))) {
			x:=r.x+f32(i+1)*r.width/5
			line(x-2,y+11+f32(i*3),x+2,y+16+f32(i*3),2,alpha(c,118))
		}
		return
	}
	n:=clamp(int(r.width/30),1,9)
	s:=0.19+progress*0.79
	for i in 0..<n {
		x:=r.x+5+(f32(i)+0.5)*(r.width-10)/f32(n)
		station_crack({x,r.y+3},min(38,r.height-3)*s,s,alpha(c,185 if !started else 249))
	}
	if started && r.width>=65 {
		p:=Vec{r.x+r.width-51,r.y+9}
		block(p.x-4,p.y-2,48,9,INK)
		for k in 0..<4 {
			col:=c if f32(k)/4<1-progress else SLATE
			block(p.x+f32(k)*11,p.y,8,4,col)
		}
	}
}

draw_station_devices :: proc(g:^Game) {
	layout:=&g.devices.layout
	for w in layout.winds[:layout.wind_count] { station_wind_draw(w) }
	for b in layout.belts[:layout.belt_count] {
		if b.tile>=0 && b.tile<g.level.count { station_belt_draw(g.level.tiles[b.tile].box,b,show_action=!g.mixed.enabled) }
	}
	for c,i in layout.crumbles[:layout.crumble_count] {
		if c.tile<0 || c.tile>=g.level.count { continue }
		remaining:=device_crumble_remaining(g,i)
		started:=device_crumble_used(g,i)
		station_crumble_draw(g.level.tiles[c.tile].box,station_crack_progress(c.duration,remaining),started,remaining<=0)
	}
}

Station_Cue :: struct {
	icon:Station_Device_Icon,
	wind:Device_Wind,
	en,vi:string,
}
Station_Cues :: struct {items:[3]Station_Cue,count:int}

station_device_cues :: proc(g:^Game) -> Station_Cues {
	list:Station_Cues
	l:=&g.devices.layout
	for w in l.winds[:l.wind_count] {
		if overlap(g.hero.body,w.box) {
			list.items[list.count]={.Air,w,"WIND","GIÓ"}
			list.count+=1
			break
		}
	}
	for b in l.belts[:l.belt_count] {
		if g.hero.ground!=b.tile { continue }
		c:=Station_Cue{icon=.Light_Belt,en="HERO ONLY",vi="CHỈ NGƯỜI"}
		if b.carry { c={icon=.Cargo_Belt,en="CARRIES ECHO",vi="CHỞ BÓNG"} }
		list.items[list.count]=c
		list.count+=1
		break
	}
	p:=rw_box_center(g.hero.body)
	for c,i in l.crumbles[:l.crumble_count] {
		if c.tile<0 || c.tile>=g.level.count || !device_crumble_used(g,i) { continue }
		r:=g.level.tiles[c.tile].box
		if p.x<r.x-48 || p.x>r.x+r.width+48 || abs(p.y-r.y)>91 { continue }
		v:=Station_Cue{icon=.Crack,en="LEDGE CRACKING",vi="BẬC ĐANG NỨT"}
		if device_crumble_remaining(g,i)<=0 { v={icon=.Gap,en="LEDGE GONE",vi="BẬC ĐÃ SỤP"} }
		list.items[list.count]=v
		list.count+=1
		break
	}
	return list
}

draw_station_hud :: proc(g:^Game) {
	if g.wind_id<=0 || g.mode!=.Play { return }
	cues:=station_device_cues(g)
	if cues.count==0 { return }
	// Right of the compact/full status strip and below the lives. A label and
	// silhouette are always visible, even when all sound and flashes are off.
	for c,i in cues.items[:cues.count] { station_hud_cue(c,77+f32(i)*43) }
}

station_hud_cue :: proc(c:Station_Cue,y:f32) {
	tint:=LIGHT if ui_high_contrast() else STATION_AIR
	rw_card({897,y,356,40},tint,245)
	p:=Vec{924,y+21}
	if c.icon==.Air {
		w:=c.wind
		station_wind_arrows(p,w.dir,w.strong,0.64,tint)
		a,b:[64]u8
		bar:=fmt.bprintf(a[:],"%s / %s", "STRONG WIND" if w.strong else "WIND",station_wind_en(w.dir))
		vi:=fmt.bprintf(b[:],"%s / %s", "GIÓ MẠNH" if w.strong else "GIÓ",station_wind_vi(w.dir))
		ui_label(bar,vi,956,y+14,1.78 if ui_large_hud() else 1.43,LIGHT)
		return
	}
	switch c.icon {
	case .Light_Belt,.Cargo_Belt: station_belt_badge(p,c.icon==.Cargo_Belt,tint,0.85)
	case .Crack: station_crack(p-Vec{3,10},19,0.84,tint)
	case .Gap:
		line(p.x-11,p.y-5,p.x-6,p.y+3,2,tint)
		line(p.x+11,p.y-5,p.x+6,p.y+3,2,tint)
	case .Air:
	}
	if c.icon==.Cargo_Belt {
		en,vi:[72]u8
		ui_label(ui_interact_caption("LEAVE ECHO",en[:]),ui_interact_caption("ĐỂ LẠI BÓNG",vi[:]),
			956,y+14,1.66 if ui_large_hud() else 1.40,LIGHT)
	} else {
		ui_label(c.en,c.vi,956,y+14,1.78 if ui_large_hud() else 1.43,LIGHT)
	}
}
