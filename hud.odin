package main

import "core:math"
import "core:fmt"
import rl "vendor:raylib"

rewind_icon :: proc(x,y,s:f32, c:rl.Color) {
	for i in 0..<2 {
		p:=x+f32(i)*s*1.1
		rl.DrawTriangle({p,y},{p+s,y+s*0.75},{p+s,y-s*0.75},c)
	}
}

menu :: proc(g:^Game) {
	rl.DrawRectangleGradientH(0,0,785,H,alpha(INK,217),alpha(INK,0))
	rewind_icon(86,76,15,GOLD)
	label("GHOST LEDGER",136,69,2,GOLD)
	label("REWIND",86,117,13,alpha(INK,157))
	label("REWIND",82,111,13,LIGHT)
	ui_label("WHERE DO YOU WANT TO PLAY?","BẠN MUỐN CHƠI Ở ĐÂU?",86,258,2.1,TEAL)
	ui_hub_render(g)
}

hud :: proc(g:^Game, demo:bool,t:^Training=nil) {
	if ui_compact_hud() { ui_compact_status(g); return }
	names:=ROOMS
	rl.DrawRectangleGradientV(0,0,W,125,alpha(INK,217),alpha(INK,0))
	rewind_icon(42,46,11,TEAL)
	label("0",80,39,2,TEAL)
	index:=g.water_id if g.water_id>0 else (g.wind_id if g.wind_id>0 else (g.annex_id if g.annex_id>0 else g.stage+1))
	if g.rhythm_id>0 { index=g.rhythm_id }
	if g.cable_id>0 { index=g.cable_id }
	if g.pack!=nil { index=g.pack.index+1 }
	number(index,92,39,2,TEAL)
	total:="/ 03" if g.annex_id>0 else "/ 05"
	if g.editor_room>0 || g.remix_id>0 { total="/ 01" }
	if g.wind_id>0 || g.water_id>0 || g.rhythm_id>0 || g.cable_id>0 { total="/ 07" }
	if g.pack!=nil { total=fmt.tprintf("/ %02d",g.pack.layout.count) }
	label(total,118,39,2,alpha(LIGHT,150))
	block(185,40,2,12,SLATE)
	if g.pack!=nil && g.pack.index>=0 {
		pack_name_draw(pack_room_name(&g.pack.layout.rooms[g.pack.index]),208,38,700,2.0,LIGHT)
	} else if g.remix_id>0 {
		label("WEEKLY / ",208,39,2,TEAL)
		label(weekly_name(g),316,39,2,LIGHT)
	} else if g.wind_id>0 { label(wind_title(g.wind_id),208,39,2,LIGHT) }
	else if g.water_id>0 { label(water_title(g.water_id),208,39,2,LIGHT) }
	else if g.rhythm_id>0 { label(rhythm_title(g.rhythm_id),208,39,2,LIGHT) }
	else if g.cable_id>0 { label(cable_title(g.cable_id),208,39,2,LIGHT) }
	else if g.annex_id>0 { label(annex_title(g.annex_id),208,39,2,LIGHT) }
	else if g.editor_room>0 { label("WORKSHOP TEST",208,39,2,LIGHT) }
	else if t!=nil && t.kind!=.None {
		en,vi:=TRAIN_NAMES_EN,TRAIN_NAMES_VI
		ui_label(en[int(t.kind)-1],vi[int(t.kind)-1],208,39,1.65,LIGHT)
	} else { label(names[g.stage],208,39,2,LIGHT) }
	if g.debug_hitboxes { label("F3 / HITBOXES",526,77,1.2,GOLD) }
	if g.return_blocked { label("RELEASE OR JUMP",850,77,1.2,GOLD) }
	if g.echo_alert>0 {
		block(918,96,304,27,alpha(INK,229))
		label("ECHO",928,103,1.35,GOLD)
		number(g.fading.number,999,103,1.35,GOLD)
		label("RETIRING",1020,103,1.35,GOLD)
	} else if g.count>=MAX_BODIES && g.mode==.Play {
		block(918,96,304,27,alpha(INK,229))
		label("FULL / NEXT DEATH FADES OLD ECHO",928,103,1.3,GOLD)
	}
	if g.practice {
		label("UNLIMITED LIVES",1052,39,1.65,TEAL)
	} else {
		cap:=life_limit(g.difficulty)
		for i in 0..<cap {
			x:=W-45-f32(cap-i)*30
			color:=GOLD if i<g.lives else SLATE
			rl.DrawRectangleRounded({x,35,20,20},0.47,4,color)
			block(x+4,42,12,7,INK)
			block(x+7,43,2,4,color)
			block(x+12,43,2,4,color)
		}
	}
	if demo {
		center_text("REPLAY / ENTER TO PLAY",W/2,39,2,TEAL)
	} else if g.mode==.Play && g.stage==0 && g.remix_id==0 && g.annex_id==0 && g.editor_room==0 && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.pack==nil {
		if g.count==0 { prompt("THORNS LEAVE A SOLID ECHO. THEN TIME REWINDS.") }
	} else if g.stage==2 && g.level.checkpoint==0 {
		prompt("RIDE THE FERRY. JUMP NEAR THE FAR EDGE.")
	}
}

