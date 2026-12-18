package main

import "core:fmt"
import "core:bytes"
import rl "vendor:raylib"

verify_perf_core :: proc() {
	v:=render_view_at(501.75)
	assert(render_rect_seen(v,{501,20,1,4}) && render_rect_seen(v,{1778,702,8,8}))
	assert(!render_rect_seen(v,{230,200,35,51}) && !render_rect_seen(v,{700,H+12,30,20}))
	assert(render_tile_seen(v,Tile{{400,545,90,30},340,130,0,false}))
	assert(!render_tile_seen(v,Tile{{270,560,13,20},270,0,0,false}))
	assert(!render_echo_seen(v,Corpse{box={250,200,PW,PH},number=1}))

	f:Frame_Recovery
	assert(!frame_discard_time(&f,1280,720,false,false))
	assert(frame_discard_time(&f,1280,720,true,false))
	assert(frame_discard_time(&f,1280,720,false,false))
	assert(!frame_discard_time(&f,1280,720,false,false))
	assert(frame_discard_time(&f,1100,700,false,false))
	assert(frame_discard_time(&f,1100,700,false,false))
	assert(!frame_discard_time(&f,1100,700,false,false))

	// Axis candidates keep intersections after a preceding collider moves us.
	p:=Player{body={108,80,36,48},vy=140,ground=-1}
	a,b:=p,p
	boxes:=[4]Rect{{141,60,15,80},{107,68,18,80},{70,125,65,18},{95,100,12,40}}
	for q in boxes { solve_x(&a,q,2) }
	for q in boxes { if x_candidate(&b,q) { solve_x(&b,q,2) } }
	assert(a==b)
	for q,i in boxes { solve_y(&a,q,i) }
	for q,i in boxes { if y_candidate(&b,q) { solve_y(&b,q,i) } }
	assert(a==b)

	g:=new(Game)
	defer free(g)
	dense_benchmark_scene(g)
	assert(g.rewind_trail_count==REWIND_DRAW_POINTS)
	trail:=g.rewind_trail
	for i in 0..<g.rewind_trail_count {
		fraction:=f32(i)/f32(g.rewind_trail_count-1)
		assert(trail[i]==rw_box_center(rewind_actor(g,fraction).body))
	}
	for _ in 0..<12 { step(g,{}) }
	assert(trail==g.rewind_trail)
	fmt.println("PASS L5 core #8–15: conservative viewport, ordered axis candidates, exact cached trail, resize/focus dt discard")
}

verify_perf_pixels :: proc() {
	g:=new(Game)
	defer free(g)
	dense_benchmark_scene(g)
	for id in 0..<3 {
		switch id {
		case 0: g.scroll=861.75
		case 1: g.scroll=1263.25
		case 2:
			launch_wind(g,7)
			g.hero.body.x=1030
			g.time=1.52
			g.scroll=0
		}
		perf_reference_render=true
		paint(g,false)
		x:=rl.LoadImageFromTexture(ui_target.texture)
		defer rl.UnloadImage(x)
		perf_reference_render=false
		paint(g,false)
		y:=rl.LoadImageFromTexture(ui_target.texture)
		defer rl.UnloadImage(y)
		assert(x.width==W && y.height==H)
		raw1:=cast([^]u8)x.data
		raw2:=cast([^]u8)y.data
		stride:=rl.GetPixelDataSize(W,H,x.format)
		assert(x.format==y.format && stride>0 && bytes.equal(raw1[:int(stride)],raw2[:int(stride)]))
	}
	fmt.println("PASS L5 #30: exact framebuffer equality against reference across fractional scrolls, offscreen echoes, and Ga Gio")
}
