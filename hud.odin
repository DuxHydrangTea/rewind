package main

import "core:math"
import rl "vendor:raylib"

rewind_icon :: proc(x,y,s:f32, c:rl.Color) {
	for i in 0..<2 {
		p:=x+f32(i)*s*1.1
		rl.DrawTriangle({p,y},{p+s,y+s*0.75},{p+s,y-s*0.75},c)
	}
}

menu :: proc(g:^Game) {
	rl.DrawRectangleGradientH(0,0,785,H,alpha(INK,217),alpha(INK,0))
	rewind_icon(86,104,15,GOLD)
	label("GHOST LEDGER",136,97,2,GOLD)
	label("REWIND",86,150,14,alpha(INK,157))
	label("REWIND",82,144,14,LIGHT)
	rl.DrawRectangleRounded({84,335,244,56},0.22,6,GOLD)
	block(0,H-56,W,56,alpha(INK,226))
	ui_menu_labels(g)
}

hud :: proc(g:^Game, demo:bool) {
	names:=ROOMS
	rl.DrawRectangleGradientV(0,0,W,125,alpha(INK,217),alpha(INK,0))
	rewind_icon(42,46,11,TEAL)
	label("0",80,39,2,TEAL)
	number(g.annex_id if g.annex_id>0 else g.stage+1,92,39,2,TEAL)
	total:="/ 03" if g.annex_id>0 else "/ 05"
	if g.editor_room>0 || g.remix_id>0 { total="/ 01" }
	label(total,118,39,2,alpha(LIGHT,150))
	block(185,40,2,12,SLATE)
	if g.remix_id>0 {
		label("WEEKLY / ",208,39,2,TEAL)
		label(weekly_name(g),316,39,2,LIGHT)
	} else if g.annex_id>0 { label(annex_title(g.annex_id),208,39,2,LIGHT) }
	else if g.editor_room>0 { label("WORKSHOP TEST",208,39,2,LIGHT) }
	else { label(names[g.stage],208,39,2,LIGHT) }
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
	} else if g.mode==.Play && g.stage==0 && g.remix_id==0 && g.annex_id==0 && g.editor_room==0 {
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

paint :: proc(g:^Game, demo:bool, selected:int=0) {
	ui_frame_begin()
	defer ui_frame_end()
	rl.ClearBackground(INK)
	motion:=!ui_reduce_motion()
	draw_scenery(g.time if motion else 0,g.scroll if motion else 0,g.stage)
	for i in 0..<(42 if motion else 0) {
		x:=f32(i*127%W)+14*math.sin(f32(i)+g.time*0.44)
		y:=f32(i*31%340+248)+9*math.sin(f32(i)*2+g.time*0.65)
		a:=90+73*math.sin(f32(i)+g.time*1.2)
		block(x,y,2,2,alpha(TEAL,a))
	}
	world(g)
	switch g.mode {
	case .Menu: menu(g)
	case .Play, .Rewinding:
		hud(g,demo)
		if !demo {
			draw_mode_hud(g)
			ui_assist_hud(g)
			if g.mode==.Play && g.rec!=nil { draw_record_clock(g.rec) }
		}
	case .Practice_Menu: draw_practice(g,selected)
	case .Annex_Menu: annex_picker(g,selected)
	case .Review: if g.rec!=nil { draw_highlight(g.rec) }
	case .Pause:
		if g.checkpoint_drill {
			overlay("CHECKPOINT DRILL","P / DRILL    R / RESET DRILL    ENTER / RETURN TO CAMPAIGN",TEAL)
		} else if g.practice {
			overlay("PAUSED","P / RESUME      R / RESTART",TEAL)
		} else {
			overlay("PAUSED","P / RESUME      ENTER / PRACTICE CURRENT CHECKPOINT",TEAL)
		}
	case .Over: overlay("GAME OVER","ENTER / BACK TO THE FIRST ROOM",HOT)
	case .Won:
		if g.checkpoint_drill { overlay("DRILL COMPLETE","ENTER / AGAIN     BACKSPACE / RETURN TO CAMPAIGN",TEAL) }
		else if g.remix_id>0 { overlay("WEEKLY CLEAR","ENTER / AGAIN     F8 / NEXT VARIANT",TEAL) }
		else if g.annex_id>0 { overlay("ANNEX CLEAR","ENTER / AGAIN     F4 / CHOOSE ROOM",TEAL) }
		else if g.editor_room>0 { overlay("WORKSHOP CLEAR","F2 / BACK TO WORKSHOP",TEAL) }
		else if g.practice { draw_preview_finish(g) }
		else { overlay("DAWN RETURNS","FIVE ROOMS CLEARED      ENTER / PLAY AGAIN",GOLD) }
	}
	if g.rec!=nil { draw_record_recovery(g.rec) }
	editor_draw(g)
	ui_settings_draw(g)
}
