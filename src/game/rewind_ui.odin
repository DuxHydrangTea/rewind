package game

import "core:fmt"
import rl "vendor:raylib"

RW_PRACTICE_TAGS :: [ROOM_COUNT]string{"ECHO STEP", "BRIDGE SWITCH", "FERRY / PLATE", "SPLIT ROUTES", "TIMED BEAM"}
RW_MECHANIC_PREVIEWS :: [ROOM_COUNT]string{
	"Raise a foothold from a fallen echo.",
	"Latch a bridge open, even through death.",
	"Carry an echo on the ferry. Hold a gate open with a second echo.",
	"Power the high ferry or take the low route.",
	"Block the beam with an echo, or time a repeat pulse.",
}

rw_text :: proc(msg: string, x, y, size: i32, color: rl.Color) {
    ui_copy(msg,msg,x,y,size,color)
}

rw_key :: proc(key: string, x, y, width: f32, color: rl.Color) {
	rl.DrawRectangleRounded({x,y,width,28},0.32,5,alpha(color,44))
	rl.DrawRectangleRoundedLinesEx({x,y,width,28},0.32,5,1.3,color)
	ui_face_center(key,key,x+width/2,y+9,1.43,color)
}

rw_card :: proc(r: Rect, tint: rl.Color, dim: f32=255) {
	rl.DrawRectangleRounded(r,0.13,10,alpha(INK,dim))
	rl.DrawRectangleRoundedLinesEx(r,0.13,10,1.2,alpha(tint,95))
	rl.DrawRectangleRec({r.x+13,r.y+1,r.width-26,2},alpha(tint,180))
}

rw_box_center :: proc(b: Rect) -> Vec { return {b.x+b.width/2,b.y+b.height/2} }

rw_march :: proc(a,b: Vec, thickness: f32, color: rl.Color) {
	d:=b-a
	for i in 0..<4 {
		t := f32(i)*0.25
		rl.DrawLineEx(a+d*t,a+d*(t+0.13),thickness,color)
	}
}

rw_brackets :: proc(b: Rect, c: rl.Color) {
	edges := [2]f32{b.y,b.y+b.height}
	for y in edges {
		dir := f32(1) if y==b.y else -1
		line(b.x,y,b.x+9,y,2.2,c)
		line(b.x+b.width-9,y,b.x+b.width,y,2.2,c)
		line(b.x,y,b.x,y+dir*13,2.2,c)
		line(b.x+b.width,y,b.x+b.width,y+dir*13,2.2,c)
	}
}

rw_motion :: proc(p: Player, c: rl.Color) {
	start:=Vec{p.body.x+p.body.width+9,p.body.y+p.body.height*0.5}
	if abs(p.vy)<8 {
		line(start.x-2,start.y,start.x+6,start.y,2,c)
		return
	}
	dir:=f32(1) if p.vy>0 else -1
	end := start.y+dir*clamp(abs(p.vy)*0.065,12,38)
	line(start.x,start.y,start.x,end,2,c)
	line(start.x-4,end-dir*6,start.x,end,2,c)
	line(start.x+4,end-dir*6,start.x,end,2,c)
}

rw_echo_return :: proc(p: Player, c: rl.Color, opacity: f32) {
	b:=p.body
	rl.DrawRectangleRounded({b.x+4,b.y+4,max(10,b.width-8),b.height-5},0.29,6,alpha(c,opacity*50))
	rl.DrawRectangleRounded({b.x+5,b.y+5,b.width-10,b.height*0.44},0.40,6,alpha(c,opacity*115))
	block(b.x+b.width*0.5+p.face*7,b.y+10,3,b.height*0.19,alpha(c,opacity*220))
	rw_brackets({b.x-3,b.y-3,b.width+6,b.height+6},alpha(c,opacity*255))
	rw_motion(p,alpha(c,opacity*249))
}

rw_trail :: proc(g: ^Game, ago: int) {
	b:=rw_box_center(g.preview.body)
	a:=rw_box_center(g.hero.body)
	if ago<0 {
		// No past frame is usable. A subdued dashed line points to the beacon instead.
		rw_march(a,b,1.3,alpha(GOLD,145))
		return
	}
	samples:=g.rewind_trail_count
	for i in 0..<samples {
		t:=f32(i)/f32(max(1,samples-1))
		p:=g.rewind_trail[i] if !perf_reference_render else rw_box_center(rewind_actor(g,t).body)
		rl.DrawLineEx(a,p,1.5,alpha(TEAL,72+t*85))
		rl.DrawCircle(i32(p.x),i32(p.y),1.7+t*2.4,alpha(TEAL,115+t*109))
		a=p
	}
}

