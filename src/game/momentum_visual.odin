package game

import "core:math"
import ui "../ui"
import rl "vendor:raylib"

MOMENTUM_DARK :: rl.Color{12,22,34,255}
MOMENTUM_IRON :: rl.Color{20,32,44,255}
MOMENTUM_STEEL :: rl.Color{60,79,92,255}

momentum_mark :: proc(m:Momentum_Material) -> ui.Momentum_Mark {
	switch m {
	case .Grip: return .Standard
	case .Slick: return .Slick
	case .Rough: return .Grip
	}
	return .Standard
}

momentum_words :: proc(m:Momentum_Material) -> (string,string) {
	switch m {
	case .Grip: return "Grip","Bám"
	case .Slick: return "Slick","Trơn"
	case .Rough: return "Rough","Nhám"
	}
	return "",""
}

momentum_ink :: proc(m:Momentum_Material) -> rl.Color {
	if ui_high_contrast() { return LIGHT }
	switch m {
	case .Grip: return rl.Color{199,209,201,255}
	case .Slick: return rl.Color{149,220,222,255}
	case .Rough: return rl.Color{231,201,151,255}
	}
	return LIGHT
}

momentum_sign :: proc(v:f32) -> f32 { return 1 if v>0 else -1 }

// Input and actual velocity can disagree. The heel pose follows the travelled
// direction until it changes; coasting or tap jitter can't produce a skid.
momentum_skid :: proc(g:^Game) -> f32 {
	if g.momentum_id<=0 || (g.mode!=.Play && g.mode!=.Pause) || g.hero.ground<0 { return 0 }
	v:=g.hero.vx
	if abs(v)<32 || v*g.last_axis>=0 { return 0 }
	return momentum_sign(v)*clamp(abs(v)/SPEED,0.35,1)
}

// Metalwork sits behind silhouettes, traced as static bolted rings and beams
// without a flashing hub or a spoke animation competing with jump edges.
draw_momentum_backdrop :: proc(g:^Game) {
	if g.momentum_id<=0 || g.mode==.Momentum_Menu || g.mode==.Menu { return }
	vw:=render_view_at(ui_room_scroll(g))
	left:=f32(int(vw.left)-3)
	span:=f32(W+8)
	rl.DrawRectangleGradientV(i32(left),68,i32(span),632,rl.Color{14,25,39,233},rl.Color{20,35,45,246})
	for i in -1..=4 {
		x:=f32(164+i*527)
		if !render_x_seen(vw,x-182,x+334) { continue }
		// Pilings frame the chamber; their deep steel outline isn't a floor rail.
		block(x-11,60,22,654,MOMENTUM_IRON)
		line(x+8,60,x+8,714,2,alpha(MOMENTUM_STEEL,102))
		block(x-20,116,39,10,MOMENTUM_IRON)
		block(x-17,432,32,12,MOMENTUM_IRON)
		line(x+11,126,x+229,53,4,alpha(MOMENTUM_STEEL,91))
		line(x+11,432,x+229,372,7,MOMENTUM_IRON)
	}
	for center,j in ([3]Vec{{719,277},{1544,212},{2371,256}}) {
		if !render_x_seen(vw,center.x-178,center.x+178) { continue }
		r:=151-f32(j%2*22)
		rl.DrawCircleV(center,r-3,rl.Color{21,37,48,244})
		rl.DrawRing(center,r-11,r+3,0,360,52,rl.Color{33,52,64,255})
		rl.DrawRing(center,r-21,r-17,0,360,52,alpha(MOMENTUM_STEEL,153))
		for s in 0..<6 {
			a:=f32(s)*math.TAU/6+f32(j)*0.18
			v:=Vec{math.cos(a),math.sin(a)}
			rl.DrawLineEx(center+v*22,center+v*(r-22),8,MOMENTUM_IRON)
			rl.DrawCircleV(center+v*(r-6),3.2,alpha(MOMENTUM_STEEL,187))
		}
		rl.DrawCircleV(center,26,MOMENTUM_IRON)
		rl.DrawRing(center,15,18,0,360,24,alpha(MOMENTUM_STEEL,141))
	}
}

