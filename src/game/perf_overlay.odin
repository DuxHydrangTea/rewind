package game

import "core:fmt"
import rl "vendor:raylib"

PERF_PREVIEW_FULL :: Rect{64,390,216,51}
PERF_PREVIEW_LOW :: Rect{307,390,216,51}
PERF_PREVIEW_APPLY :: Rect{64,539,213,46}
PERF_PREVIEW_BACK :: Rect{310,539,213,46}

perf_toggle_chart :: proc() {
	perf_chart=!perf_chart
	if perf_chart { perf_ring={} }
	perf_message_en,perf_message_vi="",""
	perf_file_count=0
}

perf_inside :: proc(p:Vec,r:Rect) -> bool {
	return p.x>=r.x && p.x<r.x+r.width && p.y>=r.y && p.y<r.y+r.height
}

perf_control :: proc(g:^Game) -> bool {
	if render_quality_control() { return true }
	if perf_preview.choice!=.Off {
		pad:=ui_active_pad()
		s:=ui_settings()
		if rl.IsKeyPressed(.LEFT) || ui_pad_link.edge_x<0 || ui_key_held(s,.Left,pad,true) { perf_preview.choice=.Full }
		if rl.IsKeyPressed(.RIGHT) || ui_pad_link.edge_x>0 || ui_key_held(s,.Right,pad,true) { perf_preview.choice=.Low }
		if rl.IsKeyPressed(.F1) || ui_key_held(s,.Back,pad,true) { perf_preview_end(false); return true }
		if ui_key_held(s,.Confirm,pad,true) || rl.IsKeyPressed(.ENTER) { perf_preview_end(true); return true }
		if rl.IsMouseButtonPressed(.LEFT) {
			p,ok:=ui_pointer()
			if ok { perf_preview_click(p) }
		}
		return true
	}
	ctrl:=rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)
	if ctrl && rl.IsKeyPressed(.F12) { perf_toggle_chart(); return true }
	return false
}

perf_preview_click :: proc(p:Vec) {
	if perf_inside(p,PERF_PREVIEW_BACK) { perf_preview_end(false); return }
	if perf_inside(p,PERF_PREVIEW_APPLY) { perf_preview_end(true); return }
	if perf_inside(p,PERF_PREVIEW_FULL) { perf_preview.choice=.Full; return }
	if perf_inside(p,PERF_PREVIEW_LOW) { perf_preview.choice=.Low }
}

perf_draw_overlay :: proc(g:^Game) {
	if perf_preview.choice!=.Off {
		perf_preview_panel()
		perf_chart_draw(perf_preview_ring(&perf_preview),{796,209,447,260})
		return
	}
	if perf_chart { perf_chart_draw(&perf_ring,{796,209,447,260}) }
}

perf_chart_draw :: proc(r:^Perf_Ring,box:Rect) {
	rw_card(box,TEAL,239)
	x,y:=box.x+16,box.y
	ui_label("FRAME TIME / MS","THỜI GIAN KHUNG / MS",x,y+14,1.64,LIGHT)
	if r.count==0 {
		ui_copy("Collecting frames…","Đang lấy mẫu khung…",i32(x),i32(y)+66,18,TEAL)
		return
	}
	avg:=perf_means(r)
	last:=perf_at(r,r.count-1)
	buf:[128]u8
	title:=fmt.bprintf(buf[:],"%.1f MS / %d FPS CAP",last.frame,last.quality.cap)
	ui_label(title,title,x,y+39,1.32,GOLD)
	perf_plot(r,{x,y+65,box.width-32,83},last.quality.cap)
	perf_stat("UPDATE CPU","CPU CẬP NHẬT",avg.update,avg.updates,x,y+162)
	perf_stat("DRAW CPU","CPU DỰNG HÌNH",avg.draw,avg.draws,x+206,y+162)
	perf_stat("PRESENT + CAP","HIỂN THỊ + CHỜ",avg.present,avg.presents,x,y+193)
	ui_copy("GPU time not measured","Không đo thời gian GPU",i32(x)+4,i32(y)+226,15,LIGHT)
}

