package main

import rl "vendor:raylib"
import "core:math"

Mechanisms :: struct {
	shortcut, high_power: bool,
	pulse_again, beam_off: f32,
	repeated, pulses: int,
}

spike_rect :: proc(t:Tile) -> Rect {
	if t.spikes<=0 { return {0,0,0,0} }
	r:=t.box
	return {r.x+r.width-t.spikes,r.y-SPIKE_H,t.spikes,SPIKE_H}
}

pressure_pad :: proc() -> Rect { return {1044,519,38,7} }
pulse_pad :: proc() -> Rect { return {1472,435,51,9} }
shortcut_button :: proc() -> Rect { return {435,476,72,60} }
high_button :: proc() -> Rect { return {592,417,56,57} }
tile_active :: proc(g:^Game,i:int) -> bool {
	return (i!=g.level.high_ferry || g.mechanisms.high_power) && (g.devices.layout.crumble_count==0 || device_tile_live(g,i))
}

plate_holder :: proc(g:^Game) -> int {
	if g.stage != 2 { return -1 }
	pad:=pressure_pad()
	for e,i in g.bodies[:g.count] {
		feet:=Rect{e.box.x,e.box.y+e.box.height-5,e.box.width,6}
		if overlap(feet,pad) { return i }
	}
	return -1
}

extra_solids :: proc(g:^Game) -> [2]Rect {
	ret:[2]Rect
	if custom_physics(g) && !g.mechanisms.shortcut { ret[0]=g.level.editor_gate }
	if g.stage==1 && g.mechanisms.shortcut { ret[0]={266,575,130,24} }
	if g.stage==2 && plate_holder(g)<0 { ret[1]={1398,250,26,140} }
	return ret
}

schedule_pulse :: proc(g:^Game,i:int) {
	m:=&g.mechanisms
	m.pulses+=1
	m.beam_off=max(m.beam_off,g.time+0.82)
	g.bodies[i].pulse_due=g.time+2.0
	m.pulse_again=max(m.pulse_again,g.bodies[i].pulse_due)
}

update_mechanisms :: proc(g:^Game, cmd:Controls) {
	m:=&g.mechanisms
	m.pulse_again=0
	for &e in g.bodies[:g.count] {
		if e.pulse_due>0 && g.time>=e.pulse_due {
			e.pulse_due=0
			m.pulses+=1
			m.repeated+=1
			m.beam_off=g.time+0.82
		}
		m.pulse_again=max(m.pulse_again,e.pulse_due)
	}
	if !cmd.action { return }
	if g.stage==1 && overlap(g.hero.body,shortcut_button()) { m.shortcut=true }
	if g.stage==2 && g.hero.ground==1 { kill(g,.Ferry) }
	if g.stage==3 && overlap(g.hero.body,high_button()) { m.high_power=true }
}

beam_rect :: proc(g:^Game) -> Rect {
	if g.stage!=4 || g.time<g.mechanisms.beam_off ||
	   math.mod(g.time,2.35)>=0.92 { return {} }
	return beam_footprint(g)
}

beam_warning :: proc(g:^Game) -> bool {
	if g.stage!=4 { return false }
	phase:=math.mod(g.time,2.35)
	return phase>=2.05 && g.mechanisms.beam_off<=g.time+2.35-phase
}

beam_footprint :: proc(g:^Game) -> Rect {
	y:f32=414
	left:f32=1490
	right:f32=1612
	for e in g.bodies[:g.count] {
		b:=e.box
		if b.y<y+4 && b.y+b.height>y && b.x<right && b.x+b.width>left {
			left=max(left,b.x+b.width)
		}
	}
	return {left,y,max(0,right-left),4}
}

