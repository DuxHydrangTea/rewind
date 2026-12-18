package game

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

Challenge_UI :: struct {
	prior:^Game,
	menu:bool,
	selection:int,
	countdown:f32,
}
CHALLENGE_BUTTON :: Rect{674,606,514,49}
CHALLENGE_SECONDS :: f32(3)

challenge_ui_save :: proc(m:^Challenge_UI,g:^Game) {
	assert(g.mode==.Menu || g.mode==.Won || g.mode==.Over)
	m.prior^=g^
	m.menu,m.selection=true,0
	g.mode=.Challenge_Menu
}
challenge_ui_return :: proc(m:^Challenge_UI,g:^Game) {
	g^=m.prior^
	m.menu,m.countdown=false,0
}
challenge_ui_launch :: proc(m:^Challenge_UI,g:^Game,r:^Run_Recorder,id:int)->bool {
	g.rec=r
	if !launch_challenge(g,id) { return false }
	m.countdown=CHALLENGE_SECONDS
	g.mode=.Challenge_Countdown
	return true
}
challenge_ui_tick :: proc(m:^Challenge_UI,g:^Game,dt:f32) {
	if g.mode!=.Challenge_Countdown { return }
	m.countdown=max(0,m.countdown-clamp(dt,0,0.10))
	if m.countdown<=0.0001 { g.mode=.Play }
}
challenge_click :: proc(r:Rect) -> bool {
	if !rl.IsMouseButtonPressed(.LEFT) { return false }
	p,ok:=ui_pointer()
	return ok && rl.CheckCollisionPointRec(p,r)
}
challenge_row :: proc(i:int)->Rect { return {106,221+f32(i)*102,1068,85} }
challenge_ui_input :: proc(m:^Challenge_UI,g:^Game,r:^Run_Recorder,b:UI_Buttons,dt:f32) -> bool {
	if g.mode==.Challenge_Menu && m.menu {
		if b.back || rl.IsKeyPressed(.F5) || challenge_click({971,642,203,45}) { challenge_ui_return(m,g); return true }
		delta:=int(b.right || b.down)-int(b.left || b.up)
		m.selection=(m.selection+delta+CHALLENGE_COUNT)%CHALLENGE_COUNT
		for i in 0..<CHALLENGE_COUNT {
			if challenge_click(challenge_row(i)) {
				m.selection=i
				challenge_ui_launch(m,g,r,CHALLENGE_FIRST+i)
				return true
			}
		}
		if b.confirm { challenge_ui_launch(m,g,r,CHALLENGE_FIRST+m.selection) }
		return true
	}
	if g.mode==.Challenge_Countdown {
		if b.back || rl.IsKeyPressed(.F5) { g.mode=.Challenge_Menu; return true }
		challenge_ui_tick(m,g,dt)
		return true
	}
	if m.menu && g.challenge.id!=0 {
		if g.mode==.Won || g.mode==.Over {
			record_challenge_result_input(g.rec)
			if b.confirm { challenge_ui_launch(m,g,r,g.challenge.id); return true }
		}
		if g.mode!=.Rewinding && g.mode!=.Review && (b.back || (g.mode!=.Play && rl.IsKeyPressed(.F5))) {
			if g.mode==.Play || g.mode==.Pause { record_challenge_attempt(g.rec,g) }
			g.mode=.Challenge_Menu
			return true
		}
		return false
	}
	if g.challenge.id==0 && (g.mode==.Menu || g.mode==.Won || g.mode==.Over) &&
	   ((rl.IsKeyPressed(.F5) && !b.confirm && !b.back) || (g.mode==.Menu && challenge_click(CHALLENGE_BUTTON))) {
		challenge_ui_save(m,g)
		return true
	}
	return false
}
challenge_ui_hub :: proc() {
	rw_card(CHALLENGE_BUTTON,GOLD,244)
	ui_copy("F5 / Challenges: three optional timed or skill runs",
	        "F5 / Thử thách: ba lượt tính giờ hoặc kiểm kỹ năng",694,621,19,GOLD)
}

