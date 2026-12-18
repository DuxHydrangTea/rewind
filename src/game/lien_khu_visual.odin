package game

import "core:math"
import rl "vendor:raylib"

LIEN_KHU_SKY :: rl.Color{13,25,42,255}
LIEN_KHU_FRAME :: rl.Color{27,46,61,255}
LIEN_KHU_PUMP :: rl.Color{31,61,69,255}
LIEN_KHU_CABLE :: rl.Color{49,55,75,255}
LIEN_KHU_GEAR :: rl.Color{42,61,80,255}
LIEN_KHU_PLATE :: rl.Color{32,43,57,255}

// Static, intentionally darker than the actual collision edges. The same
// columns/catwalk unite three silhouettes; the equipment identifies only a
// nearby family, never lever order, tide level, or an otherwise hidden route.
draw_lien_khu_backdrop :: proc(g:^Game) {
	view:=render_view_at(ui_room_scroll(g))
	x:=i32(math.floor(view.left))
	rl.DrawRectangleGradientV(x,0,W+8,H,LIEN_KHU_SKY,INK)
	block(view.left,158,W+8,9,LIEN_KHU_FRAME)
	block(view.left,223,W+8,14,LIEN_KHU_FRAME)
	block(view.left,537,W+8,3,LIEN_KHU_PLATE)
	start:=int(math.floor((view.left-118)/219))
	for k in start..=start+7 {
		x:=f32(219*k)+108
		block(x-12,161,25,495,LIEN_KHU_FRAME)
		block(x-19,225,40,11,LIEN_KHU_GEAR)
		block(x-16,628,33,13,LIEN_KHU_PLATE)
		for i in 0..<4 { block(x+6,278+f32(i*78),4,27,LIEN_KHU_PLATE) }
		line(x+15,166,x+105,226,3,LIEN_KHU_PLATE)
		line(x+105,226,x+204,164,3,LIEN_KHU_PLATE)
		if district_pump_bay(g,x+92) {
			p:=Vec{x+94,382}
			block(p.x-6,235,12,150,LIEN_KHU_PUMP)
			rl.DrawCircleV(p,39,LIEN_KHU_PUMP)
			rl.DrawCircleV(p,31,LIEN_KHU_PLATE)
			rl.DrawRing(p,26,28,0,360,24,LIEN_KHU_PUMP)
			for j in -2..=2 { block(p.x-21,p.y+f32(j*8),42,2,LIEN_KHU_PUMP) }
			block(p.x+38,p.y+8,38,10,LIEN_KHU_PUMP)
		}
		if district_cable_bay(g,x+114) {
			p:=Vec{x+112,272}
			line(p.x-62,p.y-28,p.x+71,p.y+14,4,LIEN_KHU_CABLE)
			rl.DrawCircleV(p,24,LIEN_KHU_PLATE)
			rl.DrawRing(p,17,24,0,360,25,LIEN_KHU_CABLE)
			line(p.x,p.y-16,p.x,p.y+16,3,LIEN_KHU_CABLE)
			line(p.x-16,p.y,p.x+16,p.y,3,LIEN_KHU_CABLE)
			line(p.x+13,p.y+18,p.x+35,p.y+78,3,LIEN_KHU_CABLE)
		}
		if district_gear_bay(g,x+159) {
			p:=Vec{x+163,331}
			rl.DrawCircleV(p,23,LIEN_KHU_PLATE)
			rl.DrawRing(p,16,19,0,360,23,LIEN_KHU_GEAR)
			for j in 0..<8 {
				a:=f32(j)*math.PI/4
				d:=Vec{math.cos(a),math.sin(a)}
				rl.DrawLineEx(p+d*19,p+d*25,4,LIEN_KHU_GEAR)
			}
			line(p.x-3,p.y-12,p.x-3,p.y+2,2.2,LIEN_KHU_GEAR)
			line(p.x-3,p.y+2,p.x+9,p.y+8,2.2,LIEN_KHU_GEAR)
		}
	}
}

