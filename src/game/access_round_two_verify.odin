package game

import "core:fmt"
import "core:bytes"
import "core:mem"
import "core:strings"

verify_access_round_two :: proc() {
	assert(ui_hub_hit({76,316})==0 && ui_hub_hit({296,340})==-1)
	assert(ui_hub_hit({1090,367})==4 && ui_hub_step(0,-1)==5 && ui_hub_step(5,1)==0 && ui_hub_hit({1030,160})==5)
	verify_access_r2_modal()
	verify_access_r2_settings()
	fmt.println("PASS Round 2 UI: five hub targets, literal restart cancel, paused camera isolation, settings v1/v2, volume mixers, compact HUD and independent flash policy")
}

verify_access_r2_modal :: proc() {
	g:=new(Game)
	defer free(g)
	load_room(g,4)
	g.ticks=1707
	g.scroll=133
	g.time=14
	g.count=2
	buf:[100]u8
	saved_text:=ui_compact_value(g,buf[:])
	assert(strings.contains(saved_text,"2/12"))
	before:=new(Game)
	defer free(before)
	before^=g^
	ui_restart_modal={}
	defer { ui_restart_modal={}; ui_pause_view={} }
	consume,yes:=ui_restart_handle(g,{reset=true})
	assert(consume && !yes && ui_restart_modal.open && !ui_restart_modal.yes)
	consume,yes=ui_restart_handle(g,{confirm=true})
	assert(consume && !yes && !ui_restart_modal.open && bytes.equal(mem.ptr_to_bytes(g),mem.ptr_to_bytes(before)))
	consume,yes=ui_restart_handle(g,{reset=true})
	assert(consume && !yes)
	consume,yes=ui_restart_handle(g,{right=true,confirm=true})
	assert(consume && yes && bytes.equal(mem.ptr_to_bytes(g),mem.ptr_to_bytes(before)))
	g.mode=.Pause
	before^=g^
	for _ in 0..<40 { ui_pause_input(g,{axis=1},0.1) }
	assert(ui_room_scroll(g)==g.level.width-W && bytes.equal(mem.ptr_to_bytes(g),mem.ptr_to_bytes(before)))
	g.mode=.Play
	ui_pause_input(g,{},0)
	assert(ui_room_scroll(g)==133 && !ui_pause_view.active)
}

verify_access_r2_settings :: proc() {
	s:=ui_default_settings()
	s.vietnamese=true
	assert(ui_bind_key(&s,.Hint,.U))
	old:=ui_data_encode(s)
	s.master_volume,s.menu_volume,s.game_volume=60,50,25
	s.compact_hud,s.no_flashes=true,true
	data:=ui_data2_encode(s)
	recovered:UI_Bindings
	assert(ui_data_decode(&old,&recovered) &&
		recovered.vietnamese && recovered.keys[.Hint]==.U &&
		recovered.master_volume==100 && recovered.menu_volume==100 && recovered.game_volume==100 &&
		!recovered.no_flashes && !recovered.compact_hud)
	assert(ui_data2_decode(&data,&recovered) && recovered==s)
	assert(abs(ui_cue_gain(.Click,s)-0.096)<0.00001 && abs(ui_cue_gain(.Rewind,s)-0.048)<0.00001)
	s.menu_volume=0
	assert(ui_cue_gain(.Click,s)==0 && ui_cue_gain(.Stone,s)>0)
	s.game_volume,s.menu_volume=0,50
	assert(ui_cue_gain(.Click,s)>0 && ui_cue_gain(.Ready,s)==0)
	ui_reset_category(&s,.Audio)
	assert(s.master_volume==100 && s.menu_volume==100 && s.game_volume==100 && s.no_flashes && s.compact_hud && s.vietnamese)
	ui_reset_category(&s,.Accessibility)
	assert(!s.no_flashes && !s.compact_hud && s.master_volume==100 && s.vietnamese)
}
