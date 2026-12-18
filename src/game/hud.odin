package game

import "core:math"
import "core:fmt"
import "../story"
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
	ui_label("WHERE DO YOU WANT TO PLAY?","BẠN MUỐN CHƠI Ở ĐÂU?",86,256,2.36,TEAL)
	ui_hub_render(g)
}

hud :: proc(g:^Game, demo:bool,t:^Training=nil) {
	if ui_compact_hud() { ui_compact_status(g); return }
	names,vi:=ROOMS,JOURNEY_CAMPAIGN_VI
	rl.DrawRectangleGradientV(0,0,W,125,alpha(INK,217),alpha(INK,0))
	rewind_icon(42,46,11,TEAL)
	label("0",80,39,2,TEAL)
	index:=g.water_id if g.water_id>0 else (g.wind_id if g.wind_id>0 else (g.annex_id if g.annex_id>0 else g.stage+1))
	if g.rhythm_id>0 { index=g.rhythm_id }
	if g.cable_id>0 { index=g.cable_id }
	if g.trace_id>0 { index=g.trace_id }
	if g.momentum_id>0 { index=g.momentum_id-MOMENTUM_FIRST+1 }
	if g.ferry_id>0 { index=g.ferry_id-FERRY_FIRST+1 }
	if g.pack!=nil { index=g.pack.index+1 }
	number(index,92,39,2,TEAL)
	total:="/ 03" if g.annex_id>0 else "/ 05"
	if g.editor_room>0 || g.remix_id>0 { total="/ 01" }
	if g.wind_id>0 || g.water_id>0 || g.rhythm_id>0 || g.cable_id>0 || g.trace_id>0 { total="/ 07" }
	if g.ferry_id>0 { total="/ 04" }
	if g.pack!=nil { total=fmt.tprintf("/ %02d",g.pack.layout.count) }
	label(total,118,39,2,alpha(LIGHT,150))
	block(185,40,2,12,SLATE)
	if story_live(g) {
		ui_label(story.Chapter(g.stage,false),story.Chapter(g.stage,true),208,39,2,LIGHT)
	} else if g.pack!=nil && g.pack.index>=0 {
		if g.pack.district || g.pack.echo_links { pack_room_name_draw(g.pack,g.pack.index,208,38,2.0,700,LIGHT) }
		else { pack_name_draw(pack_room_name(&g.pack.layout.rooms[g.pack.index]),208,38,700,2.0,LIGHT) }
	} else if g.remix_id>0 {
		label("WEEKLY / ",208,39,2,TEAL)
		label(weekly_name(g),316,39,2,LIGHT)
	} else if g.wind_id>0 { titles:=STATION_NAMES_VI; ui_label(wind_title(g.wind_id),titles[clamp(g.wind_id,1,len(titles))-1],208,39,2,LIGHT) }
	else if g.water_id>0 { titles:=WATER_ROOM_VI; ui_label(water_title(g.water_id),titles[clamp(g.water_id,1,len(titles))-1],208,39,2,LIGHT) }
	else if g.rhythm_id>0 { titles:=RHYTHM_NAMES_VI; ui_label(rhythm_title(g.rhythm_id),titles[clamp(g.rhythm_id,1,len(titles))-1],208,39,2,LIGHT) }
	else if g.cable_id>0 { titles:=CABLE_NAMES_VI; ui_label(cable_title(g.cable_id),titles[clamp(g.cable_id,1,len(titles))-1],208,39,2,LIGHT) }
	else if g.trace_id>0 { ui_label(trace_title(g.trace_id),trace_title_vi(g.trace_id),208,39,2,LIGHT) }
	else if g.momentum_id>0 { ui_label(momentum_title(g.momentum_id),momentum_title_vi(g.momentum_id),208,39,2,LIGHT) }
	else if g.ferry_id>0 { ui_label(ferry_title(g.ferry_id),ferry_title_vi(g.ferry_id),208,39,2,LIGHT) }
	else if g.annex_id>0 { label(annex_title(g.annex_id),208,39,2,LIGHT) }
	else if g.editor_room>0 { ui_label("Workshop test","Chơi thử trong xưởng",208,39,2,LIGHT) }
	else if t!=nil && t.kind!=.None {
		en,vi:=TRAIN_NAMES_EN,TRAIN_NAMES_VI
		ui_label(en[int(t.kind)-1],vi[int(t.kind)-1],208,39,1.65,LIGHT)
	} else { ui_label(names[g.stage],vi[g.stage],208,39,2,LIGHT) }
	if g.debug_hitboxes { ui_label("F3 / Collision boxes","F3 / Khung va chạm",526,77,1.2,GOLD) }
	if g.return_blocked { ui_label("Release or jump","Buông hoặc nhảy",850,77,1.2,GOLD) }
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
		ui_label("Unlimited lives","Mạng không giới hạn",1052,39,1.65,TEAL)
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
		ui_face_center("Replay / Enter to play","Phát lại / Enter để chơi",W/2,39,2,TEAL)
	} else if g.mode==.Play && !trip_practicing(g) && g.stage==0 && g.remix_id==0 && g.annex_id==0 && g.editor_room==0 && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.trace_id==0 && g.momentum_id==0 && g.ferry_id==0 && g.pack==nil {
		if g.count==0 { prompt("Thorns leave a solid echo. Then time rewinds.","Chạm gai để lại bóng làm bậc. Sau đó thời gian tua ngược.") }
	} else if g.stage==2 && g.level.checkpoint==0 && g.momentum_id==0 && g.ferry_id==0 {
		prompt("Ride the ferry. Jump near the far edge.","Đi phà. Nhảy khi gần tới mép bên kia.")
	}
}

