package game

import "core:fmt"
import narrative "../story"
import ui "../ui"
import rl "vendor:raylib"

STATION_LOG_TITLE_EN :: "Linh’s Station Log"
STATION_LOG_TITLE_VI :: "Sổ Trạm của Linh"
STATION_LOG_BG :: rl.Color{12,20,32,255}
STATION_LOG_PAPER :: rl.Color{19,31,45,255}
STATION_LOG_HUB :: Rect{374,83,178,26}
STATION_LOG_RIGHT :: Rect{471,147,730,438}
STATION_LOG_READ :: Rect{493,505,224,46}
STATION_LOG_PREV :: Rect{493,505,224,46}
STATION_LOG_NEXT :: Rect{934,505,243,46}
STATION_LOG_CONTINUE :: Rect{91,632,374,48}
STATION_LOG_REHEARSE :: Rect{482,632,373,48}
STATION_LOG_BACK :: Rect{864,632,320,48}
STATION_LOG_CAPTION_W :: f32(655)

story_journal_link_click :: proc() -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,STATION_LOG_HUB)
}

draw_story_journal_link :: proc() {
	r:=STATION_LOG_HUB
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else TEAL
	rw_card(r,c,250)
	if hover { ui_card_focus(r) }
	ui.Draw_Station_Log_Page({r.x+14,r.y+13},6,true,LIGHT)
	ui_secondary("Station Log","Sổ Trạm",r.x+24,r.y+6,119,1.48,LIGHT)
}

station_log_chapter_rect :: proc(chapter:int) -> Rect { return {88,163+f32(clamp(chapter,1,ROOM_COUNT)-1)*75,354,64} }
station_log_scene_rect :: proc(scene:int) -> Rect { return {493,226+f32(clamp(scene,0,3))*62,685,52} }

story_journal_at :: proc(v:Story_Journal_View,p:Vec) -> (Story_Journal_Action,int) {
	if !v.open { return .None,0 }
	if rl.CheckCollisionPointRec(p,STATION_LOG_BACK) { return .Back,0 }
	if !v.reading && v.can_continue && rl.CheckCollisionPointRec(p,STATION_LOG_CONTINUE) { return .Continue,0 }
	if !v.reading && v.can_rehearse && rl.CheckCollisionPointRec(p,STATION_LOG_REHEARSE) { return .Rehearse,0 }
	if v.reading {
		if v.page>0 && rl.CheckCollisionPointRec(p,STATION_LOG_PREV) { return .Previous,0 }
		if v.page+1<v.total && rl.CheckCollisionPointRec(p,STATION_LOG_NEXT) { return .Next,0 }
		return .None,0
	}
	for i in 1..=ROOM_COUNT {
		if rl.CheckCollisionPointRec(p,station_log_chapter_rect(i)) { return .Chapter,i }
	}
	if !station_log_earned(v,v.chapter) { return .None,0 }
	for i in 0..<min(v.scene_count,len(v.scenes)) {
		if rl.CheckCollisionPointRec(p,station_log_scene_rect(i)) { return .Scene,i }
	}
	if v.can_read && rl.CheckCollisionPointRec(p,STATION_LOG_READ) { return .Read,0 }
	return .None,0
}

story_journal_mouse :: proc(v:Story_Journal_View) -> (Story_Journal_Action,int) {
	if rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		if ok { return story_journal_at(v,p) }
	}
	return .None,0
}

station_log_earned :: proc(v:Story_Journal_View,chapter:int) -> bool {
	return chapter>=1 && chapter<=clamp(v.ledger.cleared,0,ROOM_COUNT)
}

station_log_scene_name :: proc(k:narrative.Scene_Kind) -> (en,vi:string) {
	switch k {
	case .Prologue: return "First call","Cuộc gọi đầu"
	case .Contact: return "Station call","Cuộc gọi tại trạm"
	case .Exit: return "After crossing","Sau khi qua trạm"
	case .Optional: return "Extra call","Cuộc gọi thêm"
	case .Finale: return "Final call","Cuộc gọi cuối"
	}
	return "",""
}

