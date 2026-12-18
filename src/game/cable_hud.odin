package game

import "core:fmt"

// One compact cable status readout. The selected trip is authoritative while
// riding; a lever can change the branch for the next ride, not the current one.
draw_cable_hud :: proc(g:^Game) {
	if !cable_station(g) || g.mode!=.Play { return }
	near:=cable_attach_index(g)
	attached:=cable_rider(g)
	if !attached && near<0 { return }
	r:=Rect{865,139,345,91}
	tr:=g.cable.trip
	ink:=LIGHT if ui_high_contrast() else TEAL
	rw_card(r,ink,249)
	a,j,out:[112]u8
	if !attached {
		cable_art_reel({r.x+21,r.y+23},8,ink)
		ui_label("GRIP IN REACH","CÓ THỂ BÁM",r.x+39,r.y+17,1.43,LIGHT)
		key:=ui_input_label(.Action,a[:])
		text:=fmt.bprintf(out[:],"%s / %s",key,ui_words("Grip the cable","Bám vào cáp"))
		profile_help_copy(text,text,i32(r.x)+14,i32(r.y)+51,18,20,ink,308)
		return
	}
	rail:=g.cable.layout.rails[tr.rail]
	branch:="B" if tr.alternate else "A"
	cable_endpoint_icon({r.x+21,r.y+23},tr.alternate,true,7,ink)
	if rail.group>=0 {
		header:=fmt.bprintf(out[:],"%s %s",ui_words("RIDING BRANCH","ĐANG THEO NHÁNH"),branch)
		ui_label(header,header,r.x+39,r.y+16,1.32,LIGHT)
	} else { ui_label("RIDING CABLE","ĐANG BÁM CÁP",r.x+39,r.y+16,1.42,LIGHT) }
	f:=clamp(f32(tr.progress)/f32(max(1,rail.ticks)),0,1)
	block(r.x+15,r.y+35,315,4,SLATE)
	block(r.x+15,r.y+35,315*f,4,ink)
	text:=fmt.bprintf(out[:],"%s / %s  |  %s / %s",ui_input_label(.Jump,j[:]),ui_words("Jump","Nhảy"),ui_input_label(.Action,a[:]),ui_words("Drop","Buông"))
	profile_help_copy(text,text,i32(r.x)+14,i32(r.y)+46,16,18,LIGHT,309)
	if cable_safe_detach(g,g.hero.body) {
		profile_help_copy("Clear stone below","Có nền trống ngay dưới",i32(r.x)+14,i32(r.y)+69,15,17,ink,309)
	} else {
		profile_help_copy("Check footing before release","Xem chỗ đáp trước khi buông",i32(r.x)+14,i32(r.y)+69,15,17,ink,309)
	}
}
