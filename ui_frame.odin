package main

import rl "vendor:raylib"

ui_target: rl.RenderTexture2D
ui_frame_init :: proc() {
	if ui_target.id!=0 { return }
	rl.SetWindowMinSize(640,360)
	ui_target=rl.LoadRenderTexture(W,H)
	if ui_target.id!=0 { rl.SetTextureFilter(ui_target.texture,.BILINEAR) }
}

ui_frame_close :: proc() {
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
	rl.BeginDrawing()
	if ui_target.id!=0 { rl.BeginTextureMode(ui_target) }
}

ui_frame_end :: proc() {
	if ui_target.id!=0 {
		rl.EndTextureMode()
		rl.ClearBackground(rl.BLACK)
		dst:=ui_letterbox(rl.GetScreenWidth(),rl.GetScreenHeight())
		if dst.width>0 {
			rl.DrawTexturePro(ui_target.texture,{0,0,W,-H},dst,{},0,rl.WHITE)
		}
	}
	rl.EndDrawing()
}