station_log_chapters :: proc(v:Story_Journal_View) {
	p,pointed:=ui_pointer()
	for i in 1..=ROOM_COUNT {
		r:=station_log_chapter_rect(i)
		active:=i==v.chapter
		lit:=GOLD if active else (LIGHT if ui_high_contrast() || (pointed && !v.reading && rl.CheckCollisionPointRec(p,r)) else TEAL)
		rw_card(r,lit,252)
		if active && !v.focus_scene { ui_card_focus(r) }
		earned:=station_log_earned(v,i)
		ui.Draw_Station_Log_Page({r.x+26,r.y+30},9,earned,LIGHT)
		buf:[36]u8
		stem:=fmt.bprintf(buf[:],"%s %d",ui_words("Chapter","Chương"),i)
		ui_secondary(stem,stem,r.x+48,r.y+10,285,1.61,lit)
		if earned {
			ui_copy_fit(narrative.Chapter(i-1,false),narrative.Chapter(i-1,true),i32(r.x+48),i32(r.y+31),20,LIGHT,286)
		} else { ui_secondary("Locked page","Trang chưa mở",r.x+48,r.y+33,267,1.71,LIGHT) }
	}
}

station_log_lines :: proc(s:string,x,y,w:f32,em:f32) {
	scale:=ui_label_scale(em,10.3)
	paragraph:=ui.Wrap_Story(s,scale,w)
	for i in 0..<paragraph.n { ui.Draw(paragraph.lines[i],x,y+f32(i)*24,scale,LIGHT,w) }
}

station_log_status_words :: proc(storage:Story_Receipt_Status) -> (en,vi:string) {
	switch storage {
	case .Disabled: en,vi="Saving is off for this visit.","Lượt này đang tắt lưu."
	case .Empty: en,vi="No saved chapter yet.","Chưa có chương nào được lưu."
	case .Ready:
		en,vi="Progress saves at the end of a chapter.","Lưu tiến độ khi hoàn tất chương."
	case .Corrupt:
		en,vi="A save is damaged. No new progress will save.","Mốc lưu bị lỗi. Chưa thể lưu thêm tiến độ."
	case .Mismatch:
		en,vi="A save does not match this build. No new progress will save.","Có mốc không khớp bản này. Chưa thể lưu thêm tiến độ."
	case .Unavailable:
		en,vi="Storage is unavailable. No new progress will save.","Không truy cập được bộ lưu. Chưa thể lưu thêm tiến độ."
	}
	return
}

station_log_status :: proc(v:Story_Journal_View) {
	c:=LIGHT if ui_high_contrast() else TEAL
	storage:=v.ledger.status
	buf:[91]u8
	text:=fmt.bprintf(buf[:],"%s %d / %d",ui_words("Completed chapters","Chương đã hoàn tất"),clamp(v.ledger.cleared,0,ROOM_COUNT),ROOM_COUNT)
	ui_secondary(text,text,92,543,352,1.78,LIGHT)
	en,vi:=station_log_status_words(storage)
	status:=ui.Wrap_Two(ui_words(en,vi),ui_label_scale(1.63,9.7),347)
	ui.Draw(status.first,92,566,status.scale,c,347)
	if status.second!="" { ui.Draw(status.second,92,587,status.scale,c,347) }
	if v.ledger.cleared>0 && v.next_chapter>=1 && v.next_chapter<=ROOM_COUNT {
		msg:=fmt.bprintf(buf[:],"%s %d",ui_words("Resume at start of chapter","Tiếp từ đầu chương"),v.next_chapter)
		ui_secondary(msg,msg,92,609,362,1.58,LIGHT)
	}
}

station_log_button :: proc(r:Rect,icon:ui.Action_Icon,en,vi:string,bind:UI_Action,keyed:=true) {
	p,ok:=ui_pointer()
	hover:=ok && rl.CheckCollisionPointRec(p,r)
	c:=LIGHT if hover || ui_high_contrast() else TEAL
	rw_card(r,c,252)
	if hover { ui_card_focus(r) }
	ui.Draw_Icon(icon,{r.x+21,r.y+r.height/2},8,LIGHT)
	if !keyed {
		ui_secondary(en,vi,r.x+40,r.y+13,r.width-50,1.72,LIGHT)
		return
	}
	key:[27]u8
	buf:[125]u8
	s:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(bind,key[:]),ui_words(en,vi))
	ui_secondary(s,s,r.x+40,r.y+13,r.width-50,1.72,LIGHT)
}