// While the world is frozen: show death origin, saved motion trail and future return.
draw_past :: proc(g: ^Game) {
	d:=g.hero.body
	a:=rw_box_center(d)
	rl.DrawCircleGradient(a,38,alpha(HOT,85),alpha(HOT,0))
	rw_brackets(d,alpha(HOT,210))
	line(a.x-5,a.y-5,a.x+5,a.y+5,2,HOT)
	line(a.x-5,a.y+5,a.x+5,a.y-5,2,HOT)
	rw_trail(g,g.rewind_ago)
	if terminal_rewind(g) { return }
	c:=TEAL if g.preview_exact else GOLD
	rw_echo_return(g.preview,c,1)
	b:=g.preview.body
	x:=b.x+b.width/2
	if x<g.scroll+20 || x>g.scroll+W-20 {
		s:=f32(1) if x>g.scroll+W/2 else -1
		edge:=clamp(x,g.scroll+28,g.scroll+W-28)
		y:=clamp(b.y+15,294,H-80)
		block(edge-15,y-17,30,34,alpha(INK,244))
		line(edge-s*4,y-7,edge+s*4,y,3,c)
		line(edge+s*4,y,edge-s*4,y+7,3,c)
	} else if b.y>265 {
		text := "RETURN" if g.preview_ago>=0 else "CHECKPOINT"
		center_text(text,x,b.y-18,1.3,c)
	}
}

rw_difficulty :: proc(d: Difficulty) -> string {
	switch d {
	case .Standard: return "STANDARD"
	case .Assist: return "ASSIST"
	case .Hard: return "HARD"
	}
	return "STANDARD"
}

rw_support_mark :: proc(g:^Game) {
	if g.mode!=.Play { return }
	// Only mark the surface the physical step actually reported as support.
	b:=g.hero.body
	id:=g.hero.ground
	col:=GOLD
	if id>=ECHO_BASE && id<AUX_BASE { col=TEAL }
	if id>=0 && (id>=ECHO_BASE || g.level.tiles[id].travel>0) {
		x:=b.x-g.scroll
		y:=b.y+b.height
		line(x+2,y,x+b.width-2,y,2.6,alpha(col,223))
		line(x+2,y-4,x+2,y,1.8,col)
		line(x+b.width-2,y-4,x+b.width-2,y,1.8,col)
	}
	if g.stage==2 && plate_holder(g)>=0 {
		p:=pressure_pad()
		x:=p.x-g.scroll
		y:=p.y+p.height+3
		line(x-4,y,x+p.width+4,y,2.6,TEAL)
		line(x-4,y,x-4,y-4,1.7,TEAL)
		line(x+p.width+4,y,x+p.width+4,y-4,1.7,TEAL)
	}
}

draw_mode_hud :: proc(g: ^Game) {
	rw_support_mark(g)
	if !ui_compact_hud() {
		if ui_large_hud() { rw_large_status(g) }
		else { rw_small_status(g) }
	}

	if g.mode==.Rewinding {
		text:="AUTO REWIND / 5S"
		if g.preview_ago<0 { text="REWIND / BEACON NEXT" }
		else if rewind_transfer(g)>0 { text="REWIND / SAFE LANDING" }
		else if !g.preview_exact { text="REWIND / SHORT TRACK" }
		if terminal_rewind(g) { text="FINAL REWIND" }
		if g.lives>0 && rewind_transfer(g)>0 && g.timer<=REWIND_TRANSFER {
			text="BEACON RETURN" if g.preview_ago<0 else "SAFE LANDING"
		}
		rw_skip_banner(text,g.timer,rewind_duration(g)+rewind_transfer(g),TEAL if g.preview_exact else GOLD)
	}
	if g.mode==.Play && g.beacon_notice>0 {
		rw_card({385,619,510,55},GOLD,248)
		text:="NO PAST TRACK / BEACON RETURN"
		if g.rewind_ago>=0 {
			text="SAFE RETURN" if g.preview_ago>=0 else "BEACON RETURN"
		}
		ui_face_center(text,ui_rewind_message_vi(text),W/2,638,1.95,GOLD)
	}
}

