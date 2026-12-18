package game

import rl "vendor:raylib"

UI_HINTS :: [5][3]string{
	{"The first high ledge is taller than your best jump.","The thorns leave something solid after the rewind.","Leave an echo at the foot of the high ledge, then jump from its head."},
	{"A nearby switch can change the path between platforms.","Interact with the bridge switch; it stays open after a rewind.","Cross to the switch and unlatch it before using the red patch to raise an echo."},
	{"The ferry can carry more than the player.","Interact aboard the ferry to leave a riding echo. A second echo can hold a plate.","Leave an echo on the plate by the red patch so the gate stays open as you climb."},
	{"Look for another route before spending a life on the lower path.","The upper ferry is locked until you interact with its switch.","Unlatch the upper ferry from the low platform, then jump aboard as it passes."},
	{"Read the beam and the floor plates as two different timing signals.","A solid echo blocks the beam. The pulse plate powers a delayed second break.","Leave an echo at the beam or on the pulse plate. Cross during the safe interval."},
}
UI_ANNEX_HINTS :: [3][3]string{
	{"The hoist responds to weight, not time spent waiting.","The darker square is the imprint marker. It accepts Interact.","Leave an echo on the marker, then ride the counterweight lift."},
	{"Two terminals need a single conductive bridge.","The lever can move an echo on the rail. You can jump up through that echo.","Imprint once, shift that echo between the terminals, then land on it from above."},
	{"The exit is back at the start. Find out what it needs first.","An echo at the mirror feeds the boost and upside-down field.","Reach the ceiling relay, then reuse the same echo as a bridge on the way back."},
}
UI_GENERIC_HINTS :: [3]string{
	"Look at the barriers and any moving platforms before jumping.",
	"Watch one full movement or hazard cycle. Echoes can hold devices and bridge gaps.",
	"Use practice. Leave one echo on a device or just under the ledge, then jump from it.",
}

ui_alt_hints: [16][3]string
ui_register_room_hints :: proc(annex_id:int, hints:[3]string) {
	if annex_id<=0 || annex_id>=len(ui_alt_hints) { return }
	ui_alt_hints[annex_id]=hints
}

ui_hint_text :: proc(g:^Game, depth:int) -> string {
	if g.momentum_id>0 { return momentum_tip(g.momentum_id-MOMENTUM_FIRST+1,false) }
	if g.ferry_id>0 { return dispatch_hint(g.ferry_id-FERRY_FIRST+1,false) }
	if g.trace_id>0 { tips:=TRACE_HINTS_EN; return tips[clamp(g.trace_id,1,len(tips))-1] }
	if g.wind_id>0 { return station_hint_tier(g.wind_id,depth,false) }
	if g.water_id>0 { return water_hint_tier(depth,false) }
	if g.cable_id>0 { hints:=CABLE_HINT_EN; return hints[clamp(g.cable_id,1,CABLE_ROOMS)-1] }
	if g.rhythm_id>0 { hints:=RHYTHM_HINT_EN; return hints[clamp(g.rhythm_id,1,RHYTHM_COUNT)-1] }
	if depth<1 { return "" }
	i:=clamp(depth-1,0,2)
	if g.annex_id>0 && g.annex_id<len(ui_alt_hints) && ui_alt_hints[g.annex_id][i]!="" {
		return ui_alt_hints[g.annex_id][i]
	}
	fallback:=UI_GENERIC_HINTS
	if g.annex_id>0 && g.annex_id<=len(UI_ANNEX_HINTS) {
		hints:=UI_ANNEX_HINTS
		return hints[g.annex_id-1][i]
	}
	if g.annex_id>0 || custom_physics(g) || g.stage<0 || g.stage>=len(UI_HINTS) { return fallback[i] }
	hints:=UI_HINTS
	return hints[g.stage][i]
}