prompt :: proc(msg:string) {
	width:=f32(len(msg)*12)+42
	rl.DrawRectangleRounded({(W-width)/2,110,width,47},0.32,5,alpha(INK,162))
	center_text(msg,W/2,127,2,LIGHT)
}

overlay :: proc(title, action:string, c:rl.Color) {
	block(0,0,W,H,alpha(INK,200))
	center_text(title,W/2,264,9,c)
	center_text(action,W/2,385,2,LIGHT)
	center_text("ESC / EXIT",W/2,459,2,TEAL)
}

paint :: proc(g:^Game, demo:bool, selected:int=0,t:^Training=nil,c:^Challenge_UI=nil, frame_started:f64=-1) {
	draw_start:=rl.GetTime() if frame_started>=0 else 0
	if frame_started>=0 { perf_set_update(draw_start-frame_started) }
	ui_frame_begin()
	defer {
		before_present:=rl.GetTime() if frame_started>=0 else 0
		if frame_started>=0 { perf_set_draw(before_present-draw_start) }
		ui_frame_end()
		if frame_started>=0 {
			perf_set_present(rl.GetTime()-before_present)
			perf_frame_commit()
		}
	}
	rl.ClearBackground(INK)
	motion:=!ui_reduce_motion()
	draw_scenery(g.time if motion else 0,ui_room_scroll(g) if motion && perf_parallax_enabled() else 0,g.stage)
	motes:=perf_particles(42) if motion else 0
	for i in 0..<motes {
		x:=f32(i*127%W)+14*math.sin(f32(i)+g.time*0.44)
		y:=f32(i*31%340+248)+9*math.sin(f32(i)*2+g.time*0.65)
		a:=90+73*math.sin(f32(i)+g.time*1.2)
		block(x,y,2,2,alpha(TEAL,a))
	}
	world(g,t)
	switch g.mode {
	case .Menu: menu(g); challenge_ui_hub()
	case .Pack_Menu: draw_pack_cover(g,selected)
	case .Play, .Rewinding:
		hud(g,demo,t)
		if !demo {
			draw_mode_hud(g)
			ui_assist_hud(g)
			if g.wind_id>0 { draw_station_hud(g) }
			if g.water.layout.basin_count>0 { draw_water_hud(g) }
			if g.pack!=nil { draw_pack_hud(g) }
			if g.rhythm.layout.group_count>0 { draw_rhythm_hud(g) }; if g.cable_id>0 { draw_cable_hud(g) }
			if t!=nil { training_draw_hud(g,t) }
			ui_context_controls(g)
			if g.challenge.id!=0 { challenge_ui_meter(g) }
			if g.mode==.Play && g.rec!=nil { draw_record_clock(g.rec,49 if g.water_id>0 || g.cable_id>0 else 0) }
		}
	case .Practice_Menu:
		if t!=nil && t.picker { training_draw_picker(t,selected) }
		else {
			draw_practice(g,selected)
			training_draw_link()
		}
	case .Annex_Menu: annex_picker(g,selected)
	case .Wind_Menu: draw_station_picker(g,selected)
	case .Water_Menu: draw_water_picker(g,selected)
	case .Cable_Menu: draw_cable_picker(g,selected)
	case .Rhythm_Menu: draw_rhythm_picker(g,selected)
	case .Challenge_Menu: if c!=nil { challenge_ui_board(c) }
	case .Challenge_Countdown: if c!=nil { challenge_ui_countdown(c) }
	case .Review: if g.pack!=nil { draw_pack_result(g) }
		else if g.rec!=nil { draw_highlight(g.rec) }
	case .Pause: ui_pause_draw(g); if g.rhythm.layout.group_count>0 { draw_rhythm_hud(g) }; if g.cable_id>0 { draw_cable_hud(g) }
	case .Over:
		if g.pack!=nil { overlay("PACK ROOM OVER","ENTER / RETRY     BACKSPACE / PACK",HOT) }
		else if g.challenge.id!=0 { challenge_ui_result(g); record_challenge_result_footer(g.rec) }
		else { overlay("GAME OVER","ENTER / BACK TO THE FIRST ROOM",HOT) }
	case .Won:
		if g.pack!=nil { draw_pack_result(g) }
		else if g.challenge.id!=0 { challenge_ui_result(g); record_challenge_result_footer(g.rec) }
		else if t!=nil && t.kind!=.None { overlay("EXERCISE CLEAR","ENTER / AGAIN     BACKSPACE / EXERCISES",TEAL) }
		else if g.checkpoint_drill { overlay("DRILL COMPLETE","ENTER / AGAIN     BACKSPACE / RETURN TO CAMPAIGN",TEAL) }
		else if g.cable_id>0 { overlay("CABLE CLEAR","ENTER / AGAIN     CTRL+F8 / CABLE ROOMS",TEAL) }
		else if g.rhythm_id>0 { overlay("RHYTHM CLEAR","ENTER / AGAIN     CTRL+F7 / RHYTHM ROOMS",TEAL) }
		else if g.water_id>0 { overlay("TIDE CLEAR","ENTER / AGAIN     CTRL+F5 / TIDE ROOMS",TEAL) }
		else if g.wind_id>0 { overlay("STATION CLEAR","ENTER / AGAIN     F12 / STATION ROOMS",TEAL) }
		else if g.remix_id>0 { overlay("WEEKLY CLEAR","ENTER / AGAIN     F8 / NEXT VARIANT",TEAL) }
		else if g.annex_id>0 { overlay("ANNEX CLEAR","ENTER / AGAIN     F4 / CHOOSE ROOM",TEAL) }
		else if g.editor_room>0 { overlay("WORKSHOP CLEAR","F2 / BACK TO WORKSHOP",TEAL) }
		else if g.practice { draw_preview_finish(g) }
		else { overlay("DAWN RETURNS","FIVE ROOMS CLEARED      ENTER / PLAY AGAIN",GOLD) }
	}
	if g.rec!=nil { draw_record_recovery(g.rec) }
	if c!=nil && !demo && g.pack==nil && g.challenge.id==0 && g.mode!=.Challenge_Menu { journey_draw(g,g.rec) }
	editor_draw(g)
	ui_settings_draw(g)
	ui_restart_draw(g)
	if c!=nil && perf_collecting() { perf_draw_overlay(g) }
	if c!=nil && !demo && suspend_session.storage && !profile_help_open && !ui_settings_open && !ui_restart_modal.open && !journey_view.open && !editor_open {
		draw_suspend_ui(g,suspend_session.view)
	}
	profile_help_draw()
}
