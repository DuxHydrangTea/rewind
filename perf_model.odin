package main

import rl "vendor:raylib"

Perf_Quality :: struct {cap,particles:u8,parallax:bool}
Perf_Preset :: enum {Off,Full,Low}
PERF_SAMPLES :: 144
PERF_STEP_HZ :: 120
Perf_Sample :: struct {
	frame,update,draw,present:f32, // milliseconds
	width,height:i32,
	quality:Perf_Quality,
	preset:Perf_Preset,
	hidden,reduced_motion,no_flashes:bool,
	update_measured,draw_measured,present_measured:bool,
}
Perf_Ring :: struct {samples:[PERF_SAMPLES]Perf_Sample,at,count:int}
Perf_Preview :: struct {
	choice:Perf_Preset,
	return_settings:bool,
	groups:[2]Perf_Ring,
}
perf_preview:Perf_Preview
perf_chart:bool
perf_ring:Perf_Ring
perf_pending:Perf_Sample
perf_pending_valid:bool
perf_started:f64

perf_default_quality :: proc() -> Perf_Quality { return {60,100,true} }
perf_valid_quality :: proc(q:Perf_Quality) -> bool {
	return (q.cap==30 || q.cap==60 || q.cap==120) && q.particles<=100
}
perf_preset :: proc(q:Perf_Quality,p:Perf_Preset) -> Perf_Quality {
	if p==.Low { return {q.cap,25,false} }
	if p==.Full { return {q.cap,100,true} }
	return q
}
perf_quality :: proc() -> Perf_Quality {
	return perf_preset(ui_settings().quality,perf_preview.choice)
}
perf_particles :: proc(default_count:int) -> int {
	return max(0,default_count)*int(perf_quality().particles)/100
}
perf_parallax_enabled :: proc() -> bool { return perf_quality().parallax }

// Only the window rate limiter changes; the fixed simulation STEP is untouched.
perf_apply_cap :: proc() {
	if !rl.IsWindowReady() { return }
	q:=ui_settings().quality
	rl.SetTargetFPS(i32(q.cap) if perf_valid_quality(q) else 60)
}

perf_cap_delta :: proc(cap:u8,d:int) -> u8 {
	i:=1
	if cap==30 { i=0 } else if cap==120 { i=2 }
	caps:=[3]u8{30,60,120}
	return caps[clamp(i+d,0,2)]
}

perf_preview_start :: proc() {
	perf_preview={choice=.Full,return_settings=ui_settings_open}
	ui_settings_open=false
}
perf_preview_ring :: proc(p:^Perf_Preview) -> ^Perf_Ring {
	return &p.groups[1 if p.choice==.Low else 0]
}

perf_preview_end :: proc(apply:bool) {
	if perf_preview.choice==.Off { return }
	if apply {
		s:=ui_settings()
		n:=perf_preset(s.quality,perf_preview.choice)
		if n!=s.quality {
			s.quality=n
			ui_settings_publish()
		}
	}
	ui_settings_open=perf_preview.return_settings
	perf_preview.choice=.Off
}

perf_collecting :: proc() -> bool { return perf_chart || perf_preview.choice!=.Off }

perf_ms :: proc(s:f64) -> f32 {
	if s!=s || s<=0 { return 0 }
	return f32(min(s*1000,60_000))
}

perf_push :: proc(r:^Perf_Ring,s:Perf_Sample) {
	r.samples[r.at]=s
	r.at=(r.at+1)%PERF_SAMPLES
	r.count=min(r.count+1,PERF_SAMPLES)
}
perf_at :: proc(r:^Perf_Ring,i:int) -> Perf_Sample {
	if i<0 || i>=r.count { return {} }
	return r.samples[(r.at-r.count+i+PERF_SAMPLES)%PERF_SAMPLES]
}

perf_frame_begin :: proc(dt:f64) {
	perf_pending_valid=perf_collecting()
	if !perf_pending_valid { return }
	perf_started=rl.GetTime()
	perf_pending={frame=perf_ms(dt),quality=perf_quality(),preset=perf_preview.choice,
		width=rl.GetScreenWidth(),height=rl.GetScreenHeight(),
		hidden=rl.IsWindowState({.WINDOW_HIDDEN}),reduced_motion=ui_reduce_motion(),no_flashes=!ui_flash_enabled()}
}

perf_set_update :: proc(s:f64) {
	if perf_pending_valid {
		perf_pending.update=perf_ms(s)
		perf_pending.update_measured=true
	}
}
perf_set_draw :: proc(s:f64) {
	if perf_pending_valid {
		perf_pending.draw=perf_ms(s)
		perf_pending.draw_measured=true
	}
}
perf_set_present :: proc(s:f64) {
	if perf_pending_valid {
		perf_pending.present=perf_ms(s)
		perf_pending.present_measured=true
	}
}
perf_frame_commit :: proc() {
	if !perf_pending_valid { return }
	perf_pending_valid=false
	if !perf_collecting() || perf_pending.preset!=perf_preview.choice { return }
	// Entire loop latency for the same frame, including any present and cap wait.
	t:=perf_ms(rl.GetTime()-perf_started)
	if t>0 { perf_pending.frame=t }
	if perf_preview.choice!=.Off { perf_push(perf_preview_ring(&perf_preview),perf_pending) }
	else if perf_chart { perf_push(&perf_ring,perf_pending) }
}

Perf_Means :: struct {
	frame,update,draw,present:f32,
	updates,draws,presents:int,
}
perf_means :: proc(r:^Perf_Ring) -> Perf_Means {
	z:Perf_Means
	for i in 0..<r.count {
		s:=perf_at(r,i)
		z.frame+=s.frame
		if s.update_measured { z.update+=s.update; z.updates+=1 }
		if s.draw_measured { z.draw+=s.draw; z.draws+=1 }
		if s.present_measured { z.present+=s.present; z.presents+=1 }
	}
	z.frame/=f32(max(1,r.count))
	z.update/=f32(max(1,z.updates))
	z.draw/=f32(max(1,z.draws))
	z.present/=f32(max(1,z.presents))
	return z
}
