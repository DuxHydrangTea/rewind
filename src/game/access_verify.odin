package game

import "core:fmt"
import rl "vendor:raylib"

// Pure in-process checks used by --verify; isolated second-process persistence
// and actual Raylib window/display tests are separate from this suite.
verify_access_round_one :: proc() {
	s:=ui_default_settings()
	assert(ui_bind_key(&s,.Hint,.U))
	assert(ui_bind_pad(&s,.Hint,.RIGHT_THUMB))
	s.vietnamese,s.reduce_motion,s.dead_zone=true,true,0.35
	d:=ui_data_encode(s)
	t:UI_Bindings
	assert(ui_data_decode(&d,&t) && s==t)
	d.zone=2
	assert(!ui_data_decode(&d,&t) && s==t)
	ui_reset_category(&t,.Keyboard)
	assert(t.keys[.Hint]==.H && t.pad==s.pad && t.vietnamese && t.reduce_motion)
	ui_reset_category(&t,.Controller)
	assert(t.pad[.Hint]==.LEFT_TRIGGER_1 && t.dead_zone==0.24 && t.vietnamese && t.reduce_motion)
	ui_reset_category(&t,.Accessibility)
	assert(!t.reduce_motion && t.vietnamese)
	ui_reset_category(&t,.Language)
	assert(t==ui_default_settings())
	assert(!ui_bind_key(&t,.Left,rl.KeyboardKey.F11))
	verify_access_input()
	verify_access_coords()
	a,b,c:=ui_vi_parts('ắ')
	assert(a=='A' && b==1 && c==2)
	a,b,c=ui_vi_parts('Ự')
	assert(a=='U' && b==3 && c==5)
	fmt.println("PASS access #1–6/#25–26: settings codec and resets, focus/controller gate, accent components, shared viewport inverse")
}

verify_access_input :: proc() {
	f:UI_Focus_State
	assert(!ui_focus_step(&f,true,true).block)
	a:=ui_focus_step(&f,false,false)
	assert(a.block && a.pause)
	a=ui_focus_step(&f,true,false)
	assert(a.block && !a.pause)
	assert(ui_focus_step(&f,true,true).block && !ui_focus_step(&f,true,true).block)
	p:UI_Pad_Link={id=-1}
	assert(!ui_pad_step(&p,2,false,1,1) && !p.armed)
	assert(!ui_pad_step(&p,2,true,0,0) && p.armed && p.edge_x==0)
	assert(!ui_pad_step(&p,2,false,1,0) && p.edge_x==1)
	assert(!ui_pad_step(&p,2,false,1,0) && p.edge_x==0)
	assert(ui_pad_step(&p,-1,true,0,0) && !p.armed)
	assert(!ui_pad_step(&p,3,false,1,0) && p.id==3 && !p.armed && p.edge_x==0)
}

verify_access_coords :: proc() {
	p,ok:=ui_screen_point({500,400},1000,800)
	assert(ok && abs(p.x-640)<0.01 && abs(p.y-360)<0.01)
	_,ok=ui_screen_point({500,30},1000,800)
	assert(!ok)
	p,ok=ui_screen_point({800,360},1600,720)
	assert(ok && p==(Vec{640,360}))
	_,ok=ui_screen_point({1500,360},1600,720)
	assert(!ok)
}