station_log_reader :: proc(v:Story_Journal_View) {
	// A locked chapter cannot leak stale data even if the previous visible
	// state was an earned quote. No line or speaker is indexed before this.
	if !v.line_ok || !station_log_earned(v,v.chapter) || v.scene<0 || v.scene>=v.scene_count || v.scene>=len(v.scenes) { return }
	vn:=ui_settings().vietnamese
	e:=v.scenes[v.scene]
	line_now:=v.line
	name,_,_,icon:=story_speaker_look(line_now.speaker,v.chapter==5 && v.ledger.cleared>=5 && e.beat==.Contact_5)
	c:=story_visual_ink(line_now.speaker)
	ui_copy_fit(narrative.Chapter(v.chapter-1,false),narrative.Chapter(v.chapter-1,true),495,164,28,LIGHT,655)
	a,b:=station_log_scene_name(e.kind)
	ui_secondary(a,b,498,199,537,1.64,c)
	buf:[42]u8
	msg:=fmt.bprintf(buf[:],"%d / %d",v.page+1,v.total)
	ui_secondary(msg,msg,1070,202,105,1.63,LIGHT)
	rw_card({496,231,98,75},c,247)
	ui.Draw_Story_Identity(icon,{545,269},33,c,INK)
	ui_copy_fit(name,name,618,247,28,LIGHT,240)
	caption:=line_now.vi if vn else line_now.en
	station_log_lines(caption,499,328,STATION_LOG_CAPTION_W,2.22 if !ui_large_hud() else 2.32)
	if v.page>0 { station_log_button(STATION_LOG_PREV,.Back,"Previous line","Lời trước",.Left) }
	if v.page+1<v.total { station_log_button(STATION_LOG_NEXT,.Continue,"Next line","Lời tiếp",.Right) }
	ui_secondary("Up / Down: Scene   ·   Read-only dialogue","Lên / xuống: Chọn đoạn   ·   Chỉ đọc lời thoại",498,565,686,1.58,LIGHT)
}

station_log_voices :: proc(v:Story_Journal_View) -> [narrative.Speaker]bool {
	voices:[narrative.Speaker]bool
	if !station_log_earned(v,v.chapter) { return voices }
	// All samples come from the already-earned scene selection. The cover
	// motif never consults this list and unearned portraits are not drawn.
	for k in 0..<min(v.scene_count,len(v.scenes)) {
		for ln in narrative.Lines(v.scenes[k].beat) { voices[ln.speaker]=true }
	}
	return voices
}

draw_station_log_voices :: proc(v:Story_Journal_View) {
	voices:=station_log_voices(v)
	if !voices[.Linh] && !voices[.Mai] && !voices[.Kha] { return }
	ui_secondary("Voices in this chapter","Giọng trong chương",743,521,199,1.45,LIGHT)
	x:=f32(963)
	for who in narrative.Speaker {
		if !voices[who] { continue }
		name,_,_,icon:=story_speaker_look(who,v.chapter==5 && v.ledger.cleared>=5)
		c:=story_visual_ink(who)
		ui.Draw_Story_Identity(icon,{x,520},15,c,INK)
		ui_face_center(name,name,x,541,1.31,LIGHT)
		x+=72
	}
}