draw_mechanisms :: proc(g:^Game) {
	for r in extra_solids(g) {
		if r.width<=0 { continue }
		block(r.x,r.y,r.width,r.height,alpha(TEAL,165))
		if r.width>r.height { block(r.x,r.y,r.width,3,TEAL) }
		else {
			for i in 0..<int(r.height/13) {
				line(r.x,r.y+f32(i*13),r.x+r.width,r.y+f32(i*13+8),2,TEAL)
			}
		}
	}
	key:[96]u8
	switch g.stage {
	case 1:
		indicator(shortcut_button(),ui_interact_caption("UNLATCH BRIDGE",key[:]),g.mechanisms.shortcut)
	case 2:
		indicator(pressure_pad(),"ECHO PLATE",plate_holder(g)>=0)
		f:=g.level.tiles[1].box
		indicator({f.x+32,f.y-5,f.width-64,5},ui_interact_caption("LEAVE RIDING ECHO",key[:]),true)
	case 3:
		indicator(high_button(),ui_interact_caption("HIGH FERRY",key[:]),g.mechanisms.high_power)
	case 4:
		indicator(pulse_pad(),"2S PULSE ECHO",g.mechanisms.pulse_again>0)
		b:=beam_rect(g)
		block(1606,406,6,20,HOT)
		if b.width>0 {
			block(b.x,b.y-5,b.width,14,alpha(HOT,65))
			block(b.x,b.y,b.width,b.height,HOT)
			rl.DrawCircle(i32(b.x),i32(b.y+2),4,GOLD)
		} else if beam_warning(g) {
			q:=beam_footprint(g)
			for i in 0..<int((q.width+9)/10) {
				x:=q.x+f32(i*10)
				block(x,q.y,min(4,q.x+q.width-x),q.height,GOLD)
			}
			rl.DrawCircle(i32(q.x+q.width),i32(q.y+2),8,alpha(HOT,160))
		}
	}
}

// Hazard outlines use precisely the same rectangles as hazard_kind.
draw_trap_bounds :: proc(g:^Game) {
	for t in g.level.tiles[:g.level.count] {
		b:=spike_rect(t)
		if b.width<=0 { continue }
		rl.DrawRectangleLinesEx(b,1,alpha(HOT,216))
		for i in 0..<int(b.width/12) {
			block(b.x+f32(i*12+3),b.y+2,4,2,alpha(LIGHT,120))
		}
	}
	if !g.debug_hitboxes { return }
	boxes:=room_solids(g)
	for b in boxes {
		if b.width>0 { rl.DrawRectangleLinesEx(b,1,alpha(TEAL,185)) }
	}
	b:=beam_rect(g)
	if b.width>0 { rl.DrawRectangleLinesEx(b,1,LIGHT) }
	line(g.scroll,H-12-SPIKE_H,g.scroll+W,H-12-SPIKE_H,2,HOT)
	rl.DrawRectangleLinesEx(g.hero.body,1.5,LIGHT)
}

indicator :: proc(r:Rect, name:string, lit:bool) {
	c:=TEAL if lit else GOLD
	line(r.x,r.y+r.height,r.x+r.width,r.y+r.height,3,c)
	block(r.x+r.width/2-3,r.y+r.height-12,6,8,c)
	center_text(name,r.x+r.width/2,r.y-23,1.15,c)
}

exit_hint :: proc(g:^Game) -> string {
	if abs(g.hero.body.x-g.level.portal.x)>185 { return "" }
	teasers:=[ROOM_COUNT]string{"NEXT / BRIDGE SWITCH","NEXT / FERRY AND PLATE","NEXT / TWO ROUTES","NEXT / TIMED BEAM","FINAL / KEEP YOUR ECHOES"}
	return teasers[g.stage]
}

draw_clue :: proc(g:^Game) {
	if g.stage==0 {
		if g.count==0 {
			for i in 0..<3 {
				x:=351+f32(i*13)
				y:=533+3*math.sin(g.time*5+f32(i)*0.8)
				line(x,y,x+4,y+4,1.5,GOLD)
				line(x+4,y+4,x,y+8,1.5,GOLD)
			}
		} else {
			e:=g.bodies[0].box
			x,y:=e.x+e.width/2,e.y-6
			for i in 0..<10 {
				t:=f32(i)/10
				rl.DrawCircle(i32(x+(490-x)*t),i32(y-92*t-22*math.sin(t*math.PI)),1.6,alpha(GOLD,180))
			}
		}
	}
	p:=g.level.portal
	hint:=exit_hint(g)
	if hint!="" { center_text(hint,p.x,p.y-70,1.35,GOLD) }
}
