package game

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

WATER_ARCH :: rl.Color{12,28,47,255}
WATER_STEEL :: rl.Color{26,48,65,255}
WATER_WEB :: rl.Color{44,69,83,255}
WATER_LINE :: rl.Color{138,227,233,255}
WATER_TOP :: rl.Color{32,93,115,147}
WATER_DEEP :: rl.Color{17,49,77,204}
Water_Air_Cue :: enum {Clear, Warning, Critical}

water_draw_air :: proc(air:int) -> Water_Air_Cue {
	if air<=WATER_AIR_TICKS/8 { return .Critical }
	if air<=WATER_AIR_TICKS/3 { return .Warning }
	return .Clear
}

water_draw_strength :: proc(dir:Vec) -> int {
	m:=max(abs(dir.x),abs(dir.y))
	if m<1 { return 0 }
	if m<58 { return 1 }
	if m<122 { return 2 }
	return 3
}

water_draw_arrow :: proc(p,dir:Vec,length,thick:f32,c:rl.Color) {
	m:=math.sqrt(dir.x*dir.x+dir.y*dir.y)
	if m<1 { return }
	d:=dir/m
	normal:=Vec{-d.y,d.x}
	a,b:=p-d*length*0.5,p+d*length*0.5
	h:=min(8,length*0.33)
	rl.DrawLineEx(a,b,thick,c)
	rl.DrawLineEx(b,b-d*h+normal*h*0.7,thick,c)
	rl.DrawLineEx(b,b-d*h-normal*h*0.7,thick,c)
}

water_outlet :: proc(p:Vec,radius:f32) {
	rl.DrawCircleV(p,radius,WATER_WEB)
	rl.DrawCircleV(p,radius-6,WATER_STEEL)
	rl.DrawCircleV(p,radius-11,INK)
	rl.DrawRing(p,radius-5,radius-3,0,360,22,alpha(WATER_LINE,80))
	for i in -2..=2 {
		a:=f32(i)*(radius-10)*0.31
		block(p.x-radius+14,p.y+a-1,(radius-14)*2,2,WATER_WEB)
	}
	for i in -1..=1 {
		block(p.x+f32(i)*radius*0.42-1,p.y-radius*0.55,2,radius*1.1,WATER_STEEL)
	}
}

// Back wall and pillars are world-anchored, deliberately static and darker
// than actual footing. The player and low-life warnings draw after this layer.
draw_water_backdrop :: proc(g:^Game) {
	view:=render_view_at(ui_room_scroll(g))
	x:=i32(math.floor(view.left))
	rl.DrawRectangleGradientV(x,0,W+8,H,WATER_ARCH,INK)
	block(view.left,152,W+8,9,WATER_STEEL)
	block(view.left,161,W+8,2,WATER_WEB)
	block(view.left,208,W+8,2,alpha(WATER_LINE,37))
	block(view.left,662,W+8,6,WATER_STEEL)
	first:=int(math.floor((view.left-105)/234))
	for i in first..=first+7 {
		p:=f32(i*234)+101
		block(p-9,159,55,503,alpha(INK,140))
		block(p-3,163,47,495,WATER_STEEL)
		block(p+3,174,8,466,WATER_WEB)
		block(p+11,181,30,6,WATER_ARCH)
		block(p-11,193,63,12,WATER_WEB)
		block(p-9,205,59,4,WATER_ARCH)
		for j in 0..<4 {
			y:=251+f32(97*j)
			block(p+26,y,10,3,alpha(WATER_LINE,52))
		}
		// Static alterations between bays: cross-braces in the rear plane
		// and a manifold in the service bay. Neither is a walkable lip.
		if i%3==1 {
			line(p+67,465,p+188,303,5,alpha(WATER_WEB,93))
			line(p+72,459,p+195,298,1,alpha(WATER_LINE,25))
		} else if i%3==2 {
			rl.DrawRectangleRounded({p+85,316,95,130},0.50,8,WATER_STEEL)
			rl.DrawRectangleRoundedLinesEx({p+96,326,73,103},0.46,8,2,alpha(WATER_LINE,40))
			for k in 0..<3 { block(p+102,356+f32(k*22),62,3,WATER_ARCH) }
			block(p+121,288,20,38,WATER_STEEL)
		}
		// High plumbing, not a bright platform lip.
		rl.DrawRectangleRoundedLinesEx({p+97,162,152,117},0.48,9,9,WATER_STEEL)
		block(p+99,160,143,5,WATER_STEEL)
		block(p+211,270,35,10,WATER_WEB)
	}
	for basin,i in g.water.layout.basins[:g.water.layout.basin_count] {
		b:=basin.box
		p:=Vec{b.x+b.width*0.67,clamp(b.y+b.height*0.49,242,H-87)}
		if render_x_seen(view,p.x-45,p.x+45) {
			water_outlet(p,43)
			block(p.x+41,p.y-8,39,16,WATER_STEEL)
			if i%2==0 { block(p.x+75,p.y-60,9,62,WATER_STEEL) }
		}
	}
}