challenge_ui_board :: proc(m:^Challenge_UI) {
	block(0,0,W,H,alpha(INK,242))
	ui_copy("CHALLENGES","THỬ THÁCH",106,91,55,LIGHT)
	ui_copy("Optional tracks, separate from your normal run and records.",
	        "Lượt riêng, không thay đổi màn chơi hoặc kỷ lục thường.",106,166,22,TEAL)
	descs:=[CHALLENGE_COUNT]string{
		"Two Debts / Find the high ferry with one echo.",
		"Ga Gió / Wind Signs / Reach the exit within 4.33 seconds of active play.",
		"Ga Gió / Last Safe Step / At most three jumps; never fall back to a beacon.",
	}
	vis:=[CHALLENGE_COUNT]string{
		"Hai món nợ / Đi phà trên với một bóng.",
		"Ga Gió / Đọc hướng gió / Tới đích trong 4,33 giây điều khiển.",
		"Ga Gió / Bục sắp gãy / Tối đa ba cú nhảy, không hồi về cờ.",
	}
	for i in 0..<CHALLENGE_COUNT {
		spec:=challenge_info(CHALLENGE_FIRST+i)
		r:=challenge_row(i)
		c:=GOLD if m.selection==i else TEAL
		rw_card(r,c,247)
		number(spec.id,r.x+18,r.y+15,2,c)
		ui_copy(spec.title,spec.title_vi,i32(r.x)+103,i32(r.y)+12,22,LIGHT)
		ui_copy(descs[i],vis[i],i32(r.x)+103,i32(r.y)+48,18,LIGHT)
	}
	en,vi:="Confirm starts a 3-second countdown. Time counts only active play.",
	       "Xác nhận để đếm ngược ba giây. Chỉ tính lúc đang điều khiển."
	ui_copy(en,vi,107,578,21,TEAL)
	a,b,buf:[90]u8
	help:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Confirm,a[:]),ui_words("START","VÀO THỬ THÁCH"))
	ui_copy(help,help,108,654,21,GOLD)
	back:=fmt.bprintf(buf[:],"%s / %s",ui_input_label(.Back,b[:]),ui_words("BACK","QUAY LẠI"))
	rw_card({971,642,203,45},TEAL,243)
	ui_copy(back,back,986,657,18,LIGHT)
}

challenge_ui_countdown :: proc(m:^Challenge_UI) {
	block(0,0,W,H,alpha(INK,135))
	rw_card({390,196,500,314},GOLD,249)
	center_text("READY",640,235,3.4,TEAL)
	n:=clamp(int(math.ceil(m.countdown)),1,3)
	number(n,605,296,11,GOLD)
	ui_copy("Clock starts after the countdown.","Đồng hồ chạy sau khi đếm ngược.",438,408,21,LIGHT)
	block(414,462,452,5,SLATE)
	block(414,462,452*clamp(m.countdown/CHALLENGE_SECONDS,0,1),5,GOLD)
}

challenge_ui_metric :: proc(out:Challenge_Outcome,rules:Challenge_Rules,i:int,buf:[]u8)->(string,bool) {
	switch i {
	case 0:
		if rules.max_echoes<0 { return fmt.bprintf(buf,"%d",out.echoes),out.echo_ok }
		return fmt.bprintf(buf,"%d / %d",out.echoes,rules.max_echoes),out.echo_ok
	case 1:
		if rules.max_jumps<0 { return fmt.bprintf(buf,"%d",out.jumps),out.jump_ok }
		return fmt.bprintf(buf,"%d / %d",out.jumps,rules.max_jumps),out.jump_ok
	case 2:
		if rules.max_ticks<0 { return fmt.bprintf(buf,"%.2f s",f32(out.ticks)*STEP),out.time_ok }
		return fmt.bprintf(buf,"%.2f / %.2f s",f32(out.ticks)*STEP,f32(rules.max_ticks)*STEP),out.time_ok
	case:
		if rules.no_beacon { return fmt.bprintf(buf,"%d / 0",out.beacons),out.beacon_ok }
		return fmt.bprintf(buf,"%d",out.beacons),out.beacon_ok
	}
}

