package game

import geometry "../geometry"

Player :: struct {
	body: Rect,
	vy, face, grace, buffer, squash, stride: f32,
	ground: int,
	vx: f32, // only explicit Momentum rooms integrate horizontal velocity
	inertia: bool,
}

spawn :: proc(g: ^Game) {
	g.hero = checkpoint_player(g)
	g.mode = .Play
}

// X resolution cannot change Y; Y resolution cannot change X. This
// prefilter retains the original enumeration and tests the live other axis.
x_candidate :: proc(p:^Player,b:Rect) -> bool { return geometry.X_Candidate(hitbox(p.body),hitbox(b)) }
y_candidate :: proc(p:^Player,b:Rect) -> bool { return geometry.Y_Candidate(hitbox(p.body),hitbox(b)) }

solve_x :: proc(p:^Player, target:Rect, dx:f32) {
	p.body.x=geometry.Resolve_X(hitbox(p.body),hitbox(target),dx)
}

solve_y :: proc(p:^Player, target:Rect, id:int) {
	y,contact:=geometry.Resolve_Y(hitbox(p.body),hitbox(target),p.vy)
	if contact==.None { return }
	p.body.y=y
	if contact==.Top {
		p.ground=id
		if p.vy>260 { p.squash=0.23 }
	}
	p.vy=0
}

room_solids :: proc(g:^Game) -> [TRACE_BASE+TRACE_GATES]Rect {
	out:[TRACE_BASE+TRACE_GATES]Rect
	for t,i in g.level.tiles[:g.level.count] { if tile_active(g,i) { out[i]=t.box } }
	for e,i in g.bodies[:g.count] { out[ECHO_BASE+i]=e.box }
	for b,i in extra_solids(g) { out[AUX_BASE+i]=b }
	if g.annex_id>0 {
		for b,i in annex_solids(g) { if i<MAX_ANNEX_SOLIDS { out[ANNEX_BASE+i]=b } }
	}
	if g.rhythm.layout.group_count>0 {
		for b,i in rhythm_solid_boxes(g) { out[RHYTHM_BASE+i]=b }
	}
	if g.trace.layout.gate_count>0 {
		for b,i in trace_solid_boxes(g) { out[TRACE_BASE+i]=b }
	}
	return out
}

corner_tweak :: proc(p:Player, pre_y:f32, boxes:[]Rect) -> f32 {
	if p.vy>=0 { return 0 }
	dx:f32
	for b in boxes {
		if overlap(p.body,b) && b.y+b.height<=pre_y+0.01 {
			left:=b.x-(p.body.x+p.body.width)
			right:=b.x+b.width-p.body.x
			dx=left if abs(left)<abs(right) else right
			break
		}
	}
	if dx==0 || abs(dx)>HEAD_CORNER { return 0 }
	probe:=p.body
	probe.x+=dx
	for b in boxes { if overlap(probe,b) { return 0 } }
	probe.y=pre_y
	for b in boxes { if overlap(probe,b) { return 0 } }
	return dx
}

