package game

import rl "vendor:raylib"

ui_target: rl.RenderTexture2D
ui_frame_init :: proc() {
	if ui_target.id!=0 { return }
	rl.SetWindowMinSize(640,360)
	ui_target=rl.LoadRenderTexture(W,H)
	if ui_target.id!=0 { rl.SetTextureFilter(ui_target.texture,.BILINEAR) }
}

ui_frame_close :: proc() {
	world_scale_close()
	world_scale_runtime_close()
	if ui_target.id==0 { return }
	rl.UnloadRenderTexture(ui_target)
	ui_target={}
}

ui_letterbox :: proc(width,height:i32) -> Rect {
	if width<=0 || height<=0 { return {} }
	s:=min(f32(width)/W,f32(height)/H)
	w,h:=f32(W)*s,f32(H)*s
	return {(f32(width)-w)/2,(f32(height)-h)/2,w,h}
}

ui_frame_begin :: proc() {
	assert(!ui_frame_active)
	ui_frame_active=true
	rl.BeginDrawing()
	if ui_target.id!=0 { rl.BeginTextureMode(ui_target) }
}

ui_frame_end :: proc() {
	assert(ui_frame_active && !world_target.drawing)
	ui_frame_active=false
	if ui_target.id!=0 {
		rl.EndTextureMode()
		rl.ClearBackground(rl.BLACK)
		dst:=ui_window_rect()
		if dst.width>0 {
			rl.DrawTexturePro(ui_target.texture,{0,0,W,-H},dst,{},0,rl.WHITE)
		}
	}
	rl.EndDrawing()
}

// Shared logical-window transform for hit testing and the final blit.
ui_window_rect :: proc() -> Rect {
	return ui_letterbox(rl.GetScreenWidth(),rl.GetScreenHeight())
}

ui_screen_point :: proc(screen:Vec,width,height:i32) -> (Vec,bool) {
	r:=ui_letterbox(width,height)
	if r.width<=0 || r.height<=0 { return {},false }
	if screen.x<r.x || screen.x>=r.x+r.width || screen.y<r.y || screen.y>=r.y+r.height { return {},false }
	return {(screen.x-r.x)*W/r.width,(screen.y-r.y)*H/r.height},true
}

ui_pointer :: proc() -> (Vec,bool) {
	p:=rl.GetMousePosition()
	if ui_target.id==0 { return p,p.x>=0 && p.x<W && p.y>=0 && p.y<H }
	return ui_screen_point(p,rl.GetScreenWidth(),rl.GetScreenHeight())
}

ui_fullscreen_toggle :: proc() {
	// Changing the window mode leaves the fixed-resolution target, scenes and Game intact.
	if rl.IsWindowReady() { rl.ToggleBorderlessWindowed() }
}

ui_fullscreen_input :: proc() {
	if rl.IsKeyPressed(.F11) { ui_fullscreen_toggle() }
}