station_log_browse :: proc(v:Story_Journal_View) {
	if !station_log_earned(v,v.chapter) || v.scene_count==0 {
		// Same face, generic copy and no actor art for every still-locked
		// page, even when the player changes focus with a controller.
		ui.Draw_Station_Log_Page({836,285},31,false,LIGHT)
		ui_face_center("Page locked","Trang chưa mở",836,348,2.7,LIGHT)
		ui_face_center("Finish the chapter to save its dialogue.","Hoàn tất chương để lưu lại lời thoại.",836,397,1.84,LIGHT)
		return
	}
	ui_copy_fit(narrative.Chapter(v.chapter-1,false),narrative.Chapter(v.chapter-1,true),495,165,28,LIGHT,662)
	ui_secondary("Unlocked dialogue","Lời thoại đã mở",498,198,678,1.58,TEAL if !ui_high_contrast() else LIGHT)
	p,hit:=ui_pointer()
	for i in 0..<min(v.scene_count,len(v.scenes)) {
		r:=station_log_scene_rect(i)
		selected:=i==v.scene
		color:=GOLD if selected else (LIGHT if ui_high_contrast() || (hit && rl.CheckCollisionPointRec(p,r)) else TEAL)
		rw_card(r,color,251)
		if selected && v.focus_scene { ui_card_focus(r) }
		ui.Draw_Station_Log_Page({r.x+20,r.y+26},8,true,LIGHT)
		a,b:=station_log_scene_name(v.scenes[i].kind)
		ui_secondary(a,b,r.x+41,r.y+17,r.width-58,1.81,LIGHT)
	}
	if v.can_read { station_log_button(STATION_LOG_READ,.Continue,"Read scene","Đọc đoạn này",.Confirm) }
	draw_station_log_voices(v)
	a,b:[23]u8
	buf:[128]u8
	x:=fmt.bprintf(buf[:],"%s / %s: %s   ·   %s",ui_input_label(.Left,a[:]),ui_input_label(.Right,b[:]),
	    ui_words("Choose column","Chọn cột"),ui_words("Up / Down: Select","Lên / xuống: Chọn mục"))
	ui_secondary(x,x,498,565,679,1.53,LIGHT)
}

draw_story_journal :: proc(g:^Game) {
	v:=story_journal_view(g)
	if !v.open { return }
	block(0,0,W,H,STATION_LOG_BG)
	ui_label(STATION_LOG_TITLE_EN,STATION_LOG_TITLE_VI,81,54,5.25,LIGHT)
	ui_copy("Read what you've reached in The Last Five Seconds.","Đọc lại phần đã đi qua trong Năm giây còn lại.",84,114,20,TEAL if !ui_high_contrast() else LIGHT)
	art:=Rect{946,44,205,87}
	ui.Draw_Station_Log_Cover(art,LIGHT,STATION_LOG_PAPER,TEAL if !ui_high_contrast() else LIGHT)
	story_log_group:=STATION_LOG_RIGHT
	rw_card(story_log_group,TEAL,253)
	block(story_log_group.x+4,story_log_group.y+4,story_log_group.width-8,story_log_group.height-8,STATION_LOG_PAPER)
	station_log_chapters(v)
	station_log_status(v)
	if v.reading { station_log_reader(v) }
	else { station_log_browse(v) }
	if !v.reading && v.can_continue {
		if v.ledger.cleared==0 { station_log_button(STATION_LOG_CONTINUE,.Continue,"Start story","Bắt đầu câu chuyện",.Action) }
		else { station_log_button(STATION_LOG_CONTINUE,.Continue,"Continue from checkpoint","Tiếp từ mốc",.Action) }
	}
	if !v.reading && v.can_rehearse { station_log_button(STATION_LOG_REHEARSE,.Continue,"Rehearse chapter, no saving","Tập lại chương, không lưu",.Practice) }
	if v.reading { station_log_button(STATION_LOG_BACK,.Back,"Back to log","Về sổ trạm",.Back) }
	else { station_log_button(STATION_LOG_BACK,.Back,"Close log","Đóng sổ",.Back) }
}

// Only new receipt/rehearsal states add a notice to the live Story scene.
// It fits between the life icons and both versions of the caption card.
draw_story_journal_notice :: proc(g:^Game) {
	if story_save_failed(g) {
		rw_card({772,68,443,52},HOT,251)
		ui.Draw_Icon(.Warning,{791,86},8,LIGHT)
		ui_secondary("Chapter could not be saved","Không lưu được chương này",810,76,389,1.58,LIGHT)
		ui_secondary("Next visit uses the previous saved progress.","Lần sau dùng tiến độ đã lưu trước đó.",810,99,389,1.42,LIGHT)
	} else if story_rehearsing(g) && !story_rehearsal_done(g) {
		rw_card({861,72,354,39},TEAL,251)
		ui.Draw_Station_Log_Page({882,91},7,true,LIGHT)
		ui_secondary("Chapter rehearsal / No saving","Tập lại chương / Không lưu",899,82,305,1.54,LIGHT)
	}
}
