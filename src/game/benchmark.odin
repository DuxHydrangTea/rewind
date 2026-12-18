package game

import "core:fmt"
import "core:math"
import "core:slice"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

BENCH_WARMUP :: 50
BENCH_FRAMES :: 240
GPU_Finish :: #type proc "c" ()

// Deliberately crowded Last Return slice: 12 live echo colliders, one fading
// ghost, full parallax and 42 background dots, and every timed frame falls
// into the 32-particle shatter portion of a rewind. No user profile is read.
dense_benchmark_scene :: proc(g:^Game) {
	load_room(g,4)
	g.hero.ground=GROUND_AIR
	for i in 0..<MAX_BODIES {
		x:=1300+f32(i*88)
		g.hero.body={x,230+f32((i*53)%146),PW,PH}
		leave_echo(g)
	}
	for i in 0..<REWIND_TICKS {
		t:=f32(i)/REWIND_TICKS
		g.hero.body={1710+350*t+28*math.sin(28*t),192+50*math.sin(t*12),PW,PH}
		g.ticks=i
		add_past(g)
	}
	g.ticks=REWIND_TICKS
	g.hero.body={2220,330,PW,PH}
	g.scroll=g.level.width-W
	kill(g,.Thorns)
	assert(g.mode==.Rewinding && g.rewind_count>100 && g.count==MAX_BODIES && g.fading.number>0)
	for e in g.bodies[:g.count] {
		assert(e.box.x>=g.scroll && e.box.x+PW<=g.scroll+W)
	}
}

dense_benchmark :: proc(scale:u8=100) {
	world_scale_override=world_scale_clean(scale)
	ui_settings().quality=perf_default_quality()
	g:Game
	dense_benchmark_scene(&g)
	rl.SetTargetFPS(0)
	gpu_finish:=cast(GPU_Finish)rlgl.GetProcAddress("glFinish")
	samples:[BENCH_FRAMES]f64
	total:f64
	for i in 0..<BENCH_WARMUP+BENCH_FRAMES {
		g.timer=rewind_duration(&g)*(1-f32(i%30)*0.011)+rewind_transfer(&g)
		g.fade=0.37
		g.echo_alert=0.70
		t:=rl.GetTime()
		step(&g,{})
		g.scroll=g.level.width-W
		paint(&g,false)
		if gpu_finish!=nil { gpu_finish() }
		elapsed:=(rl.GetTime()-t)*1000
		if i>=BENCH_WARMUP {
			samples[i-BENCH_WARMUP]=elapsed
			total+=elapsed
		}
	}
	w,h:=world_scale_dimensions()
	c:=world_target.counts
	fmt.printf("RENDER_SCALE benchmark requested=%d actual=%d world=%dx%d hud=%dx%d alloc_ok=%d alloc_fail=%d\n",
		scale,world_scale_actual(),w,h,W,H,c.alloc_ok,c.alloc_fail)
	fmt.print("RENDER_SCALE_SAMPLES")
	for ms in samples { fmt.printf(" %.9f",ms) }
	fmt.println()
	slice.sort(samples[:])
	slow:=0
	for ms in samples { if ms>16.7 { slow+=1 } }
	fmt.printf("Above 16.7ms: %d/%d (%.2f%%)\n",slow,BENCH_FRAMES,100*f64(slow)/BENCH_FRAMES)
	fmt.printf("LAST RETURN dense renderer: %d visible echoes + 1 fading, 42 ambient + 32 shatter particles\n",g.count)
	fmt.printf("%d warmup / %d measured frames, hidden drawing, FPS limiter OFF; GL completion fence: %v\n",BENCH_WARMUP,BENCH_FRAMES,gpu_finish!=nil)
	fmt.printf("wall ms/frame: p50 %.3f | p95 %.3f | max %.3f | mean %.3f (%.1f uncapped fps)\n",
		samples[BENCH_FRAMES/2],samples[BENCH_FRAMES*95/100],samples[BENCH_FRAMES-1],total/BENCH_FRAMES,1000*BENCH_FRAMES/total)
}