challenge_ui_meter :: proc(g:^Game) {
	if g.mode!=.Play || g.challenge.id==0 { return }
	out:=challenge_outcome(g)
	rules:=g.challenge.rules
	names:=[4]string{"ECHOES","JUMPS","ACTIVE","BEACON"}
	vi:=[4]string{"BÓNG","NHẢY","THỜI GIAN","VỀ CỜ"}
	for i in 0..<4 {
		x:=46+f32(i)*192
		buf:[38]u8
		s,ok:=challenge_ui_metric(out,rules,i,buf[:])
		c:=TEAL if ok else HOT
		rw_card({x,113,182,33},c,240)
		ui_copy(names[i],vi[i],i32(x)+9,124,14,c)
		ui_copy(s,s,i32(x)+85,124,14,LIGHT)
	}
}

challenge_ui_result :: proc(g:^Game) {
	out:=challenge_outcome(g)
	rules:=g.challenge.rules
	block(0,0,W,H,alpha(INK,225))
	color:=GOLD if out.passed else HOT
	rw_card({188,96,904,531},color,248)
	en,heading_vi:="CHALLENGE CLEAR","ĐẠT THỬ THÁCH"
	if !out.passed { en,heading_vi="GOAL REACHED / LIMIT MISSED","ĐẾN ĐÍCH / CHƯA ĐẠT ĐIỀU KIỆN" }
	if !out.reached { en,heading_vi="ATTEMPT ENDED / NO EXIT","KẾT THÚC / CHƯA TỚI ĐÍCH" }
	ui_copy(en,heading_vi,231,125,40,color)
	names:=[4]string{"Echoes / deaths","Actual jumps","Time in active play","Beacon returns"}
	vi:=[4]string{"Bóng / lần chết","Cú nhảy thực","Thời gian điều khiển","Lần về cờ"}
	for i in 0..<4 {
		y:=220+49*i
		buf:[65]u8
		s,ok:=challenge_ui_metric(out,rules,i,buf[:])
		ui_copy(names[i],vi[i],235,i32(y),22,LIGHT)
		ui_copy(s,s,635,i32(y),22,LIGHT)
		ui_copy("OK" if ok else "OVER LIMIT","ĐẠT" if ok else "VƯỢT GIỚI HẠN",
			862,i32(y),19,TEAL if ok else HOT)
	}
	if g.editor_room>0 {
		ui_copy("F2 / Return to Workshop","F2 / Về Workshop",230,563,22,TEAL)
		return
	}
	a,b,msg:[76]u8
	s:=fmt.bprintf(msg[:],"%s / %s      %s / %s",ui_input_label(.Confirm,a[:]),ui_words("RETRY","THỬ LẠI"),
		ui_input_label(.Back,b[:]),ui_words("CHALLENGE LIST","DANH SÁCH"))
	ui_copy(s,s,230,550,22,TEAL)
}

verify_challenge_ui :: proc() {
	g,prior:=new(Game),new(Game)
	defer free(g); defer free(prior)
	restart(g)
	g.mode=.Menu
	g.unlocked,g.serial=3,7
	m:=Challenge_UI{prior=prior}
	challenge_ui_save(&m,g)
	assert(g.mode==.Challenge_Menu && m.menu)
	assert(challenge_ui_launch(&m,g,nil,202))
	assert(g.mode==.Challenge_Countdown && g.challenge.id==202)
	for _ in 0..<29 {
		challenge_ui_tick(&m,g,0.1)
		step(g,{axis=1,jump=true})
	}
	assert(g.mode==.Challenge_Countdown && g.ticks==0 && g.challenge.jumps==0)
	challenge_ui_tick(&m,g,0.1)
	assert(g.mode==.Play && g.ticks==0)
	challenge_ui_return(&m,g)
	assert(g.mode==.Menu && g.unlocked==3 && g.serial==7 && g.challenge.id==0 && !m.menu)
	fmt.println("PASS L4 UI: 3s opt-in countdown never advances ticks/input; returning restores original session")
}
