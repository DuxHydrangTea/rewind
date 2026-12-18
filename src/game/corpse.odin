package game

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

echo_support :: proc(g:^Game) -> int {
	i:=g.hero.ground-ECHO_BASE
	if i>=0 && i<g.count { return i }
	b:=g.hero.body
	invert:=g.annex_id>0 && annex_inversion_for(g,b)
	for e,j in g.bodies[:g.count] {
		if !(b.x<e.box.x+e.box.width && e.box.x<b.x+b.width) { continue }
		distance:=b.y-(e.box.y+e.box.height) if invert else b.y+b.height-e.box.y
		if abs(distance)<0.55 { return j }
	}
	return -1
}

echo_retirement :: proc(g:^Game) -> int {
	held:=echo_support(g)
	for e,i in g.bodies[:g.count] {
		if i==held || (g.annex_id==3 && e.number==g.annex.mirror_serial) { continue }
		return i
	}
	return -1
}

leave_echo :: proc(g: ^Game) {
	if g.count==MAX_BODIES {
		i:=echo_retirement(g)
		assert(i>=0) // At most two protected bodies in a twelve-slot ledger.
		g.fading,g.fade,g.echo_alert=g.bodies[i],0.48,1.20
		for j in i+1..<g.count {
			g.bodies[j-1]=g.bodies[j]
			g.devices.carry_seen[j-1]=g.devices.carry_seen[j]
		}
		ground:=g.hero.ground-ECHO_BASE
		if ground>i && ground<g.count { g.hero.ground-=1 }
		g.count-=1
	}
	b := g.hero.body
	g.serial += 1
	ride:=-1
	if g.stage==2 && g.hero.ground==1 && g.wind_id==0 { ride=1 }
	if g.devices.layout.belt_count>0 { if belt:=device_belt_rider(g,g.hero); belt!=-1 { ride=belt } }
	pulse:=g.stage==4 && overlap(b,pulse_pad())
	g.bodies[g.count]={b,b.x,g.hero.face,g.serial,ride,pulse,0}
	g.devices.carry_seen[g.count]=0
	g.count+=1
	if pulse { schedule_pulse(g,g.count-1) }
}

nudge :: proc(g: ^Game, id: int, dx: f32) {
	e := &g.bodies[id]
	next := e.box
	next.x = clamp(next.x+dx*0.28,e.anchor-MAX_PUSH,e.anchor+MAX_PUSH)
	if g.rhythm.layout.group_count>0 && rhythm_solid_overlap(g,next) { return }
	if g.trace.layout.gate_count>0 {
		for box in trace_solid_boxes(g) { if overlap(next,box) { return } }
	}
	for t,i in g.level.tiles[:g.level.count] {
		if overlap(next,t.box) && (g.devices.layout.crumble_count==0 || device_tile_live(g,i)) { return }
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