momentum_band :: proc(r:Rect,mat:Momentum_Material,vw:Render_View,anchor:f32) {
	if r.width<16 || r.height<13 || !render_x_seen(vw,r.x,r.x+r.width) { return }
	y:=r.y+7
	h:=min(14,r.height-7)
	if h<6 { return }
	block(r.x,y,r.width,h,MOMENTUM_DARK)
	mark:=momentum_mark(mat)
	ink:=momentum_ink(mat)
	min_x:=max(r.x+11,vw.left-18)
	max_x:=min(r.x+r.width-11,vw.right+18)
	x:=anchor+math.ceil((min_x-anchor)/27)*27
	for ; x<=max_x; x+=27 { ui.Draw_Momentum_Mark(mark,{x,y+h/2},min(7,h*0.46),ink) }
}

// Cut the material markings at spike toes and every original platform edge.
// The usual bright top lip is unchanged; graphics below it do not imply a bridge.
draw_momentum_surfaces :: proc(g:^Game,native_edge:bool=false) {
	if g.momentum_id<=0 || g.mode==.Momentum_Menu || g.mode==.Menu { return }
	vw:=render_view_at(ui_room_scroll(g))
	for t in g.level.tiles[:g.level.count] {
		b:=t.box
		if t.travel!=0 || b.height<=0 { continue }
		b.width=max(0,b.width-t.spikes)
		momentum_band(b,.Grip,vw,b.x+13)
		if native_edge && b.width>0 && render_x_seen(vw,b.x,b.x+b.width) { block(b.x,b.y,b.width,2,alpha(LIGHT,220)) }
	}
	for strip in g.momentum.strips[:g.momentum.count] {
		if strip.tile<0 || strip.tile>=g.level.count { continue }
		t:=g.level.tiles[strip.tile]
		b:=t.box
		if t.travel!=0 || b.height<=0 { continue }
		lo:=max(b.x,strip.left)
		hi:=min(b.x+b.width-t.spikes,strip.right)
		momentum_band({lo,b.y,hi-lo,b.height},strip.material,vw,lo+13)
	}
}

MOMENTUM_STATUS :: Rect{697,72,204,54}

draw_momentum_hud :: proc(g:^Game) {
	if g.momentum_id<=0 || (g.mode!=.Play && g.mode!=.Pause) { return }
	r:=MOMENTUM_STATUS
	if g.mode==.Pause { r.y=117 }
	m:=momentum_material(g)
	air:=g.hero.ground<0
	echo:=g.hero.ground>=ECHO_BASE && g.hero.ground<AUX_BASE
	en,vi:=momentum_words(m)
	c:=momentum_ink(m)
	if air { en,vi,c="Airborne","Trên không",LIGHT }
	else if echo { en,vi,c="Solid echo","Bóng rắn",LIGHT }
	rw_card(r,c,248)
	if !air && !echo { ui.Draw_Momentum_Mark(momentum_mark(m),{r.x+22,r.y+17},9,c) }
	else if echo { ui.Draw_Icon(.Continue,{r.x+22,r.y+17},7,c) }
	else { rl.DrawCircleLinesV({r.x+22,r.y+17},4,c) }
	ui_secondary(en,vi,r.x+40,r.y+9,153,1.65,LIGHT)
	dir:=i32(0)
	if abs(g.hero.vx)>=9 { dir=i32(momentum_sign(g.hero.vx)) }
	ui.Draw_Momentum_Direction({r.x+22,r.y+38},8.4,dir,LIGHT)
	if momentum_skid(g)!=0 { en,vi="Braking","Đang hãm" }
	else if dir>0 { en,vi="Moving right","Sang phải" }
	else if dir<0 { en,vi="Moving left","Sang trái" }
	else { en,vi="Still","Đứng yên" }
	ui_secondary(en,vi,r.x+40,r.y+30,153,1.61,LIGHT)
}
