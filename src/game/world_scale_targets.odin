package game

import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

World_Scale_Allocator :: #type proc(w,h:i32)->rl.RenderTexture2D
World_Scale_Counts :: struct {attempts,alloc_ok,alloc_fail,unloaded,peak_live,peak_pixels:int}
World_Scale_Target :: struct {
    target:rl.RenderTexture2D,
    actual,request,failed:u8,
    drawing:bool,
    counts:World_Scale_Counts,
}
world_target:World_Scale_Target
ui_frame_active:bool

world_scale_valid :: proc(x:u8) -> bool { return x==50 || x==75 || x==100 }
world_scale_clean :: proc(x:u8) -> u8 { return x if world_scale_valid(x) else 100 }
world_scale_size :: proc(x:u8) -> (i32,i32) {
    factor:=i32(world_scale_clean(x))
    return W*factor/100,H*factor/100
}

world_scale_allocate :: proc(w,h:i32) -> rl.RenderTexture2D { return rl.LoadRenderTexture(w,h) }
world_scale_actual :: proc() -> u8 { return world_scale_clean(world_target.actual) }
world_scale_limited :: proc() -> bool {
    return world_target.request!=0 && world_target.request!=world_scale_actual()
}
world_scale_dimensions :: proc() -> (i32,i32) {
    if world_scale_actual()==100 { return W,H }
    return world_target.target.texture.width,world_target.target.texture.height
}

world_scale_pick_target :: proc(pct:u8,alloc:World_Scale_Allocator) -> bool {
    s:=&world_target
    if pct!=s.request { s.request,s.failed=pct,0 }
    if pct==100 || ui_target.id==0 { return false }
    w,h:=world_scale_size(pct)
    old:=&s.target
    // Reuse the resident target on resize, idle frames and returning to a
    // previously selected scale. Only two targets can coexist during swap.
    if old.id!=0 && old.texture.width==w && old.texture.height==h { return true }
    if s.failed==pct { return old.id!=0 }
    s.counts.attempts+=1
    candidate:=alloc(w,h)
    if !rl.IsRenderTextureValid(candidate) || candidate.texture.width!=w || candidate.texture.height!=h {
        if candidate.id!=0 { rl.UnloadRenderTexture(candidate) }
        s.counts.alloc_fail+=1
        s.failed=pct
        return old.id!=0
    }
    rl.SetTextureFilter(candidate.texture,.BILINEAR)
    s.counts.alloc_ok+=1
    s.counts.peak_live=max(s.counts.peak_live,2 if old.id!=0 else 1)
    s.counts.peak_pixels=max(s.counts.peak_pixels,int(w*h+old.texture.width*old.texture.height))
    if old.id!=0 { rl.UnloadRenderTexture(old^); s.counts.unloaded+=1 }
    old^=candidate
    return true
}

ui_world_begin :: proc(scale:u8,alloc:World_Scale_Allocator=world_scale_allocate) -> bool {
    assert(ui_frame_active && !world_target.drawing)
    // Finish a full-target batch before allocation/GL binding changes. This
    // is a no-op on the original 100% path, not an extra blit or allocation.
    pct:=world_scale_clean(scale)
    if pct!=100 && ui_target.id!=0 {
        // LoadRenderTexture and UnloadRenderTexture may change FBO binding.
        // Leave the full target first; restore it even on allocation failure.
        logical:=rlgl.GetMatrixProjection()
        rl.EndTextureMode()
        if world_scale_pick_target(pct,alloc) {
            s:=&world_target
            s.drawing=true
            s.actual=u8(s.target.texture.width*100/W)
            rl.BeginTextureMode(s.target)
            // Viewport is the actual small framebuffer. Projection stays
            // logical 1280×720, including inside world()'s Camera2D.
            rlgl.SetMatrixProjection(logical)
            return true
        }
        rl.BeginTextureMode(ui_target)
    } else { _=world_scale_pick_target(pct,alloc) }
    world_target.actual=100
    return false
}

ui_world_end :: proc(active:bool) {
    if !active { return }
    assert(ui_frame_active && world_target.drawing)
    rl.EndTextureMode()
    rl.BeginTextureMode(ui_target)
    tex:=world_target.target.texture
    rl.DrawTexturePro(tex,{0,0,f32(tex.width),-f32(tex.height)},{0,0,W,H},{},0,rl.WHITE)
    world_target.drawing=false
}

world_scale_close :: proc() {
    assert(!world_target.drawing)
    if world_target.target.id!=0 { rl.UnloadRenderTexture(world_target.target) }
    world_target={}
}
