package game

restart :: proc(g: ^Game) {
	g.practice=false
	load_room(g,0)
}

begin_practice :: proc(g:^Game, room:int) {
	g.practice=true
	load_room(g, clamp(room,0,g.unlocked))
}

water_drill_available :: proc(g:^Game) -> bool {
	if g.water_id<=0 || g.level.checkpoint<=0 || g.checkpoint_drill { return false }
	p:=safe_beacon(g)
	return p.ground==g.level.checkpoint && past_clear(g,p) &&
	       water_restore_clear(g,p,-1) && water_valve_near(g,p.body)>=0
}

begin_checkpoint_drill :: proc(g,saved:^Game) -> bool {
	if g.mode!=.Pause || g.pack!=nil || (g.practice && g.water_id==0) || g.annex_id!=0 || g.remix_id!=0 || g.editor_room!=0 || g.wind_id!=0 || g.challenge.id!=0 { return false }
	p:=safe_beacon(g)
	if !past_clear(g,p) { return false }
	if g.water_id>0 && !water_drill_available(g) { return false }
	saved^=g^
	reset_checkpoint_drill(g,saved)
	return true
}

reset_checkpoint_drill :: proc(g,saved:^Game) {
	g^=saved^
	g.rec=nil
	g.practice,g.checkpoint_drill,g.mode=true,true,.Play
	g.hero=safe_beacon(g)
	if g.water.layout.basin_count>0 { g.water.air=WATER_AIR_TICKS }
	g.history_at,g.history_count=0,0
	g.death_seen=false
	g.return_axis,g.return_timer,g.return_landing_time=0,0,0
	g.beacon_notice=0
	g.scroll=clamp(g.hero.body.x-420,0,max(0,g.level.width-W))
}

end_checkpoint_drill :: proc(g,saved:^Game) {
	if g.checkpoint_drill { g^=saved^ }
}

launch_annex :: proc(g:^Game,id:int) {
	g.rec=nil
	g.practice=true
	load_room(g,0)
	g.annex_id=clamp(id,1,annex_count)
	annex_load(g,g.annex_id)
}

launch_editor_game :: proc(g:^Game) {
	saved:=new(Game)
	defer free(saved)
	saved^=g^
	g.rec=nil
	g.practice=true
	load_room(g,0)
	g.editor_room=1
	if !editor_load(g) { g^=saved^ }
}

life_limit :: proc(d:Difficulty) -> int {
	switch d {
	case .Assist: return 7
	case .Standard: return LIVES
	case .Hard: return 3
	}
	return LIVES
}

kill :: proc(g:^Game, kind: Death_Kind=.None) {
	if g.mode!=.Play || (g.death_seen && g.death_tick==g.ticks) { return }
	g.death_seen,g.death_tick=true,g.ticks
	g.return_landing_time=0
	g.death_kind=kind
	g.return_timer,g.return_axis=0,g.last_axis
	// Commit world changes before checking where the survivor can return.
	if g.trace.layout.zone_count>0 { trace_capture(g) }
	leave_echo(g)
	if g.annex_id>0 { annex_echo(g) }
	if cable_station(g) { cable_refresh(g) }
	if g.rec!=nil { record_death(g.rec,g) }
	if !g.practice { g.lives=max(0,g.lives-1) }
	start_rewind(g)
}

step :: proc(g: ^Game, cmd: Controls) {
	if g.mode==.Pause || g.mode==.Practice_Menu || g.mode==.Annex_Menu || g.mode==.Wind_Menu || g.mode==.Water_Menu || g.mode==.Pack_Menu || g.mode==.Rhythm_Menu || g.mode==.Cable_Menu || g.mode==.Trace_Menu || g.mode==.Momentum_Menu || g.mode==.Ferry_Menu || g.mode==.Review || g.mode==.Challenge_Menu || g.mode==.Challenge_Countdown { return }
	if g.mode==.Menu { g.time+=STEP }
	g.fade=max(0,g.fade-STEP)
	g.beacon_notice=max(0,g.beacon_notice-STEP)
	g.echo_alert=max(0,g.echo_alert-STEP)
	g.return_landing_time=max(0,g.return_landing_time-STEP)
	switch g.mode {
	case .Rewinding:
		g.timer-=STEP
		if g.timer<=0 { finish_rewind(g) }
	case .Play:
		play_step(g,cmd)
	case .Menu,.Pause,.Over,.Won,.Practice_Menu,.Annex_Menu,.Review,.Wind_Menu,.Challenge_Menu,.Challenge_Countdown,.Water_Menu,.Pack_Menu,.Rhythm_Menu,.Cable_Menu,.Trace_Menu,.Momentum_Menu,.Ferry_Menu:
	}
	update_camera(g)
}