perf_plot :: proc(r:^Perf_Ring,b:Rect,cap:u8) {
	upper:=1000/f32(max(30,cap))
	for i in 0..<r.count { upper=max(upper,min(100.0,perf_at(r,i).frame)) }
	upper=max(upper*1.16,10.0)
	block(b.x,b.y,b.width,b.height,alpha(INK,241))
	budget:=min(upper,1000/f32(max(30,cap)))
	py:=b.y+b.height-b.height*budget/upper
	for i in 0..<24 { line(b.x+f32(i)*b.width/24,py,b.x+(f32(i)+0.52)*b.width/24,py,1,alpha(GOLD,124)) }
	dx:=b.width/f32(PERF_SAMPLES-1)
	first:=b.x+f32(PERF_SAMPLES-r.count)*dx
	prev:Vec
	for i in 0..<r.count {
		p:=Vec{first+f32(i)*dx,b.y+b.height-clamp(perf_at(r,i).frame/upper,0,1)*b.height}
		if i>0 { rl.DrawLineEx(prev,p,1.85,TEAL) }
		else { rl.DrawCircleV(p,1.8,TEAL) }
		prev=p
	}
}

perf_stat :: proc(en,vi:string,val:f32,n:int,x,y:f32) {
	buf:[36]byte
	number:=fmt.bprintf(buf[:],"%.2f MS",val) if n>0 else "--"
	ui_label(en,vi,x,y,1.21,LIGHT)
	ui_label(number,number,x,y+13,1.2,TEAL)
}

perf_preview_panel :: proc() {
	rw_card({48,285,492,317},GOLD,249)
	ui_label("QUALITY PREVIEW","XEM THỬ CHẤT LƯỢNG",64,309,2.35,LIGHT)
	ui_copy("Same frozen room. Settings stay unchanged until Apply.",
		"Cùng một cảnh đứng yên. Chỉ lưu khi bấm áp dụng.",67,351,16,LIGHT)
	perf_preview_button(PERF_PREVIEW_FULL,"FULL","ĐẦY ĐỦ",perf_preview.choice==.Full)
	perf_preview_button(PERF_PREVIEW_LOW,"LOW","THẤP",perf_preview.choice==.Low)
	perf_preview_avg(.Full,67,455)
	perf_preview_avg(.Low,311,455)
	ui_copy("Low: 25% particles, static background parallax.","Thấp: 25% hạt, không thị sai nền.",67,505,16,TEAL)
	a,b:[24]u8
	x,y:[80]u8
	key:=ui_input_label(.Confirm,a[:])
	back:=ui_input_label(.Back,b[:])
	en:=fmt.bprintf(x[:],"%s / %s",key,ui_words("APPLY","ÁP DỤNG"))
	vi:=fmt.bprintf(y[:],"%s / %s",back,ui_words("CANCEL","HỦY"))
	perf_preview_button(PERF_PREVIEW_APPLY,en,en,true)
	perf_preview_button(PERF_PREVIEW_BACK,vi,vi,false)
}

perf_preview_avg :: proc(which:Perf_Preset,x,y:i32) {
	r:=&perf_preview.groups[1 if which==.Low else 0]
	if r.count==0 { ui_copy("No samples yet","Chưa có mẫu",x,y,16,LIGHT); return }
	m:=perf_means(r)
	a,b,c,d:[68]u8
	frame:=fmt.bprintf(a[:],"%d FRAMES / %.1f MS",r.count,m.frame)
	fvi:=fmt.bprintf(b[:],"%d KHUNG / %.1f MS",r.count,m.frame)
	draw:=fmt.bprintf(c[:],"DRAW CPU %.2f MS",m.draw)
	dvi:=fmt.bprintf(d[:],"CPU DỰNG %.2f MS",m.draw)
	ui_copy(frame,fvi,x,y,16,LIGHT)
	ui_copy(draw,dvi,x,y+22,16,TEAL)
}

perf_preview_button :: proc(r:Rect,en,vi:string,selected:bool) {
	c:=GOLD if selected else TEAL
	rw_card(r,c,247)
	ui_copy(en,vi,i32(r.x)+14,i32(r.y)+16,17,c)
}