water_draw_level_tick :: proc(x,y,w,h,fraction,target:f32,c:rl.Color) {
	block(x,y,w,h,INK)
	block(x,y,w,1,c)
	block(x,y+h-1,w,1,c)
	t:=clamp(target,0,1)
	ww:=clamp(fraction,0,1)*w
	block(x+max(0,ww-2),y+2,min(2,ww),h-4,c)
	block(x,y+3,max(0,ww-2),h-6,alpha(c,116))
	if abs(fraction-t)>0.02 {
		m:=x+clamp(t*w,2,w-2)
		block(m,y-3,2,h+6,LIGHT)
	}
}

water_draw_valve :: proc(g:^Game,i:int) {
	v:=g.water.layout.valves[i]
	b:=g.water.layout.basins[v.basin].box
	p:=Vec{v.box.x+v.box.width*0.5,v.box.y+v.box.height*0.51}
	near:=water_valve_near(g,g.hero.body)==i
	active:=g.water.open[i]
	c:=WATER_LINE if active else GOLD
	rl.DrawCircleV(p,17,INK)
	rl.DrawRing(p,10,14,0,360,20,c)
	for j in 0..<4 {
		d:=Vec{0,1} if j%2==0 else Vec{1,0}
		if j>=2 { d=-d }
		rl.DrawLineEx(p+d*4,p+d*12,3,c)
	}
	rl.DrawCircleV(p,3,c)
	block(p.x-3,p.y+17,6,10,c)
	water_draw_level_tick(p.x+23,p.y-4,53,11,g.water.depth[v.basin]/b.height,g.water.target[v.basin]/b.height,c)
	if near && g.mode!=.Rewinding && !g.mixed.enabled {
		nearby:[80]u8
		raises:=g.water.layout.basins[v.basin].depth>g.water.target[v.basin] if active else v.depth>g.water.target[v.basin]
		verb:=ui_words("Raise water","Dâng nước") if raises else ui_words("Lower water","Hạ nước")
		title:=ui_interact_caption(verb,nearby[:])
		rw_card({p.x-91,p.y-65,182,28},c,250)
		ui_copy(title,title,i32(p.x)-81,i32(p.y)-59,16,LIGHT)
		delta:=g.water.target[v.basin]-g.water.depth[v.basin]
		if abs(delta)>1 {
			ui_copy("Rising" if delta>0 else "Falling","Đang dâng" if delta>0 else "Đang hạ",i32(p.x)+23,i32(p.y)+10,15,LIGHT)
		}
	}
}

