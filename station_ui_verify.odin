package main

import "core:fmt"
import rl "vendor:raylib"

// No renderer, input, audio or profile needed.
verify_station_ui :: proc() {
	assert(WIND_COUNT==STATION_SELECT_COUNT)
	for i in 1..=STATION_SELECT_COUNT {
		r:=station_card_rect(i)
		assert(station_picker_hit(rw_box_center(r))==i)
		assert(station_pick_hint(i,false)!="" && station_pick_hint(i,true)!="")
		assert(station_hint_tier(i,1,true)!=station_hint_tier(i,2,true))
		assert(station_hint_tier(i,3,false)==station_pick_hint(i,false))
		assert(wind_title(i)!="")
	}
	assert(station_picker_hit({341,305})==0)
	assert(station_picker_move(7,{right=true})==1 && station_picker_move(1,{left=true})==7)
	assert(station_picker_move(2,{down=true})==6 && station_picker_move(6,{up=true})==2)
	assert(ui_hub_hit({1040,130})==5)
	assert(station_wind_vec(.Left)==(Vec{-1,0}) && station_wind_vec(.Right)==(Vec{1,0}))
	assert(station_wind_vec(.Up)==(Vec{0,-1}) && station_wind_vec(.Down)==(Vec{0,1}))
	assert(station_wind_strength(false)==1 && station_wind_strength(true)==3)
	assert(station_crack_progress(0,96)==0 && station_crack_progress(0,48)==0.5 && station_crack_progress(0,0)==1)
	g:=new(Game)
	defer free(g)
	g.wind_id=5
	g.level.count=3
	g.level.tiles[2].box={440,501,125,56}
	g.hero={body={472,456,PW,PH},ground=1}
	g.devices.layout={wind_count=1,belt_count=1,crumble_count=1}
	g.devices.layout.winds[0]={{430,420,185,135},.Left,true}
	g.devices.layout.belts[0]={1,57,true}
	g.devices.layout.crumbles[0]={2,0}
	g.ticks=49
	g.devices.crumble_started[0]=1
	c:=station_device_cues(g)
	assert(c.count==3 && c.items[0].icon==.Air && c.items[0].wind.dir==.Left && c.items[0].wind.strong)
	assert(c.items[1].icon==.Cargo_Belt && c.items[2].icon==.Crack)
	g.devices.layout.belts[0].carry=false
	g.ticks=100
	c=station_device_cues(g)
	assert(c.count==3 && c.items[1].icon==.Light_Belt && c.items[2].icon==.Gap)
	fmt.println("PASS Station UI #13–18: seven pick targets, directional/strength symbols, early/mid/late cracks, typed belt and visible device events")
}

// Uses the game's own 1280x720 offscreen texture; doesn't read desktop pixels.
verify_station_visuals :: proc() {
	p:=ui_settings()
	saved:=p^
	defer { p^=saved }
	p.master_volume,p.menu_volume,p.game_volume=0,0,0
	p.large_hud,p.contrast,p.no_flashes=true,true,true
	p.reduce_motion=false
	assert(!ui_flash_enabled() && !ui_reduce_motion())
	ui_frame_begin()
	rl.ClearBackground(INK)
	station_wind_arrows({103,110},.Right,false,1,LIGHT)
	station_wind_arrows({268,110},.Left,true,1,LIGHT)
	station_belt_badge({470,110},false,LIGHT,1)
	station_belt_badge({530,110},true,LIGHT,1)
	station_crumble_draw({80,260,148,50},0.0,false,false)
	station_crumble_draw({300,260,148,50},0.95,true,false)
	station_crumble_draw({520,260,148,50},1,true,true)
	ui_frame_end()
	assert(ui_target.id!=0)
	img:=rl.LoadImageFromTexture(ui_target.texture)
	defer rl.UnloadImage(img)
	assert(rl.IsImageValid(img))
	rl.ImageFlipVertical(&img)
	rl.ImageColorGrayscale(&img)
	small:=station_bright_count(img,80,90,47,40)
	strong:=station_bright_count(img,245,90,47,40)
	assert(small>12 && strong>small*2)
	assert(rl.GetImageColor(img,470,110).r<80 && rl.GetImageColor(img,530,110).r>170)
	early:=station_bright_count(img,80,270,148,34)
	late:=station_bright_count(img,300,270,148,34)
	assert(late>early+45)
	assert(station_bright_count(img,520,256,148,11)==0)
	fmt.println("PASS Station framebuffer: grayscale strong > gentle, round vs diamond, progressive cracking and no false solid gap; large HUD/muted/no flashes")
}

station_bright_count :: proc(img:rl.Image,x,y,w,h:i32) -> int {
	n:=0
	for j in y..<y+h {
		for i in x..<x+w {
			if rl.GetImageColor(img,i,j).r>137 { n+=1 }
		}
	}
	return n
}
