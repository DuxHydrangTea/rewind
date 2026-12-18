package game

import "core:fmt"
import rl "vendor:raylib"

// Pure checks: no window/audio device, settings writes, or controller required.
verify_ui_features :: proc() {
	verify_ui_bindings()
	verify_ui_room_aids()
	verify_ui_waveforms()
	assert(ui_letterbox(1280,800)==(Rect{0,40,1280,720}))
	assert(ui_letterbox(1600,720)==(Rect{160,0,1280,720}))
	assert(ui_letterbox(0,720)==(Rect{}))
	fmt.println("PASS UI: staged hints, actual Assist trace, death type, surface type, cue PCM, remapping/dead zone, independent options and letterbox")
}

verify_ui_bindings :: proc() {
	s:=ui_default_settings()
	assert(s.keys[.Left]==.A && s.keys[.Jump]==.SPACE && s.aliases)
	assert(ui_bind_key(&s,.Jump,.A))
	assert(s.keys[.Left]==.SPACE && s.keys[.Jump]==.A && !s.aliases)
	reserved:=[?]rl.KeyboardKey{.F1,.F2,.F3,.F4,.F5,.F6,.F7,.F8,.C,.N}
	for key in reserved { assert(!ui_bind_key(&s,.Jump,key)) }
	assert(ui_bind_pad(&s,.Action,.RIGHT_FACE_DOWN))
	assert(s.pad[.Jump]==.RIGHT_FACE_LEFT && !ui_bind_pad(&s,.Jump,.MIDDLE))
	assert(ui_dead_zone(0.2,0.25)==0 && abs(ui_dead_zone(-0.625,0.25)+0.5)<0.0001)
	left:=ui_one_hand_settings(s)
	assert(left.keys[.Left]==.A && left.keys[.Right]==.D && left.keys[.Action]==.E && left.keys[.Hint]==.B)
	s.reduce_motion=true
	assert(!s.large_hud && !s.contrast && s.jump_guide)
}

verify_ui_room_aids :: proc() {
	g:Game
	for room in 0..<ROOM_COUNT {
		g.stage=room
		a,b,c:=ui_hint_text(&g,1),ui_hint_text(&g,2),ui_hint_text(&g,3)
		assert(ui_hint_text(&g,0)=="" && a!="" && b!="" && c!="" && a!=b && b!=c)
	}
	for i in 1..=annex_count {
		g.annex_id=i
		assert(ui_hint_text(&g,1)!="" && ui_hint_text(&g,2)!=ui_hint_text(&g,3))
	}
	g.annex_id=0
	load_room(&g,0)
	before:=g.hero
	a:=ui_jump_trace(&g,1)
	assert(a.count>8 && a.landed && !a.unsafe)
	assert(a.points[0].y<before.body.y+PH && g.hero==before)
	assert(ui_landing_kind(&g,0)==.Stone && ui_landing_kind(&g,ECHO_BASE)==.Echo)
	load_room(&g,2)
	assert(ui_landing_kind(&g,1)==.Ferry)
	assert(ui_cause_text(.Thorns)=="THORNS" && ui_cause_text(.Laser)=="LASER" && ui_cause_text(.Void)=="FALL")
}

verify_ui_waveforms :: proc() {
	buf,last:[2000]i16
	for cue in UI_Cue {
		ui_pcm_cue(buf[:],cue)
		assert(buf[0]==0 && buf[len(buf)-1]==0 && buf!=last)
		last=buf
	}
}
