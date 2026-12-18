package game

import "core:fmt"
import rl "vendor:raylib"

verify_world_scale_policy :: proc() {
    assert(world_scale_clean(0)==100 && world_scale_clean(51)==100)
    x,y:=world_scale_size(50)
    assert(x==640 && y==360)
    a:World_Adaptive
    world_adapt_configure(&a,100,60)
    for _ in 0..<WORLD_SCALE_DOWN-1 { world_adapt_sample(&a,18) }
    assert(a.chosen==100)
    world_adapt_sample(&a,18)
    assert(a.chosen==75 && a.switches==1)
    for _ in 0..<WORLD_SCALE_COOLDOWN { world_adapt_sample(&a,40) }
    assert(a.chosen==75)
    for _ in 0..<WORLD_SCALE_DOWN { world_adapt_sample(&a,18) }
    assert(a.chosen==50 && a.switches==2)
    for _ in 0..<WORLD_SCALE_COOLDOWN { world_adapt_sample(&a,4) }
    for _ in 0..<100 { world_adapt_sample(&a,10) }
    assert(a.chosen==50 && a.switches==2)
    for _ in 0..<WORLD_SCALE_UP-1 { world_adapt_sample(&a,4) }
    assert(a.chosen==50)
    world_adapt_sample(&a,4)
    assert(a.chosen==75 && a.switches==3)
    world_adapt_configure(&a,75,30)
    for _ in 0..<200 { world_adapt_sample(&a,20) }
    assert(a.chosen==75 && a.switches==0)
    world_adapt_configure(&a,75,120)
    for _ in 0..<WORLD_SCALE_DOWN { world_adapt_sample(&a,20) }
    assert(a.chosen==50 && a.switches==1 && STEP==1.0/120.0)
    fmt.println("PASS R15 adaptive policy: opt-in bounded 3 scales, consecutive pressure, cooldown, asymmetric recovery, fixed tick")
}

world_test_failure :: proc(_:i32,_:i32) -> rl.RenderTexture2D { return {} }

world_test_frame :: proc(scale:u8,alloc:World_Scale_Allocator=world_scale_allocate) {
    ui_frame_begin()
    scaled:=ui_world_begin(scale,alloc)
    rl.ClearBackground(rl.Color{19,35,83,255})
    rl.DrawRectangle(290,278,50,42,rl.Color{255,99,20,255})
    rl.BeginMode2D({target={200,0},zoom=1})
    rl.DrawRectangle(830,405,25,28,rl.Color{20,219,143,255})
    rl.EndMode2D()
    ui_world_end(scaled)
    // One full-resolution pixel and another next to it with a sharply
    // different color. Neither can come from an upscaled 50% world.
    rl.DrawPixel(765,63,rl.Color{251,246,219,255})
    rl.DrawPixel(766,63,rl.Color{162,30,121,255})
    ui_frame_end()
}

world_test_pixels :: proc() {
    im:=rl.LoadImageFromTexture(ui_target.texture)
    defer rl.UnloadImage(im)
    assert(rl.IsImageValid(im) && im.width==W && im.height==H)
    rl.ImageFlipVertical(&im)
    assert(rl.GetImageColor(im,0,0)==rl.Color{19,35,83,255})
    assert(rl.GetImageColor(im,1279,719)==rl.Color{19,35,83,255})
    assert(rl.GetImageColor(im,315,300)==rl.Color{255,99,20,255})
    assert(rl.GetImageColor(im,641,417)==rl.Color{20,219,143,255})
    assert(rl.GetImageColor(im,765,63)==rl.Color{251,246,219,255})
    assert(rl.GetImageColor(im,766,63)==rl.Color{162,30,121,255})
}

verify_world_scale_hidden :: proc() {
    verify_world_scale_policy()
    rl.SetTargetFPS(0)
    full_id:=ui_target.id
    assert(full_id!=0)
    world_test_frame(100)
    assert(world_target.counts.attempts==0)
    world_test_pixels()
    if world_scale_measure_ready() {
        // Instrument the same real fence as live Auto; exercise it before
        // ending the frame/presenting, even though this fixture has a cap.
        world_adapt_configure(&world_adaptive,100,30)
        rl.SetTargetFPS(30)
        ui_frame_begin()
        started:=rl.GetTime()
        for i in 0..<96 { rl.DrawRectangle(i32(i*10),i32(300+i%20),40,45,TEAL) }
        world_measure_finish(started)
        assert(world_adaptive.samples==1 && ui_frame_active)
        ui_frame_end()
        rl.SetTargetFPS(0)
        world_adaptive={}
        fmt.println("PASS R15 live Auto sampler: real GL draw completion before EndDrawing; 30 FPS limiter excluded")
    } else { fmt.println("INFO R15: GL completion fence unavailable; Auto stays fixed") }
    world_test_frame(50)
    w,h:=world_scale_dimensions()
    assert(w==640 && h==360 && world_scale_actual()==50)
    world_test_pixels()
    first:=world_target.target.id
    assert(first!=0 && first!=full_id)
    world_test_frame(75,world_test_failure)
    assert(world_scale_limited() && world_scale_actual()==50 && world_target.target.id==first)
    for _ in 0..<6 { world_test_frame(75,world_test_failure) }
    assert(world_target.counts.alloc_fail==1 && world_target.target.id==first)
    world_test_pixels()
    world_test_frame(100)
    assert(!world_scale_limited() && world_target.target.id==first)
    world_test_frame(75)
    w,h=world_scale_dimensions()
    assert(w==960 && h==540 && world_scale_actual()==75 && world_target.target.id!=first)
    world_test_pixels()

    changed:=0
    n_cycles :: 90
    for i in 0..<n_cycles {
        pct:=u8(75) if i%2==0 else 50
        world_test_frame(pct)
        before:=world_target.counts.attempts
        id:=world_target.target.id
        winw,winh:=i32(960),i32(720)
        if i%2==0 { winw,winh=1110,650 }
        rl.SetWindowSize(winw,winh)
        world_test_frame(pct)
        changed+=int(rl.GetScreenWidth()==winw && rl.GetScreenHeight()==winh)
        assert(world_target.counts.attempts==before && world_target.target.id==id && ui_target.id==full_id)
        assert(world_scale_actual()==pct)
    }
    assert(changed>=n_cycles/2)
    world_test_pixels()
    cc:=world_target.counts
    assert(cc.peak_live==2 && cc.alloc_fail==1 && cc.alloc_ok==cc.unloaded+1)
    assert(cc.peak_pixels==(640*360+960*540))
    world_scale_close()
    assert(world_target.target.id==0 && ui_target.id==full_id)
    fmt.printf("RENDER_SCALE soak cycles=%d alloc_ok=%d alloc_fail=%d unloads=%d peak_live=%d peak_pixels=%d cap_pixels=%d fallbacks=1 final_live=0 final_pixels=0 resizes=%d\n",
        n_cycles,cc.alloc_ok,cc.alloc_fail,cc.unloaded+1,cc.peak_live,cc.peak_pixels,640*360+960*540,changed)
    fmt.println("PASS R15 real GPU targets: logical camera, full-native adjacent HUD pixels, reuse on actual resize, safe allocation failure; pixel caps count reduced buffers only")
}