prompt :: proc(en,vi:string) {
	width:=ui_face_measure(ui_words(en,vi),1.8)+42
	rl.DrawRectangleRounded({(W-width)/2,110,width,47},0.32,5,alpha(INK,162))
	ui_face_center(en,vi,W/2,127,2,LIGHT)
}

overlay :: proc(title,action:string,c:rl.Color,title_vi,action_vi:string) {
	block(0,0,W,H,alpha(INK,200))
	ui_face_center(title,title if title_vi=="" else title_vi,W/2,259,7.5,c)
	ui_face_center(action,action if action_vi=="" else action_vi,W/2,385,2,LIGHT)
	ui_face_center("Esc / Exit","Esc / Thoát",W/2,459,2,TEAL)
}

paint :: proc(g:^Game, demo:bool, selected:int=0,t:^Training=nil,c:^Challenge_UI=nil, frame_started:f64=-1) {
	measure:=world_measure_start(g)
	draw_start:=rl.GetTime() if frame_started>=0 else 0
	if frame_started>=0 { perf_set_update(draw_start-frame_started) }
	ui_frame_begin()
	defer {
		world_measure_finish(measure)
		before_present:=rl.GetTime() if frame_started>=0 else 0
		if frame_started>=0 { perf_set_draw(before_present-draw_start) }
		ui_frame_end()
		if frame_started>=0 {
			perf_set_present(rl.GetTime()-before_present)
			perf_frame_commit()
		}
	}
	scaled:=ui_world_begin(world_scale_view())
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
	world(g,t,low_detail=scaled)
	ui_world_end(scaled)
	if scaled { draw_world_critical(g) }
	if draw_render_scale_preview() { return }
	if ferry_desk_visible(g) { draw_ferry_desk(g); return }
	if story_journal_is_open(g) { draw_story_journal(g); return }
	switch g.mode {
	case .Menu: menu(g); challenge_ui_hub(); draw_story_journal_link()
	case .Pack_Menu: draw_pack_cover(g,selected)
	case .Play, .Rewinding:
		hud(g,demo,t)
		if !demo && !story_live(g) {
			draw_mode_hud(g)
			if !trip_practicing(g) { ui_assist_hud(g) }
			if g.wind_id>0 && !g.mixed.enabled { draw_station_hud(g) }
			if g.water.layout.basin_count>0 { draw_water_hud(g) }
			if g.pack!=nil { draw_pack_hud(g) }
			if g.rhythm.layout.group_count>0 { draw_rhythm_hud(g) }; if g.cable_id>0 && !g.mixed.enabled { draw_cable_hud(g) }
			if g.mixed.enabled { draw_lien_khu_focus(g) }
			if g.trace.layout.zone_count>0 { draw_trace_hud(g) }
			if g.momentum_id>0 { draw_momentum_hud(g) }
			if g.ferry_id>0 { draw_dispatch_hud(g) }
			if t!=nil { training_draw_hud(g,t) }
			if g.momentum_id==0 && g.ferry_id==0 { ui_context_controls(g) }
			if g.challenge.id!=0 { challenge_ui_meter(g) }
			if g.mode==.Play && g.rec!=nil { draw_record_clock(g.rec,49 if g.water_id>0 || g.cable_id>0 || g.trace_id>0 || g.momentum_id>0 || g.ferry_id>0 else 0) }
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
	case .Trace_Menu: draw_trace_picker(g,selected)
	case .Momentum_Menu: draw_momentum_picker(g,selected)
	case .Ferry_Menu: draw_dispatch_picker(g,selected); draw_ferry_desk_link(g)
	case .Rhythm_Menu: draw_rhythm_picker(g,selected)
	case .Challenge_Menu: if c!=nil { challenge_ui_board(c) }
	case .Challenge_Countdown: if c!=nil { challenge_ui_countdown(c) }
	case .Review: if g.pack!=nil { draw_pack_result(g) }
		else if g.momentum_id>0 { draw_momentum_review(g) }
		else if g.ferry_id>0 { draw_dispatch_review(g) }
		else if g.rec!=nil { draw_highlight(g.rec) }
	case .Pause:
		if g.momentum_id>0 { draw_momentum_pause(g) }
		else if g.ferry_id>0 { draw_dispatch_pause(g) }
		else if !story_live(g) { ui_pause_draw(g) }
		if g.rhythm.layout.group_count>0 { draw_rhythm_hud(g) }; if g.cable_id>0 { draw_cable_hud(g) }
	case .Over:
		if g.pack!=nil { overlay("PACK ROOM OVER","ENTER / RETRY     BACKSPACE / PACK",HOT,"Hết lượt","Enter / Thử lại     Backspace / Về gói") }
		else if g.challenge.id!=0 { challenge_ui_result(g); record_challenge_result_footer(g.rec) }
		else if g.momentum_id>0 { draw_momentum_over(g) }
		else if g.ferry_id>0 { draw_dispatch_over() }
		else if !story_live(g) { overlay("GAME OVER","ENTER / BACK TO THE FIRST ROOM",HOT,"Hết mạng","Enter / Về màn đầu") }
	case .Won:
		if g.pack!=nil { draw_pack_result(g) }
		else if g.challenge.id!=0 { challenge_ui_result(g); record_challenge_result_footer(g.rec) }
		else if trip_practicing(g) { overlay("EXERCISE CLEAR","No progress or results saved",TEAL,"Đã xong bài tập","Không lưu tiến độ hay kết quả") }
		else if t!=nil && t.kind!=.None { overlay("EXERCISE CLEAR","ENTER / AGAIN     BACKSPACE / EXERCISES",TEAL,"Đã xong bài tập","Enter / Tập lại     Backspace / Bài tập") }
		else if g.checkpoint_drill { overlay("DRILL COMPLETE","ENTER / AGAIN     BACKSPACE / RETURN TO CAMPAIGN",TEAL,"Đã xong lượt tập","Enter / Tập lại     Backspace / Về chiến dịch") }
		else if g.trace_id>0 { overlay("AFTERIMAGE CLEAR","ENTER / AGAIN    CTRL+F10 / ROOMS",TEAL,"Đã qua Dấu Vọng","Enter / Chơi lại    Ctrl+F10 / Chọn phòng") }
		else if g.cable_id>0 { overlay("CABLE CLEAR","ENTER / AGAIN     CTRL+F8 / CABLE ROOMS",TEAL,"Đã qua Ga Cáp","Enter / Chơi lại     Ctrl+F8 / Ga Cáp") }
		else if g.rhythm_id>0 { overlay("RHYTHM CLEAR","ENTER / AGAIN     CTRL+F7 / RHYTHM ROOMS",TEAL,"Đã qua Đài Nhịp","Enter / Chơi lại     Ctrl+F7 / Đài Nhịp") }
		else if g.water_id>0 { overlay("TIDE CLEAR","ENTER / AGAIN     CTRL+F5 / TIDE ROOMS",TEAL,"Đã qua Trạm Thủy Triều","Enter / Chơi lại     Ctrl+F5 / Phòng thủy triều") }
		else if g.wind_id>0 { overlay("STATION CLEAR","ENTER / AGAIN     F12 / STATION ROOMS",TEAL,"Đã qua Ga Gió","Enter / Chơi lại     F12 / Ga Gió") }
		else if g.remix_id>0 { overlay("WEEKLY CLEAR","ENTER / AGAIN     F8 / NEXT VARIANT",TEAL,"Đã qua thử thách tuần","Enter / Chơi lại     F8 / Phiên bản kế") }
		else if g.annex_id>0 { overlay("ANNEX CLEAR","ENTER / AGAIN     F4 / CHOOSE ROOM",TEAL,"Đã qua phòng phụ","Enter / Chơi lại     F4 / Chọn phòng") }
		else if g.editor_room>0 { overlay("WORKSHOP CLEAR","F2 / BACK TO WORKSHOP",TEAL,"Đã qua màn tự tạo","F2 / Về xưởng màn chơi") }
		else if g.practice { draw_preview_finish(g) }
		else if !story_live(g) { overlay("DAWN RETURNS","FIVE ROOMS CLEARED      ENTER / PLAY AGAIN",GOLD,"Bình minh trở lại","Đã qua năm màn     Enter / Chơi lại") }
	}
	if !demo && trip_panel_free() {
		if trip_practicing(g) { draw_trip_practice(g) }
		else if g.mode==.Menu { draw_trip_hub(g) }
		else if g.mode==.Pause && trip_toggle_available(g,false) { draw_trip_help(g) }
		else if g.mode==.Play { draw_trip_offer(g) }
	}
	draw_render_scale_hud(g,demo)
	if story_live(g) { draw_story_hud(g); draw_story_journal_notice(g) }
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