play_step :: proc(g:^Game,input:Controls) {
	cmd:=input
	if g.rec!=nil { record_input(g.rec,g,cmd) }
	if g.editor_room>0 { editor_on_step(g,cmd) }
	target:Mixed_Target
	if g.mixed.enabled && cmd.action { target=mixed_pick(g); cmd.action=false }
	g.last_axis=cmd.axis
	g.camera_look+=(cmd.axis*100-g.camera_look)*STEP*5
	add_past(g)
	g.ticks+=1
	g.time+=STEP
	if g.ferry_id>0 { ferry_request(g,cmd) }
	move_ferry(g)
	if g.trace.layout.zone_count>0 {
		if trace_step(g,cmd,target) { cmd.action=false }
	}
	deaths:=g.serial
	if g.rhythm.layout.group_count>0 {
		if rhythm_step(g,cmd,target) { cmd.action=false }
		if g.mode!=.Play || g.serial!=deaths { return }
	}
	if g.water.layout.basin_count>0 { water_step(g,cmd,target); if g.mode!=.Play || g.serial!=deaths { return } }
	if g.devices.layout.crumble_count>0 || g.devices.layout.belt_count>0 { device_step(g) }
	if target.kind==.Belt_Echo && device_belt_rider(g,g.hero)==-target.index-BELT_RIDER_OFFSET {
		mixed_applied(g,target); kill(g,.Belt); return
	}
	if cmd.action && g.devices.layout.belt_count>0 && device_imprint(g,cmd) { return }
	cable_moved:=false
	if cable_station(g) {
		used,moved:=cable_step(g,cmd,target)
		if used { cmd.action=false }
		cable_moved=moved
		if g.mode!=.Play || g.serial!=deaths { return }
	}
	if g.annex_id>0 { annex_tick(g,cmd) }
	else if custom_physics(g) {
		if target.kind==.Workshop_Switch { mixed_applied(g,target); g.mechanisms.shortcut=true }
		else { editor_mechanism_step(g,cmd) }
	}
	else if g.remix_id==0 && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.trace_id==0 && g.momentum_id==0 && g.ferry_id==0 { update_mechanisms(g,cmd) }
	if g.mode!=.Play || g.serial!=deaths { return }
	before,impact:=g.hero.ground,abs(g.hero.vy)
	if !cable_moved { advance_player(g,return_command(g,cmd)) }
	if g.hero.ground>=0 {
		g.return_landing_time=0
		if before<0 { ui_land(g,g.hero.ground,impact) }
	}
	if g.rec!=nil { record_tick(g.rec,g) }
	if g.annex_id>0 && g.mode==.Play { annex_post(g) }
	if g.water.layout.basin_count>0 && g.mode==.Play { water_air_step(g) }
	if g.mode==.Play && g.serial==deaths {
		previous_beacon:=g.level.checkpoint
		traps_and_flags(g)
		if g.momentum_id>0 && g.level.checkpoint!=previous_beacon && g.mode==.Play {
			g.hero.vx,g.hero.inertia=0,false
		}
	}
	if g.editor_room>0 { editor_tick_done(g) }
}

camera_view :: proc(g:^Game) -> (f32,f32,f32) {
	max_scroll:=max(0,g.level.width-W)
	if g.mode!=.Rewinding {
		look:=0 if ui_reduce_motion() else g.camera_look
		return clamp(g.hero.body.x+PW/2-530+look,0,max_scroll),0,max_scroll
	}
	p:=rewind_pose(g).body.x+PW/2
	mark:=g.hero.body.x+PW/2
	// Keep the exact death site and the traveler in view when both fit.
	lo,hi:=clamp(max(p,mark)-W+105,0,max_scroll),clamp(min(p,mark)-105,0,max_scroll)
	if lo>hi { lo,hi=0,max_scroll }
	return clamp(p-490,lo,hi),lo,hi
}

update_camera :: proc(g:^Game) {
	target,lo,hi:=camera_view(g)
	follow:=f32(12) if g.mode==.Rewinding else 6.8
	g.scroll=clamp(g.scroll+(target-g.scroll)*STEP*follow,lo,hi)
}

return_command :: proc(g:^Game, cmd:Controls) -> Controls {
	g.return_blocked=false
	if g.return_timer<=0 { return cmd }
	g.return_timer=max(0,g.return_timer-STEP)
	if cmd.axis==0 || cmd.axis*g.return_axis<=0 || cmd.jump {
		g.return_timer=0
		return cmd
	}
	// Forecast only already-held horizontal input. No shield, no physics
	// freeze, no blocking a newly pressed jump or a safe route.
	p:=g.hero
	dx:=cmd.axis*SPEED*STEP*6
	p.body.x=clamp(p.body.x+dx,0,g.level.width-PW)
	boxes:=room_solids(g)
	for b in boxes { solve_x(&p,b,dx) }
	if hazard_kind(g,p.body)!=.None {
		g.return_blocked=true
		out:=cmd
		out.axis=0
		return out
	}
	return cmd
}
