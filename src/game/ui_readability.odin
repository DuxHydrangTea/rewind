package game

import ui "../ui"
import rl "vendor:raylib"

// This is the only place that couples scalable secondary copy to the actual
// app viewport; ui.Dense_Scale and ui.Wrap_Two know none of the game state.
ui_label_scale :: proc(preferred,min_pixels:f32) -> f32 {
	view:=ui_window_rect()
	return min(2.34,ui.Dense_Scale(preferred,view.width/f32(W),min_pixels))
}

ui_secondary :: proc(en,vi:string,x,y,width,preferred:f32,c:rl.Color) {
	s:=ui_label_scale(preferred,9.5)
	ui.Draw(ui_words(en,vi),x,y,s,c,width)
}

ui_card_focus :: proc(r:Rect) {
	ui.Draw_Focus(r,LIGHT,INK)
}

ui_card_lock :: proc(p:Vec,r:f32) {
	ui.Draw_Lock(p,r,LIGHT,INK)
}

// Lower art and hit targets remain untouched. The two title rows end before
// the caption band; one-line titles can grow without moving the icon.
ui_room_title :: proc(p:Vec,width:f32,en,vi:string,c:rl.Color=LIGHT) {
	s:=ui_label_scale(2.25 if !ui_large_hud() else 2.32,10.5)
	l:=ui.Wrap_Two(ui_words(en,vi),s,width)
	ui.Draw(l.first,p.x,p.y,l.scale,c,width)
	if l.second!="" { ui.Draw(l.second,p.x,p.y+22,l.scale,c,width) }
}

// This strip sits inside the *existing* collider. Neighboring dark and light
// lines give a legible footing even against a light backdrop. Body opacity,
// numbering, collisions and color remain canonical; retired echoes don't lie.
draw_echo_top :: proc(b:Rect,fade:f32) {
	if b.width<5 || fade<=0 { return }
	// Keep the original two-pixel teal crest at the physical collision y.
	block(b.x,b.y+2,b.width,4,alpha(INK,247*fade))
	block(b.x+2,b.y+2,b.width-4,2,alpha(LIGHT,240*fade))
	block(b.x+2,b.y+4,2,1,alpha(LIGHT,225*fade))
	block(b.x+b.width-4,b.y+4,2,1,alpha(LIGHT,225*fade))
}
