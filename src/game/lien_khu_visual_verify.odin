package game

import "core:fmt"
import rl "vendor:raylib"

verify_lien_khu_visual :: proc() {
	for kind in Mixed_Kind {
		cue:=lien_khu_action_copy(kind)
		assert((cue.en=="")== (kind==.None) && (cue.vi=="")== (kind==.None))
		for earlier in Mixed_Kind {
			if int(earlier)>=int(kind) { break }
			if earlier!=.None { assert(cue.vi!=lien_khu_action_copy(earlier).vi) }
		}
	}
	for room in 0..<PACK_ROOMS {
		meta:=lien_khu_room_art(room)
		assert(meta.name_vi!="" && meta.family_en!="" && meta.family_vi!="")
	}
	assert(lien_khu_pack_state(nil,0)==.Locked)
	s:Pack_Session
	s.layout.count=LIEN_KHU_ROOMS
	assert(lien_khu_pack_state(&s,0)==.Ready && lien_khu_pack_state(&s,1)==.Locked)
	s.cleared[0]=true
	assert(lien_khu_pack_state(&s,0)==.Cleared && lien_khu_pack_state(&s,1)==.Ready)
	p:=Player{body={200,320,PW,PH},ground=1,face=1}
	a:=lien_khu_hero_contour(p,false,0,false)
	b:=hero_silhouette(p,.Idle,false)
	assert(a.helmet.y+a.helmet.height<p.body.y+p.body.height && a.body.y+a.body.height<p.body.y+p.body.height)
	assert(a.boot_line==b.foot_front.y && a.boot_line==b.foot_rear.y)
	fmt.println("PASS R14 UI #14–17 logic: contour preserves boots, unique resolver labels, seven non-spoiler device motifs and exact Pack readiness")
}

verify_lien_khu_pixels :: proc() {
	pref:=ui_settings()
	original:=pref^
	defer { pref^=original }
	pref.contrast,pref.reduce_motion,pref.no_flashes=true,true,true
	pref.master_volume,pref.menu_volume,pref.game_volume=0,0,0
	g:Game
	g.mode,g.mixed.enabled=.Play,true
	g.water.layout.basin_count=1
	g.water.layout.basins[0]=Water_Basin{box={305,312,576,300},depth=237}
	g.water.depth[0]=237
	g.cable.layout.rail_count=1
	g.cable.layout.rails[0]=Cable_Rail{start={223,396},primary={907,401},ticks=172,group=-1}
	g.rhythm.layout.group_count,g.rhythm.layout.shutter_count=1,1
	g.rhythm.layout.shutters[0].box={474,352,55,59}
	p:=Player{body={88,479,PW,PH},ground=0,face=1}
	q:=p; q.body.x+=212
	k:=p; k.body.x+=460
	g.hero=k
	wet,head,surface:=lien_khu_depth(&g,k)
	assert(wet && head && surface==375)
	qpx:=lien_khu_hero_contour(q,false,0,false)
	ppx:=lien_khu_hero_contour(p,false,0,false)
	trip:=Cable_Trip{rail=0,progress=40,active=true}
	rail:=g.cable.layout.rails[0]
	cpx:=lien_khu_grip_contour(k,rail,trip,0)
	ui_frame_begin()
	draw_lien_khu_backdrop(&g)
	block(70,449,1150,126,LIGHT)
	draw_hero_avatar(p,0,false,false)
	draw_lien_khu_contour(qpx)
	draw_hero_avatar(q,0,false,false)
	draw_lien_khu_contour(cpx)
	draw_cable_rider_pose(k,rail,trip)
	old_cable:=k
	old_cable.body.x+=235
	draw_cable_rider_pose(old_cable,rail,trip)
	// At the live depth reference itself, not a guessed future landing.
	k.body.y=387
	draw_lien_khu_depth(&g,k)
	ui_frame_end()
	im:=rl.LoadImageFromTexture(ui_target.texture)
	defer rl.UnloadImage(im)
	assert(rl.IsImageValid(im))
	rl.ImageFlipVertical(&im)
	for col in ([3]rl.Color{LIEN_KHU_PUMP,LIEN_KHU_CABLE,LIEN_KHU_GEAR}) {
		count:=0
		for y:i32=244; y<416; y+=2 {
			for x:i32=140; x<929; x+=2 { if rl.GetImageColor(im,x,y)==col { count+=1 } }
		}
		assert(count>47)
	}
	// Equivalent bright panels: only the new outline around the helmet
	// should turn a baseline background pixel dark. Normal boots match.
	x0,y0:=i32(ppx.helmet.x+2),i32(ppx.helmet.y+ppx.helmet.height/2)
	x1,y1:=i32(qpx.helmet.x+2),i32(qpx.helmet.y+qpx.helmet.height/2)
	assert(rl.GetImageColor(im,x0,y0).r>210 && rl.GetImageColor(im,x1,y1).r<80)
	// The old raised cuff can legitimately occupy any one edge pixel.
	// Compare identical grip poses and count newly legible contour pixels.
	contrast_count:=0
	for y in i32(cpx.helmet.y)..<i32(cpx.helmet.y+cpx.helmet.height) {
		for x in i32(cpx.helmet.x)..<i32(cpx.helmet.x+cpx.helmet.width) {
			if rl.GetImageColor(im,x+235,y).r>205 && rl.GetImageColor(im,x,y).r<75 { contrast_count+=1 }
		}
	}
	assert(contrast_count>=22)
	floor:=i32(p.body.y+p.body.height)
	for y in floor-7..<floor+1 {
		for x in i32(p.body.x)..<i32(p.body.x+p.body.width) {
			assert(rl.GetImageColor(im,x,y)==rl.GetImageColor(im,x+212,y))
		}
	}
	fmt.println("PASS R14 hidden UI #14–15: dark helmet contour on bright backing, exact prior boot pixels, true air depth, distinct pump/cable/gear silhouettes")
}
