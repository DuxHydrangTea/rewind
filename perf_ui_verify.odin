package main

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
	d.cap=50
	d.checksum=ui_data3_digest(&d)
	assert(!ui_data3_decode(&d,&t))
}