draw_water_volumes :: proc(g:^Game) {
	view:=render_view_at(ui_room_scroll(g))
	for basin,i in g.water.layout.basins[:g.water.layout.basin_count] {
		b:=basin.box
		if !render_rect_seen(view,b) { continue }
		surface:=water_surface(g,i)
		depth:=b.y+b.height-surface
		if depth<1 { continue }
		x1,x2:=max(b.x,view.left),min(b.x+b.width,view.right)
		if x2<=x1 { continue }
		rl.DrawRectangleGradientV(i32(x1),i32(surface),i32(x2-x1)+1,i32(depth)+1,
			WATER_TOP,WATER_DEEP)
		// Always aligned to the real physics line. Dashes and endpoint ticks
		// stay distinct from flat solid footing without depending on blue tint.
		c:=LIGHT if ui_high_contrast() else WATER_LINE
		block(x1,surface,x2-x1,1,c)
		for j in max(0,int((x1-b.x)/45))..=int((x2-b.x)/45) {
			a:=b.x+f32(j*45)+5
			if a<x1 || a+17>x2 { continue }
			block(a,surface+4,17,2,alpha(c,180))
		}
		if b.x>=view.left { block(b.x,surface-6,2,min(depth,18),c) }
		if b.x+b.width<=view.right { block(b.x+b.width-2,surface-6,2,min(depth,18),c) }
		strength:=water_draw_strength(basin.current)
		if strength>0 && depth>=18 {
			flow_y:=surface+clamp(depth*0.43,11,37)
			for j in max(0,int((x1-b.x)/173))..=int((x2-b.x)/173) {
				a:=b.x+f32(j*173)+44
				if a<x1+12 || a+70>x2 { continue }
				for k in 0..<strength {
					water_draw_arrow({a+f32(k*25),flow_y},basin.current,16+f32(strength)*2,1.8,c)
				}
			}
		}
		if basin.float_echo && b.x+8>=view.left {
			p:=Vec{b.x+16,surface-13}
			// A circular buoy with an outlined floating step. This is not a
			// collision tile and never uses the filled bank-edge shape.
			rl.DrawRing(p,5,7,0,360,14,c)
			line(p.x+10,p.y-3,p.x+27,p.y-3,2,c)
			line(p.x+12,p.y+3,p.x+23,p.y+3,1,c)
		}
	}
	for t in g.level.tiles[:g.level.count] {
		if t.travel>0 || t.spikes>0 || t.box.height<=0 || !render_tile_seen(view,t) { continue }
		b:=t.box
		for basin in g.water.layout.basins[:g.water.layout.basin_count] {
			r:=basin.box
			if b.x+b.width<r.x-18 || b.x>r.x+r.width+18 { continue }
			// Mark only the ledge adjoining the water. Keep the original exact
			// walkable top untouched elsewhere, especially jump training.
			x1,x2:=max(b.x,r.x-18),min(b.x+b.width,r.x+r.width+18)
			if x2-x1<3 { continue }
			block(x1,b.y,x2-x1,3,LIGHT)
			block(x1,b.y+4,x2-x1,5,INK)
			for j in 0..<min(20,int((x2-x1)/16)) {
				x:=x1+f32(j*16)
				line(x,b.y+9,x+5,b.y+4,1.4,alpha(LIGHT,159))
			}
			break
		}
	}
	for v,i in g.water.layout.valves[:g.water.layout.valve_count] {
		if render_x_seen(view,v.box.x-105,v.box.x+105) { water_draw_valve(g,i) }
	}
}

draw_water_hud :: proc(g:^Game) {
	cue:=water_draw_air(g.water.air)
	c:=TEAL
	if cue==.Warning { c=GOLD }
	if cue==.Critical { c=HOT }
	x:=f32(883)
	rw_card({x,129,350,82},c,249)
	ui_label("AIR","KHÍ THỞ",899,144,1.55,LIGHT)
	// Both shape and copy change at the warning threshold; no blink/pulse.
	if cue!=.Clear {
		p:=Vec{989,149}
		line(p.x,p.y-7,p.x-8,p.y+7,2,c)
		line(p.x-8,p.y+7,p.x+8,p.y+7,2,c)
		line(p.x+8,p.y+7,p.x,p.y-7,2,c)
		block(p.x-1,p.y-3,2,5,c)
		block(p.x-1,p.y+4,2,2,c)
		if cue==.Critical { ui_copy("AIR CRITICAL","SẮP HẾT KHÍ",1008,140,19,LIGHT) }
		else { ui_copy("LOW AIR","THIẾU KHÍ",1008,140,19,LIGHT) }
	} else if water_head_under(g,g.hero.body) {
		ui_copy("Submerged","Đang lặn",1058,141,19,LIGHT)
	} else {
		ui_copy("Can breathe","Thở được",1058,141,19,LIGHT)
	}
	for i in 0..<10 {
		p:=x+17+f32(i*19)
		on:=g.water.air>i*WATER_AIR_TICKS/10
		block(p,177,14,13,c)
		block(p+2,179,10,9,INK)
		if on { block(p+2,179,10,9,c) }
	}
	if cue!=.Clear {
		key:[26]u8
		tmp:[84]u8
		s:=fmt.bprintf(tmp[:],"%s / %s",ui_input_label(.Jump,key[:]),ui_words("Rise","Nổi lên"))
		ui_copy(s,s,1090,176,16,LIGHT)
	}
}
