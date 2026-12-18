package main

import "core:math"
import rl "vendor:raylib"

// The death frame is the collider: no snapping to the grid or falling.
// Deliberate Shift-shoves can move the echo +/- 12 px; it never slides.
Corpse :: struct {
	box: Rect,
	anchor, face: f32,
	number, ferry: int,
	pulse: bool,
	pulse_due: f32,
}

leave_echo :: proc(g: ^Game) {
	if g.count == MAX_BODIES {
		g.fading, g.fade = g.bodies[0], 0.48
		for i in 1..<MAX_BODIES { g.bodies[i-1] = g.bodies[i] }
		g.count -= 1
	}
	b := g.hero.body
	g.serial += 1
	ride:=-1
	if g.stage==2 && g.hero.ground==1 { ride=1 }
	pulse:=g.stage==4 && overlap(b,pulse_pad())
	g.bodies[g.count]={b,b.x,g.hero.face,g.serial,ride,pulse,0}
	g.count+=1
	if pulse { schedule_pulse(g,g.count-1) }
}

nudge :: proc(g: ^Game, id: int, dx: f32) {
	e := &g.bodies[id]
	next := e.box
	next.x = clamp(next.x+dx*0.28,e.anchor-MAX_PUSH,e.anchor+MAX_PUSH)
	for t in g.level.tiles[:g.level.count] {
		if overlap(next,t.box) { return }
	}
	for other,i in g.bodies[:g.count] {
		if id != i && overlap(next,other.box) { return }
	}
	e.box = next
}

draw_echo :: proc(e:Corpse, now,fade:f32) {
	b:=e.box
	x,y:=b.x,b.y
	cx:=x+b.width/2
	a:=(175+25*math.sin(now*4+f32(e.number)))*fade
	rl.DrawCircleGradient({cx,y+PH/2},56,alpha(TEAL,49*fade),alpha(TEAL,0))
	rl.DrawRectangleRounded(b,0.38,4,alpha(TEAL,a*0.66))
	rl.DrawRectangleRounded({x+5,y+8,26,13},0.5,4,alpha(INK,a))
	for i in 0..<2 { block(cx+e.face*4+f32(i*8-6),y+11,3,6,alpha(TEAL,a)) }
	block(x,y,PW,3,alpha(TEAL,255*fade))
	for i in 0..<5 {
		block(x,y+6+f32(i*9),2,4,alpha(TEAL,a))
		block(x+PW-2,y+6+f32(i*9),2,4,alpha(TEAL,a))
	}
	line(cx-5,y+34,cx,y+29,2,alpha(LIGHT,a))
	line(cx,y+29,cx+5,y+34,2,alpha(LIGHT,a))
	rl.DrawCircle(i32(cx),i32(y-17),13,alpha(INK,222*fade))
	number(e.number,cx-5,y-24,2,alpha(TEAL,255*fade))
}