advance_player :: proc(g: ^Game, cmd: Controls) {
	if g.annex_id>0 && annex_adv(g,cmd) { return }
	p := &g.hero
	traction_dx:f32
	if g.momentum_id>0 { traction_dx=momentum_horizontal(g,cmd.axis) }
	if p.ground != GROUND_AIR { p.grace = COYOTE }
	else { p.grace = max(0, p.grace - STEP) }
	if cmd.jump { p.buffer = BUFFER }
	else { p.buffer = max(0,p.buffer - STEP) }
	if p.buffer > 0 && p.grace > 0 {
		if g.challenge.id!=0 { g.challenge.jumps+=1 }
		if g.pack!=nil { g.pack_jumps+=1 }
		p.grace,p.buffer,p.vy,p.squash = 0,0,-JUMP,-0.16
		p.ground = GROUND_AIR
	}
	if !cmd.held && p.vy < -255 { p.vy = -255 }
	wind:=Vec{}
	if g.devices.layout.wind_count>0 && p.ground==GROUND_AIR { wind=device_wind(g,p.body) }
	factor:=f32(1)
	water_force:Vec
	deep:=false
	if g.water.layout.basin_count>0 { factor,water_force,deep=water_motion(g,p.body) }
	if deep {
		lift:=f32(-700) if cmd.held else 0
		p.vy=clamp((p.vy+(260+water_force.y+lift)*STEP)*0.985,-180,195)
	} else {
		p.vy = min(p.vy+(GRAVITY+wind.y)*STEP,FALL_LIMIT)
	}
	p.squash *= 0.91
	if cmd.axis != 0 { p.face = cmd.axis }
	if p.ground != GROUND_AIR { p.stride += abs(cmd.axis)*STEP*16 }
	dx := cmd.axis*SPEED*STEP
	if g.momentum_id>0 { dx=traction_dx }
	if factor!=1 { dx*=factor; dx+=water_force.x*STEP }
	if g.devices.layout.belt_count>0 { dx+=(wind.x+device_belt_speed(g,p^))*STEP }
	else if g.devices.layout.wind_count>0 { dx+=wind.x*STEP }
	if cable_station(g) && g.cable.drift_ticks>0 { dx=cable_horizontal(g,dx) }
	intended_x:=p.body.x+dx
	p.body.x = clamp(intended_x,0,g.level.width-PW)
	if dx!=0 || cmd.push {
		for tile,i in g.level.tiles[:g.level.count] { if x_candidate(p,tile.box) && tile_active(g,i) { solve_x(p,tile.box,dx) } }
		for echo,i in g.bodies[:g.count] {
			if !x_candidate(p,echo.box) { continue }
			if cmd.push && p.ground>=0 && overlap(p.body,echo.box) { nudge(g,i,dx) }
			solve_x(p,g.bodies[i].box,dx)
		}
	}
	// Nudge can move an echo off the pressure plate; sample dynamic solids
	// after that side effect, just as the original ordered solver did.
	aux := extra_solids(g)
	if dx!=0 { for box in aux { if x_candidate(p,box) { solve_x(p,box,dx) } } }
	if g.rhythm.layout.group_count>0 && dx!=0 {
		for box in rhythm_solid_boxes(g) { if x_candidate(p,box) { solve_x(p,box,dx) } }
	}
	if g.trace.layout.gate_count>0 && dx!=0 {
		for box in trace_solid_boxes(g) { if x_candidate(p,box) { solve_x(p,box,dx) } }
	}
	if g.momentum_id>0 && p.body.x!=intended_x { p.vx=0 }
	p.ground = GROUND_AIR
	pre_y:=p.body.y
	p.body.y += p.vy*STEP
	if p.vy<0 {
		boxes:=room_solids(g)
		q:=p.body
		q.x+=corner_tweak(p^,pre_y,boxes[:])
		if q.x>=0 && q.x+PW<=g.level.width && hazard_kind(g,q)==.None { p.body.x=q.x }
	}
	for tile,i in g.level.tiles[:g.level.count] { if y_candidate(p,tile.box) && tile_active(g,i) { solve_y(p,tile.box,i) } }
	for echo,i in g.bodies[:g.count] { if y_candidate(p,echo.box) { solve_y(p,echo.box,ECHO_BASE+i) } }
	for box,i in aux { if y_candidate(p,box) { solve_y(p,box,AUX_BASE+i) } }
	if g.rhythm.layout.group_count>0 {
		for box,i in rhythm_solid_boxes(g) { if y_candidate(p,box) { solve_y(p,box,RHYTHM_BASE+i) } }
	}
	if g.trace.layout.gate_count>0 {
		for box,i in trace_solid_boxes(g) { if y_candidate(p,box) { solve_y(p,box,TRACE_BASE+i) } }
	}
	if g.stage==3 && p.ground==3 && g.serial==1 && g.mechanisms.high_power { g.route_high=true }
}