ui_hint_depth,ui_hint_room,ui_hint_annex,ui_hint_remix,ui_hint_wind,ui_hint_water,ui_hint_rhythm,ui_hint_cable,ui_hint_trace,ui_hint_momentum,ui_hint_ferry: int
ui_hint_time: f32
ui_hint_tick :: proc(g:^Game, pressed:bool, dt:f32) {
	if g.stage!=ui_hint_room || g.annex_id!=ui_hint_annex || g.remix_id!=ui_hint_remix || g.wind_id!=ui_hint_wind || g.water_id!=ui_hint_water || g.rhythm_id!=ui_hint_rhythm || g.cable_id!=ui_hint_cable || g.trace_id!=ui_hint_trace || g.momentum_id!=ui_hint_momentum || g.ferry_id!=ui_hint_ferry {
		ui_hint_room,ui_hint_annex,ui_hint_remix,ui_hint_wind,ui_hint_water,ui_hint_rhythm,ui_hint_cable,ui_hint_trace,ui_hint_momentum,ui_hint_ferry=g.stage,g.annex_id,g.remix_id,g.wind_id,g.water_id,g.rhythm_id,g.cable_id,g.trace_id,g.momentum_id,g.ferry_id
		ui_hint_depth,ui_hint_time=0,0
	}
	if pressed && g.mode==.Play {
		ui_hint_depth=1 if g.momentum_id>0 || g.ferry_id>0 else ui_hint_depth%3+1
		ui_hint_time=6
	}
	ui_hint_time=max(0,ui_hint_time-dt)
}

UI_Arc :: struct { points:[32]Vec, count:int, unsafe, landed: bool }

ui_jump_trace :: proc(g:^Game, axis:f32) -> UI_Arc {
	if g.hero.ground==GROUND_AIR && g.hero.grace<=STEP { return {} }
	sim:=g^
	sim.rec=nil
	out:UI_Arc
	for i in 0..<124 {
		sim.time+=STEP
		sim.ticks+=1
		move_ferry(&sim)
		if sim.trace.layout.zone_count>0 { trace_step(&sim,{}) }
		device_step(&sim)
		if sim.water.layout.basin_count>0 { water_step(&sim,{}) }
		if sim.rhythm.layout.group_count>0 { rhythm_step(&sim,{}) }
		if sim.annex_id>0 { annex_tick(&sim,{}) }
		else if !custom_physics(&sim) && sim.remix_id==0 && sim.wind_id==0 && sim.water_id==0 && sim.rhythm_id==0 && sim.trace_id==0 && sim.momentum_id==0 && sim.ferry_id==0 { update_mechanisms(&sim,{}) }
		advance_player(&sim,return_command(&sim,{axis=axis,jump=i==0,held=true}))
		if sim.annex_id>0 { annex_post(&sim) }
		if sim.water.layout.basin_count>0 { water_air_step(&sim) }
		out.unsafe=(sim.water.layout.basin_count>0 && sim.mode!=.Play) || hazard_kind(&sim,sim.hero.body)!=.None
		out.landed=sim.hero.ground>=0 && i>0
		if i%4==0 || out.unsafe || out.landed {
			if out.count>=len(out.points) { break }
			b:=sim.hero.body
			out.points[out.count]={b.x+b.width/2,b.y if sim.annex_id>0 && sim.annex.inverted else b.y+b.height}
			out.count+=1
		}
		if out.unsafe || out.landed { break }
	}
	return out
}

ui_assist_world :: proc(g:^Game) {
	ui_contrast_world(g)
	ui_return_marker(g)
	if g.mode!=.Play || g.difficulty!=.Assist || !ui_settings().jump_guide || ui_settings_open { return }
	dir:=f32(1) if g.hero.face>=0 else -1
	arc:=ui_jump_trace(g,dir)
	for i in 0..<arc.count {
		p:=arc.points[i]
		rl.DrawCircleV(p,2.2,alpha(LIGHT,163))
	}
	if arc.count==0 { return }
	p:=arc.points[arc.count-1]
	c:=HOT if arc.unsafe else TEAL
	rl.DrawRing(p,6,8,0,360,16,c)
	if arc.unsafe {
		line(p.x-5,p.y-5,p.x+5,p.y+5,2,c)
		line(p.x-5,p.y+5,p.x+5,p.y-5,2,c)
	}
}

UI_Feet :: enum {Stone,Echo,Ferry}
ui_landing_kind :: proc(g:^Game,support:int) -> UI_Feet {
	if support>=ECHO_BASE && support<AUX_BASE { return .Echo }
	if g.annex_id==1 && support==ANNEX_BASE { return .Ferry }
	if support>=0 && support<g.level.count && g.level.tiles[support].travel>0 { return .Ferry }
	return .Stone
}

