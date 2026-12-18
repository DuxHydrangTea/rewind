package game

import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

// User settings are authored/persisted elsewhere. Overrides are process
// local diagnostics; the preview is a non-persistent editing draft.
world_scale_override,world_scale_preview:u8
WORLD_SCALE_SAMPLE_EVERY :: 8
WORLD_SCALE_COOLDOWN :: 18
WORLD_SCALE_DOWN :: 6
WORLD_SCALE_UP :: 24
World_Adaptive :: struct {
    chosen,ceiling,cap:u8,
    over,under,cooldown,ticks,samples,switches:int,
}

world_adaptive:World_Adaptive
world_gpu_probed:bool
world_gpu_finish:GPU_Finish
world_gpu_viewport:[2]i32

world_adapt_configure :: proc(a:^World_Adaptive,ceiling,cap:u8) {
    pct:=world_scale_clean(ceiling)
    fps:=cap if cap==30 || cap==60 || cap==120 else 60
    if a.ceiling==pct && a.cap==fps { return }
    a^={chosen=pct,ceiling=pct,cap=fps}
}

// Rendering latency with draw completion ensured, measured before any
// present/limiter wait. It includes CPU submission and GL completion and
// is not an estimate of GPU time alone.
world_adapt_sample :: proc(a:^World_Adaptive,ms:f64) {
    if ms<=0 || ms!=ms || ms>1000 || a.cap==0 { return }
    a.samples+=1
    if a.cooldown>0 { a.cooldown-=1; return }
    budget:=1000/f64(a.cap)
    if ms>0.84*budget { a.over=min(a.over+1,WORLD_SCALE_DOWN); a.under=0 }
    else if ms<0.46*budget { a.under=min(a.under+1,WORLD_SCALE_UP); a.over=0 }
    else { a.over,a.under=0,0 }
    target:=a.chosen
    if a.over>=WORLD_SCALE_DOWN && target>50 { target-=25 }
    if a.under>=WORLD_SCALE_UP && target<a.ceiling { target+=25 }
    if target!=a.chosen {
        a.chosen,a.over,a.under,a.cooldown=target,0,0,WORLD_SCALE_COOLDOWN
        a.switches+=1
    }
}

world_scale_probe :: proc() {
    if world_gpu_probed || !rl.IsWindowReady() { return }
    world_gpu_probed=true
    world_gpu_finish=cast(GPU_Finish)rlgl.GetProcAddress("glFinish")
}

world_scale_measure_ready :: proc() -> bool {
    world_scale_probe()
    return ui_target.id!=0 && world_gpu_finish!=nil
}

world_scale_view :: proc() -> u8 {
    if world_scale_valid(world_scale_override) { return world_scale_override }
    if world_scale_valid(world_scale_preview) { return world_scale_preview }
    u:=ui_settings()
    pct:=world_scale_clean(u.render_scale)
    if !u.render_adaptive || !world_scale_measure_ready() {
        world_adaptive={}
        return pct
    }
    world_adapt_configure(&world_adaptive,pct,u.quality.cap)
    return world_adaptive.chosen
}

world_measure_start :: proc(g:^Game) -> f64 {
    user:=ui_settings()
    if !user.render_adaptive || world_scale_clean(user.render_scale)==50 || world_scale_override!=0 || world_scale_preview!=0 ||
       g.mode!=.Play || ui_settings_open || editor_open || perf_collecting() ||
       rl.IsWindowResized() || !rl.IsWindowFocused() || rl.IsWindowMinimized() ||
       !world_scale_measure_ready() {
        world_adaptive.ticks=0
        world_adaptive.over,world_adaptive.under=0,0
        return -1
    }
    viewport:=[2]i32{rl.GetScreenWidth(),rl.GetScreenHeight()}
    if viewport!=world_gpu_viewport {
        world_gpu_viewport=viewport
        world_adaptive.ticks=0
        world_adaptive.over,world_adaptive.under=0,0
        return -1
    }
    world_adaptive.ticks+=1
    return rl.GetTime() if world_adaptive.ticks%WORLD_SCALE_SAMPLE_EVERY==0 else -1
}

world_measure_finish :: proc(start:f64) {
    if start<0 || world_gpu_finish==nil || world_scale_limited() { return }
    rlgl.DrawRenderBatchActive()
    world_gpu_finish()
    world_adapt_sample(&world_adaptive,(rl.GetTime()-start)*1000)
}

world_scale_runtime_close :: proc() {
    world_gpu_probed=false
    world_gpu_finish=nil
    world_gpu_viewport={}
    world_adaptive={}
}
