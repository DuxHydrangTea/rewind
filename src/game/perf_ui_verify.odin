package game

import "core:fmt"
import "core:strings"

// Pure checks; the verifier does not open a window or read/write a real profile.
verify_perf_ui :: proc() {
	q:=perf_default_quality()
	assert(q==(Perf_Quality{60,100,true}))
	assert(perf_preset({120,80,true},.Low)==(Perf_Quality{120,25,false}))
	assert(perf_preset({30,20,false},.Full)==(Perf_Quality{30,100,true}))
	assert(perf_cap_delta(30,-1)==30 && perf_cap_delta(30,1)==60)
	assert(perf_cap_delta(60,1)==120 && perf_cap_delta(120,1)==120)
	assert(perf_ms(0.00325)==3.25 && perf_ms(-1)==0 && perf_ms(1000)==60_000)
	verify_perf_ring()
	verify_perf_settings()
	verify_render_quality_draft()
	fmt.println("PASS perf #1–7: opt-in ring and aligned CPU stages, draft quality/caps, old settings and private CSV schema")
}

verify_perf_ring :: proc() {
	r:Perf_Ring
	for i in 0..<PERF_SAMPLES+31 {
		perf_push(&r,{frame=f32(i),update=3.25,draw=5.5,present=7.75,
			update_measured=true,draw_measured=true,present_measured=true})
	}
	assert(r.count==PERF_SAMPLES && perf_at(&r,0).frame==31)
	assert(perf_at(&r,r.count-1).frame==PERF_SAMPLES+30)
	m:=perf_means(&r)
	assert(m.update==3.25 && m.draw==5.5 && m.present==7.75)
	out:=strings.builder_make()
	defer strings.builder_destroy(&out)
	rings:=[1]^Perf_Ring{&r}
	perf_report_builder(&out,rings[:])
	s:=strings.to_string(out)
	assert(strings.contains(s,"present_and_cap_wall_ms") &&
		strings.contains(s,"gpu_time_measured") &&
		strings.contains(s,"simulation_hz"))
	assert(!strings.contains(s,"username") && !strings.contains(s,"profile") && !strings.contains(s,"input"))
}

verify_perf_settings :: proc() {
	s:=ui_default_settings()
	s.vietnamese=true
	s.reduce_motion=true
	s.no_flashes=true
	s.game_volume=30
	old:=ui_data2_encode(s)
	s.quality={120,25,false}
	d:=ui_data3_encode(s)
	t:UI_Bindings
	assert(ui_data2_decode(&old,&t) && t.quality==perf_default_quality())
	assert(t.vietnamese && t.reduce_motion && t.no_flashes && t.game_volume==30)
	assert(ui_data3_decode(&d,&t) && t==s)
	assert(t.render_scale==100 && !t.render_adaptive)
	s.render_scale,s.render_adaptive,s.vietnamese=75,true,false
	v4:=ui_data4_encode(s)
	assert(ui_data4_decode(&v4,&t) && t==s)
	v4.scale=99
	v4.checksum=ui_data4_digest(&v4)
	assert(ui_data4_decode(&v4,&t) && t.render_scale==100 && !t.render_adaptive && !t.vietnamese)
	v4.checksum~=1
	assert(!ui_data4_decode(&v4,&t))
	d.cap=50
	d.checksum=ui_data3_digest(&d)
	assert(!ui_data3_decode(&d,&t))
}

// The navigation step is shared by native keyboard and software gamepad
// edge inputs; canceled drafts never call the disk writer or apply quality.
verify_render_quality_draft :: proc() {
	started,settings,open:=ui_settings_loaded,ui_settings_state,ui_settings_open
	old_draft,old_preview:=render_quality_draft,world_scale_preview
	defer {
		ui_settings_loaded,ui_settings_state,ui_settings_open=started,settings,open
		render_quality_draft,world_scale_preview=old_draft,old_preview
	}
	ui_settings_loaded,ui_settings_state,ui_settings_open=true,ui_default_settings(),true
	original:=ui_settings_state
	render_quality_open()
	assert(!ui_settings_open && world_scale_preview==100)
	render_quality_step(-1,0,false,false)
	assert(render_quality_draft.scale==75 && world_scale_preview==75)
	render_quality_step(-1,0,false,false)
	assert(render_quality_draft.scale==50 && world_scale_preview==50)
	render_quality_step(0,1,true,false)
	assert(render_quality_draft.adaptive && ui_settings_state==original)
	render_quality_step(0,2,false,false)
	render_quality_step(1,0,false,false)
	assert(render_quality_draft.focus==.Cancel)
	render_quality_step(0,0,true,false)
	assert(!render_quality_draft.open && world_scale_preview==0 && ui_settings_open && ui_settings_state==original)
	assert(!perf_inside({RENDER_QUALITY_LINK.x+RENDER_QUALITY_LINK.width,RENDER_QUALITY_LINK.y},RENDER_QUALITY_LINK))
	assert(render_quality_percent(-1)==50 && render_quality_percent(3)==100)
}