ui_feet: struct {kind:UI_Feet, time, strength, rise:f32, room, annex:int, position:Vec}
ui_land :: proc(g:^Game, support:int, impact:f32) {
	if editor_verifying || !rl.IsWindowReady() || impact<55 { return }
	b:=g.hero.body
	inverted:=g.annex_id>0 && g.annex.inverted
	rise:=f32(1) if inverted else -1
	ui_feet={ui_landing_kind(g,support),0.22,clamp(impact/430,0.25,1),rise,g.stage,g.annex_id,
		{b.x+b.width/2,b.y if inverted else b.y+b.height}}
	ui_sound_touch(ui_feet.kind)
}

ui_landing_draw :: proc(g:^Game) {
	if ui_feet.time<=0 || g.mode!=.Play || g.stage!=ui_feet.room || g.annex_id!=ui_feet.annex { return }
	p:=ui_feet.position-Vec{g.scroll,0}
	a:=255*clamp(ui_feet.time/0.22,0,1)
	w:=12*ui_feet.strength
	if !ui_reduce_motion() { w+=(1-a/255)*18 }
	switch ui_feet.kind {
	case .Stone:
		for i in 1..=3 { block(p.x-f32(i)*w/2,p.y+f32(i)*2*ui_feet.rise,4,3,alpha(LIGHT,a)) }
		for i in 1..=3 { block(p.x+f32(i)*w/2,p.y+f32(i)*2*ui_feet.rise,4,3,alpha(LIGHT,a)) }
	case .Echo:
		angle:=f32(0) if ui_feet.rise>0 else 180
		rl.DrawRing(p,w,w+2,angle,angle+180,16,alpha(TEAL,a))
	case .Ferry:
		line(p.x-w,p.y+6*ui_feet.rise,p.x-4,p.y+ui_feet.rise,2,alpha(GOLD,a))
		line(p.x+w,p.y+6*ui_feet.rise,p.x+4,p.y+ui_feet.rise,2,alpha(GOLD,a))
	}
	ui_feet.time=max(0,ui_feet.time-rl.GetFrameTime())
}

ui_cause_text :: proc(kind:Death_Kind) -> string {
	#partial switch kind {
	case .Thorns: return "THORNS"
	case .Laser: return "LASER"
	case .Void: return "FALL"
	case .Ferry: return "FERRY ECHO"
	case .Belt: return "CONVEYOR ECHO"
	case .Drown: return "OUT OF AIR"
	case .Water: return "FLOATING ECHO"
	case .Rhythm: return "BRAKE ECHO"
	case .Cable: return "SELECTOR ECHO"
	case .Annex: return "CHAMBER TRAP"
	}
	return "ECHO LEFT"
}

ui_cause :: proc(g:^Game, cause:Death_Kind) {
	g.death_kind=cause
}

ui_cause_notice: struct {session:uintptr, room,annex,serial:int, remaining:f32}

ui_cause_draw :: proc(g:^Game) {
	n:=&ui_cause_notice
	if g.mode!=.Rewinding && g.mode!=.Play { return }
	if n.session!=uintptr(g) || n.room!=g.stage || n.annex!=g.annex_id || g.serial<n.serial {
		n^={uintptr(g),g.stage,g.annex_id,0,0}
	}
	if g.serial!=n.serial {
		n.serial=g.serial
		n.remaining=0.34
	}
	if n.remaining<=0 { return }
	n.remaining=max(0,n.remaining-rl.GetFrameTime())
	rw_card({505,112,270,48},HOT,247)
	x:f32=532
	y:f32=136
	switch g.death_kind {
	case .Thorns: rl.DrawTriangle({x-9,y+8},{x+9,y+8},{x,y-9},HOT)
	case .Laser: line(x-10,y,x+10,y,3,HOT); line(x-9,y+5,x+9,y+5,1,LIGHT)
	case .Void: line(x-7,y,x,y+7,2,HOT); line(x,y+7,x+7,y,2,HOT); line(x,y-8,x,y+7,2,HOT)
	case .Ferry,.Belt,.Water,.Rhythm,.Cable: block(x-10,y-8,20,5,GOLD); line(x-10,y+5,x+10,y+5,2,TEAL)
	case .Drown: rl.DrawRing({x,y},4,8,0,360,16,HOT); line(x-7,y+7,x+7,y-7,2,LIGHT)
	case .Annex: rw_brackets({x-8,y-8,16,16},HOT)
	case .None: rl.DrawRing({x,y},5,8,0,360,16,HOT)
	}
	ui_label(ui_cause_text(g.death_kind),ui_cause_vi(g.death_kind),555,129,1.75,LIGHT)
}