rw_hud_mode :: proc(g:^Game)->(string,string) {
	if g.ferry_id>0 {
		if g.ferry_practice { return "Practice","Luyện tập" }
		return "Ferry","Phà"
	}
	if g.momentum_id>0 {
		if g.momentum_practice { return "Practice","Luyện tập" }
		return "Momentum","Quán tính"
	}
	if g.trace_id>0 {
		if g.trace_practice { return "Practice","Luyện tập" }
		return "Afterimage","Dấu Vọng"
	}
	if g.cable_id>0 {
		if g.cable_practice { return "Practice","Luyện tập" }
		return "Cable","Ga Cáp"
	}
	if g.challenge.id!=0 { return "Challenge","Thử thách" }
	if g.water_id>0 { return "Tide","Thủy triều" }
	if g.wind_id>0 { return "Station","Ga Gió" }
	if g.practice { return "Practice","Luyện tập" }
	return rw_difficulty(g.difficulty),ui_difficulty_vi(g.difficulty)
}

rw_small_status :: proc(g:^Game) {
	rw_card({36,68,442,31},TEAL,231)
	a,b:=rw_hud_mode(g)
	ui_label(a,b,49,77,1.4,TEAL)
	ui_label("Echo + rewind","Bóng + tua ngược",166,77,1.4,LIGHT)
	ui_label("FX off" if g.skip_fx else "FX on","FX tắt" if g.skip_fx else "FX bật",296,77,1.25,LIGHT)
	if g.practice && g.pack==nil && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.trace_id==0 && g.momentum_id==0 && g.ferry_id==0 && g.challenge.id==0 {
		ui_label("C / Beacon","C / Mốc lưu",368,77,1.25,GOLD)
	} else if g.stage==2 && plate_holder(g)>=0 { ui_label("Plate open","Đã mở bàn đạp",368,77,1.25,TEAL) }
}

rw_large_status :: proc(g:^Game) {
	rw_card({36,68,635,49},TEAL,250)
	a,b:=rw_hud_mode(g)
	ui_copy(a,b,48,82,24,TEAL)
	ui_copy("Echo + rewind","Bóng + tua ngược",230,82,24,LIGHT)
	ui_copy("FX off" if g.skip_fx else "FX on","FX tắt" if g.skip_fx else "FX bật",420,82,24,LIGHT)
	if g.practice { ui_copy("Infinite lives","Mạng vô hạn",520,82,23,GOLD) }
	else if g.stage==2 && plate_holder(g)>=0 { ui_copy("Plate open","Đã mở bàn đạp",520,82,21,TEAL) }
}

ui_rewind_message_vi :: proc(s:string)->string {
	switch s {
	case "AUTO REWIND / 5S": return "Tua ngược tự động / 5 giây"
	case "REWIND / BEACON NEXT": return "Tua ngược / Về mốc lưu"
	case "REWIND / SAFE LANDING": return "Tua ngược / Đáp an toàn"
	case "REWIND / SHORT TRACK": return "Tua ngược / Vệt ngắn"
	case "FINAL REWIND": return "Lần tua cuối"
	case "BEACON RETURN": return "Về mốc lưu"
	case "SAFE LANDING": return "Đáp an toàn"
	case "SAFE RETURN": return "Trở về an toàn"
	case "NO PAST TRACK / BEACON RETURN": return "Không có vệt cũ / Về mốc lưu"
	}
	return s
}

rw_skip_banner :: proc(title: string, timer,span: f32, c:rl.Color) {
	rw_card({385,619,510,67},c,248)
	ui_label(title,ui_rewind_message_vi(title),406,638,1.85,c)
	ui_draw_skip_prompt(685,639)
	block(406,666,468,2,alpha(LIGHT,65))
	block(406,666,468*clamp(1-timer/span,0,1),3,c)
}

