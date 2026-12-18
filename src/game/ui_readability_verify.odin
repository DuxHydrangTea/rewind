package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

verify_readability_logic :: proc() {
	assert(ui.Dense_Scale(1.4,0.625,10)==2.0)
	assert(ui.Dense_Scale(1.4,1,10)==1.4)
	one:=ui.Wrap_Two("Ga Cáp",2.2,200)
	assert(one.second=="" && one.scale==2.2)
	long:="Thử thách qua những chiếc cầu chông chênh"
	two:=ui.Wrap_Two(long,2.35,222)
	assert(two.second!="" && two.first!="" && !two.clipped)
	assert(ui.Measure(two.first,two.scale)<=222 && ui.Measure(two.second,two.scale)<=222)
	decomposed:="Ngo\u031b\u0303Nguye\u0302\u0303nVa\u0306\u0323n"
	wrapped:=ui.Wrap_Two(decomposed,2.1,75)
	assert(wrapped.first!="" && wrapped.second!="" && len(wrapped.first)+len(wrapped.second)==len(decomposed))
	assert(!ui.Wrap_Two("",2,40).clipped)
	fmt.println("PASS UI #14/#16: resolution-aware scale and bounded two-line NFC/NFD titles")
}

verify_readability_pixels :: proc() {
	// Hidden backend only: texture owned by this game, not desktop pixels.
	assert(ui_target.id!=0)
	ui_frame_begin()
	rl.ClearBackground(INK)
	rw_card({46,42,212,96},SLATE)
	rw_card({288,42,212,96},SLATE)
	ui.Draw_Focus({46,42,212,96},LIGHT,INK)
	ui.Draw_Lock({313,65},9,LIGHT,INK)
	ui.Draw_Icon(.Warning,{546,65},11,LIGHT)
	title:=ui.Wrap_Two("Chuyến nối qua ngã ba cuối cùng",2.3,178)
	ui.Draw(title.first,670,49,title.scale,LIGHT,178)
	ui.Draw(title.second,670,71,title.scale,LIGHT,178)
	block(64,195,260,148,LIGHT)
	block(358,195,260,148,LIGHT)
	block(645,195,260,148,SLATE)
	box:=Rect{143,245,PW,PH}
	draw_echo(Corpse{box=box,face=1,number=1},0,1)
	draw_echo_top(box,1)
	box.x+=294
	draw_echo(Corpse{box=box,face=1,number=1},0,1)
	box.x+=287
	draw_echo(Corpse{box=box,face=1,number=1},0,1)
	draw_echo_top(box,1)
	ui_frame_end()
	im:=rl.LoadImageFromTexture(ui_target.texture)
	defer rl.UnloadImage(im)
	assert(rl.IsImageValid(im))
	rl.ImageFlipVertical(&im)
	rl.ImageColorGrayscale(&im)
	// Compare equivalent bottom-left corners. The locked card’s upper
	// corner deliberately contains part of the bright lock silhouette.
	assert(station_bright_count(im,52,110,27,23)>22 && station_bright_count(im,294,110,15,23)==0)
	assert(station_bright_count(im,303,55,21,23)>33 && station_bright_count(im,533,51,27,26)>33)
	assert(station_bright_count(im,666,41,184,25)>60 && station_bright_count(im,666,66,184,28)>60)
	assert(station_bright_count(im,852,39,13,57)==0)
	// Ivory is paired with dark edges; both survive a light or gray scene.
	assert(rl.GetImageColor(im,160,247).r>205 && rl.GetImageColor(im,160,250).r<75)
	assert(rl.GetImageColor(im,741,247).r>205 && rl.GetImageColor(im,741,250).r<75)
	assert(rl.GetImageColor(im,454,250).r>130)
	for y in 253..<293 {
		for x in 143..<179 { assert(rl.GetImageColor(im,i32(x),i32(y))==rl.GetImageColor(im,i32(x+294),i32(y))) }
	}
	fmt.println("PASS UI #15/#17 actual hidden GPU: focus/lock/warning by shape in grayscale, bright-background echo top, unchanged echo pixels below cap")
}