district_pump_bay :: proc(g:^Game,x:f32) -> bool {
	for b in g.water.layout.basins[:g.water.layout.basin_count] {
		if x>=b.box.x-110 && x<=b.box.x+b.box.width+110 { return true }
	}
	return false
}
district_cable_bay :: proc(g:^Game,x:f32) -> bool {
	for r in g.cable.layout.rails[:g.cable.layout.rail_count] {
		lo,hi:=min(r.start.x,r.primary.x),max(r.start.x,r.primary.x)
		if r.group>=0 { lo,hi=min(lo,r.alternate.x),max(hi,r.alternate.x) }
		if x>=lo-118 && x<=hi+118 { return true }
	}
	return false
}
district_gear_bay :: proc(g:^Game,x:f32) -> bool {
	hs:=g.rhythm.layout.shutters[:g.rhythm.layout.shutter_count]
	ps:=g.rhythm.layout.platforms[:g.rhythm.layout.platform_count]
	for b in hs { if abs(x-b.box.x)<169 { return true } }
	for b in ps { if abs(x-b.box.x)<169 { return true } }
	return false
}

Lien_Khu_Contour :: struct {helmet,body:Rect,boot_line:f32}

lien_khu_hero_contour :: proc(p:Player,moving:bool,turn:f32,rest:bool) -> Lien_Khu_Contour {
	v:=hero_silhouette(p,hero_pose(p,moving),ui_reduce_motion(),turn,0.5 if rest else 0)
	x:=v.center+v.face*2+v.tilt*4.2
	feet:=p.body.y+p.body.height
	return {{x-14,v.head-11,28,25},
	        {v.center-12*v.coat_width-2,v.collar-2,24*v.coat_width+4,min(feet-v.collar-3,v.hips-v.collar+11)},feet}
}

lien_khu_grip_contour :: proc(p:Player,r:Cable_Rail,t:Cable_Trip,age:int) -> Lien_Khu_Contour {
	v:=cable_art_pose(p,r,t,age,ui_reduce_motion())
	feet:=p.body.y+p.body.height
	return {{v.head.x-13,v.head.y-11,26,25},
	        {v.coat.x-15,v.coat.y-8,30,min(23,feet-v.coat.y+3)},feet}
}

// Backplate only: the canonical hero draw follows this, unchanged. No boot
// is drawn here. No frame-clock/flicker on this small repeated contrast key.
draw_lien_khu_contour :: proc(v:Lien_Khu_Contour) {
	c:=LIGHT if ui_high_contrast() else alpha(LIGHT,212)
	for b in ([2]Rect{v.body,v.helmet}) {
		rl.DrawRectangleRounded(b,0.50,7,INK)
		rl.DrawRectangleRoundedLinesEx(b,0.50,7,1.45,c)
	}
}

lien_khu_depth :: proc(g:^Game,p:Player) -> (wet,head:bool,y:f32) {
	if i:=water_head_basin(g,p.body); i>=0 { return true,true,water_surface(g,i) }
	if i:=water_foot_basin(g,p.body); i>=0 { return true,false,water_surface(g,i) }
	return false,false,0
}

// Marks the actual surface if it is within this nearby view. A hollow head
// pin means breathing space *at this pose*, not an estimated safe landing.
draw_lien_khu_depth :: proc(g:^Game,p:Player) {
	if g.mode!=.Play { return }
	wet,head,y:=lien_khu_depth(g,p)
	if !wet { return }
	x:=p.body.x+p.body.width+11
	a:=p.body.y+10
	if abs(y-a)<=60 {
		line(x-8,y,x+8,y,4,INK)
		line(x-8,y,x+8,y,1.8,LIGHT)
		line(x,y,x,a,4,INK)
		line(x,y,x,a,1.3,LIGHT)
	}
	rl.DrawCircleV({x,a},5.5,INK)
	if head { rl.DrawCircleV({x,a},2.2,LIGHT) }
	else { rl.DrawRing({x,a},2.4,4.0,0,360,14,LIGHT) }
}