draw_practice :: proc(g: ^Game, selected:int) {
	rl.DrawRectangleGradientV(0,0,W,H,alpha(INK,209),alpha(INK,242))
	ui_label("REWIND / TRAINING WING","REWIND / KHU LUYỆN TẬP",76,70,1.95,TEAL)
	ui_label("PRACTICE","LUYỆN TẬP",74,104,7.5,LIGHT)
	ui_secondary("Learn any unlocked room with unlimited lives. Practice does not unlock campaign rooms.","Chơi lại màn đã mở, không giới hạn mạng. Luyện tập không mở khóa chiến dịch.",77,188,1110,1.98,LIGHT)
	for stage in 0..<ROOM_COUNT { rw_practice_room(stage,stage==selected,stage<=g.unlocked) }
	rw_card({76,454,1128,95},TEAL,248)
	ui_secondary("THIS ROOM","MÀN NÀY",95,474,1080,1.52,TEAL)
	i:=clamp(selected,0,ROOM_COUNT-1)
	previews,vi:=RW_MECHANIC_PREVIEWS,JOURNEY_CAMPAIGN_NOTES_VI
	ui_secondary(previews[i],vi[i],94,505,1080,1.92,LIGHT)
	keys,left,right,confirm,back:[32]u8
	choose:=fmt.bprintf(keys[:],"%s / %s",ui_input_label(.Left,left[:]),ui_input_label(.Right,right[:]))
	rw_key(choose,76,586,152,TEAL)
	ui_label("CHOOSE","CHỌN",241,597,1.5,LIGHT)
	rw_key(ui_input_label(.Confirm,confirm[:]),408,586,91,GOLD)
	ui_label("PRACTICE","LUYỆN TẬP",514,597,1.5,LIGHT)
	rw_key(ui_input_label(.Practice,back[:]),710,586,90,LIGHT)
	ui_label("BACK TO MENU","VỀ MENU",813,597,1.45,LIGHT)
}

rw_practice_room :: proc(stage:int, selected,unlocked: bool) {
	x:=76+f32(stage)*228
	c:=rl.Color{126,163,177,255}
	if unlocked { c=TEAL }
	if selected { c=GOLD }
	r:=Rect{x,239,216,181}
	rw_card(r,c,246)
	if selected { ui_card_focus(r) }
	ui_secondary("ROOM","MÀN",x+14,259,53,1.48,c)
	number(stage+1,x+67,258,1.6,c)
	names,vi:=ROOMS,JOURNEY_CAMPAIGN_VI
	tags:=RW_PRACTICE_TAGS
	vtag:=[ROOM_COUNT]string{"BẬC BÓNG","CÔNG TẮC","PHÀ","HAI LỐI","NHỊP TIA"}
	ui_room_title({x+14,332},188,names[stage],vi[stage],LIGHT if unlocked else alpha(LIGHT,205))
	ui_secondary(tags[stage],vtag[stage],x+14,380,188,1.43,c)
	if !unlocked {
		ui_secondary("LOCKED","ĐÃ KHÓA",x+14,400,184,1.42,LIGHT)
	} else {
		ui_secondary("SELECTED" if selected else "OPEN","ĐÃ CHỌN" if selected else "ĐÃ MỞ",x+14,400,184,1.42,LIGHT if selected else c)
	}
	if unlocked {
		rl.DrawRing({x+57,302},14,16,40,355,38,c)
		rl.DrawCircle(i32(x+57),302,3,c)
		rl.DrawLineEx({x+71,302},{x+173,302},1.5,alpha(c,113))
		for j in 0..<stage+1 {
			rl.DrawCircle(i32(x+88+f32(j*18)),302,2.5,c)
		}
	} else {
		ui_card_lock({x+57,303},15)
	}
}

draw_preview_finish :: proc(g: ^Game) {
	rl.DrawRectangleGradientV(0,0,W,H,alpha(INK,182),alpha(INK,240))
	rw_card({290,169,700,356},GOLD,246)
	label("PRACTICE WING",320,199,1.8,TEAL)
	label("ROOM CLEARED",320,233,5.65,LIGHT)
	rw_text("Practice complete. Campaign records are unchanged.",321,297,22,LIGHT)
	if g.stage+1<ROOM_COUNT {
		n:=g.stage+1
		label("NEXT /",321,344,1.55,GOLD)
		tags:=RW_PRACTICE_TAGS
		previews:=RW_MECHANIC_PREVIEWS
		label(tags[n],395,344,1.55,GOLD)
		rw_text(previews[n],321,370,19,LIGHT)
	}
	a,b:[32]u8
	rw_key(ui_input_label(.Confirm,a[:]),321,448,85,GOLD)
	label("REPLAY ROOM",417,458,1.45,LIGHT)
	rw_key(ui_input_label(.Practice,b[:]),647,448,84,TEAL)
	ui_label("CHOOSE ROOM","CHỌN PHÒNG",740,458,1.45,LIGHT)
}
