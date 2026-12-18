package game

import "core:math"
import rl "vendor:raylib"

Pack_Theme :: enum {Plain, Echo, Ferry, Wind, Valve, Foundry}

pack_room_theme :: proc(s:^Pack_Session,i:int) -> Pack_Theme {
	// A user import named Test Benches never inherits the shipped room IDs.
	if s==nil || !s.bundled || i<0 || i>=min(5,s.layout.count) { return .Plain }
	return Pack_Theme(i+1)
}

PACK_WALL :: rl.Color{15,28,46,255}
PACK_FIELD :: rl.Color{21,38,56,255}
PACK_DETAIL :: rl.Color{41,62,77,255}

pack_pt :: proc(r:Rect,u,v:f32) -> Vec { return {r.x+r.width*u,r.y+r.height*v} }
pack_rule :: proc(r:Rect,a,b:Vec,thick:f32,c:rl.Color) {
	rl.DrawLineEx(pack_pt(r,a.x,a.y),pack_pt(r,b.x,b.y),thick,c)
}

pack_rivet :: proc(p:Vec,s:f32,c:rl.Color) {
	block(p.x-s*0.5,p.y-s*0.5,s,s,c)
}

pack_art :: proc(r:Rect,theme:Pack_Theme,c:rl.Color) {
	unit:=max(1,min(r.width,r.height)/115)
	faint:=alpha(c,122)
	switch theme {
	case .Plain:
		for i in 0..<3 {
			v:=0.28+f32(i)*0.21
			pack_rule(r,{0.14,v},{0.84,v},unit,c)
			pack_rivet(pack_pt(r,0.14,v),4*unit,c)
			pack_rivet(pack_pt(r,0.84,v),4*unit,c)
		}
	case .Echo:
		// Echo chambers: three offset stepped cavity outlines, never stone lips.
		for i in 0..<3 {
			f:=f32(i)
			pack_rule(r,{0.16+f*0.12,0.75},{0.27+f*0.12,0.75},unit*2,c)
			pack_rule(r,{0.27+f*0.12,0.75},{0.27+f*0.12,0.56-f*0.1},unit*2,c)
			pack_rule(r,{0.27+f*0.12,0.56-f*0.1},{0.57+f*0.12,0.39-f*0.05},unit*2,c)
			pack_rivet(pack_pt(r,0.57+f*0.12,0.39-f*0.05),3*unit,faint)
		}
	case .Ferry:
		// Suspended truss and hanging cables, without any playable floor cues.
		for i in 0..<4 {
			a:=0.12+f32(i)*0.19
			pack_rule(r,{a,0.25},{a+0.09,0.46},unit*2,c)
			pack_rule(r,{a+0.09,0.46},{a+0.19,0.25},unit*2,c)
			pack_rule(r,{a+0.09,0.46},{a+0.09,0.77},unit,faint)
		}
		pack_rule(r,{0.12,0.24},{0.88,0.24},unit*3,c)
		pack_rule(r,{0.12,0.46},{0.88,0.46},unit,c)
	case .Wind:
		// Ribbed shafts split left and right. Actual wind arrows remain gameplay-only.
		for i in 0..<6 {
			u:=0.18+f32(i)*0.125
			start,end:=f32(0.24),f32(0.77)
			if i%2==0 { start,end=0.17,0.83 }
			pack_rule(r,{u,start},{u,end},unit*2,c)
			for k in 0..<3 {
				v:=0.38+f32(k)*0.11
				pack_rule(r,{u-0.029,v},{u+0.029,v},unit,faint)
			}
		}
	case .Valve:
		// Linked paired gauges are intentionally dim; neither is a usable valve.
		for i in 0..<2 {
			u:=0.30+f32(i)*0.42
			p:=pack_pt(r,u,0.52)
			z:=min(r.width,r.height)*0.19
			rl.DrawRing(p,z,z+unit*2,0,360,22,c)
			rl.DrawRing(p,z*0.65,z*0.65+unit,0,360,20,faint)
			pack_rule(r,{u,0.18},{u,0.29},unit*2,c)
			pack_rule(r,{u,0.74},{u,0.83},unit*2,c)
		}
		pack_rule(r,{0.43,0.51},{0.59,0.51},unit*3,c)
	case .Foundry:
		// Milled sprockets and angled conduit, static even when effects are on.
		for i in 0..<2 {
			u,v:=0.38+f32(i)*0.32,0.47+f32(i)*0.15
			p:=pack_pt(r,u,v)
			z:=min(r.width,r.height)*(0.23-f32(i)*0.085)
			rl.DrawRing(p,z*0.72,z,0,360,26,c)
			rl.DrawRing(p,z*0.27,z*0.39,0,360,16,faint)
			for k in 0..<8 {
				a:=f32(k)*math.PI/4
				dir:=Vec{math.cos(a),math.sin(a)}
				rl.DrawLineEx(p+dir*z,p+dir*(z+unit*5),unit*3,c)
			}
		}
		pack_rule(r,{0.14,0.82},{0.37,0.82},unit,c)
		pack_rule(r,{0.14,0.82},{0.14,0.65},unit,c)
	}
}

draw_pack_room_backdrop :: proc(g:^Game) {
	s:=g.pack
	if s==nil { return }
	view:=render_view_at(ui_room_scroll(g))
	theme:=pack_room_theme(s,s.index)
	rl.DrawRectangleGradientV(i32(math.floor(view.left)),0,W+8,H,PACK_WALL,INK)
	block(view.left,172,W+8,2,PACK_DETAIL)
	block(view.left,188,W+8,6,PACK_FIELD)
	block(view.left,574,W+8,3,PACK_FIELD)
	first:=int(math.floor((view.left-22)/328))
	for i in first..=first+5 {
		x:=f32(i*328)+21
		block(x,201,7,353,PACK_FIELD)
		block(x+8,208,1,333,PACK_DETAIL)
		// Monochrome readable architecture below every foreground value.
		pack_art({x+24,216,281,300},theme,PACK_DETAIL)
		for j in 0..<3 { pack_rivet({x+12,231+f32(j*134)},3,PACK_DETAIL) }
	}
}