ui_assist_hud :: proc(g:^Game) {
	if ui_settings_open { return }
	ui_landing_draw(g)
	ui_cause_draw(g)
	ui_context_controls(g)
	if g.mode!=.Play { return }
	s:=ui_settings()
	if ui_hint_time>0 {
		rw_card({178,590,924,86},GOLD,247)
		if g.momentum_id>0 || g.ferry_id>0 { ui_label("Room hint","Gợi ý phòng",206,607,1.6,GOLD) }
		else {
			number(ui_hint_depth,215,607,1.6,GOLD)
			ui_label("/ 3  OPTIONAL HINT","/ 3  GỢI Ý TÙY CHỌN",231,607,1.55,GOLD)
		}
		ui_copy(ui_hint_text(g,ui_hint_depth),ui_hint_vi(g,ui_hint_depth),206,637,20,LIGHT)
	} else {
		buf:[20]u8
		key:=ui_input_label(.Hint,buf[:])
		if g.ferry_id>0 {
			ui_copy(key,key,1000,206,16,GOLD)
			ui_copy("Room hint","Gợi ý phòng",1062,206,16,LIGHT)
		} else if g.wind_id>0 {
			ui_copy(key,key,694,84,16,GOLD)
			ui_copy("Room hint","Gợi ý phòng",764,84,16,LIGHT)
		} else {
			ui_copy(key,key,997,77,17,GOLD)
			ui_copy("Optional hint","Gợi ý tùy chọn",1103,77,17,LIGHT)
		}
	}
	if g.difficulty==.Assist && s.jump_guide {
		ui_copy("Held jump preview","Đường nhảy khi giữ nút",49,129 if ui_large_hud() else 111,16,TEAL)
	}
}

ui_high_rail :: proc(r:Rect, echo:bool) {
	if !ui_high_contrast() { return }
	if echo {
		block(r.x,r.y,r.width,3,LIGHT)
		for i in 1..=3 {
			x:=r.x+f32(i)*r.width/4
			line(x-2,r.y+3,x+1,r.y+10,1.5,TEAL)
		}
	} else {
		rw_brackets(r,LIGHT)
	}
}

ui_contrast_world :: proc(g:^Game) {
	if !ui_high_contrast() { return }
	for t in g.level.tiles[:g.level.count] {
		r:=spike_rect(t)
		if r.width<=0 { continue }
		ui_draw_hazard_stripes(r)
	}
	b:=beam_rect(g)
	if b.width>0 {
		block(b.x,b.y-3,b.width,10,HOT)
		for i in 0..<max(1,int(b.width/8)) { block(b.x+f32(i)*8,b.y,4,4,LIGHT) }
	}
}

ui_return_marker :: proc(g:^Game) {
	if g.mode!=.Play || g.return_landing_time<=0 || g.hero.ground>=0 { return }
	r,ok:=landing_hint(g,g.hero)
	if !ok { return }
	x:=r.x+r.width/2
	y:=r.y+r.height
	rw_march({x-24,y},{x+24,y},2,TEAL)
	line(x-24,y,x-24,y-6,2,TEAL)
	line(x+24,y,x+24,y-6,2,TEAL)
	w:f32=204
	rw_card({x-w/2,y-41,w,24},TEAL,224)
	ui_label("POSSIBLE LANDING","CHỖ CÓ THỂ ĐÁP",x-86,y-35,1.25,LIGHT)
}

ui_draw_hazard_stripes :: proc(r:Rect) {
	if r.width<=0 { return }
	for i in 0..<max(1,int(r.width/14)) {
		x:=r.x+f32(i)*14+4
		line(x,r.y+r.height-2,min(r.x+r.width,x+5),r.y+3,1.8,LIGHT)
	}
	line(r.x,r.y+r.height,r.x+r.width,r.y+r.height,2,HOT)
}
