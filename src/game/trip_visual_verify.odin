package game

import "core:fmt"
import "core:strings"
import ui "../ui"
import rl "vendor:raylib"

verify_trip_visual :: proc() {
	assert(!rl.CheckCollisionRecs(TRIP_HUB_RECT,MOMENTUM_HUB_RECT))
	assert(!rl.CheckCollisionRecs(TRIP_HUB_RECT,DISPATCH_HUB_RECT))
	assert(!rl.CheckCollisionRecs(TRIP_HUB_RECT,profile_help_link_rect(.Menu)))
	assert(!rl.CheckCollisionRecs(TRIP_NO,TRIP_GO))
	assert(trip_offer_hit({700,310})==.Practice && trip_offer_hit({966,315})==.Dismiss && trip_offer_hit({964,300})==.None)
	assert(!rl.CheckCollisionRecs(trip_shift_y(TRIP_OFFER,trip_offer_offset(.Ferry)),DISPATCH_STATUS))
	assert(!rl.CheckCollisionRecs(trip_shift_y(TRIP_OFFER,trip_offer_offset(.Momentum)),MOMENTUM_STATUS))
	assert(trip_offer_hit({700,310},.Ferry)==.None && trip_offer_hit({700,418},.Ferry)==.Practice && trip_offer_hit({966,423},.Ferry)==.Dismiss)
	assert(rl.CheckCollisionPointRec({1001,172},TRIP_RETURN))
	r:=Rect{100,100,100,110}
	feet,edge:=trip_figure(r,true,true)
	assert(feet.y==edge.y && feet.x>edge.x && feet.x<edge.x+edge.width)
	feet,edge=trip_figure(r,false,true)
	assert(feet.y<edge.y && feet.x>edge.x+edge.width+5)
	_,edge=trip_figure(r,false,false)
	assert(edge.width==0)
	b:[180]u8
	samples:=[5]Trip_Evidence{{kind=.No_Jump},{kind=.No_Jump,late_press=true},{kind=.Slick_Coast,distance=-129},
	                          {kind=.Departed_Ferry},{kind=.Beam_Shutter,laser=true}}
	for e in samples {
		for vi in ([2]bool{false,true}) {
			f,t:=trip_copy(e,vi,b[:])
			for s in ([2]string{f,t}) {
				text:=ui.Wrap_Two(s,ui.Dense_Scale(2.04,0.625,10.3),TRIP_TEXT_W)
				assert(!text.clipped && text.first!="" && ui.Measure(text.first,text.scale)<=TRIP_TEXT_W && ui.Measure(text.second,text.scale)<=TRIP_TEXT_W)
			}
			if e.kind==.Slick_Coast { assert(strings.contains(f,"129") && !strings.contains(f,"-129")) }
		}
	}
	fmt.println("PASS LAN22 visual: real support/off-lip schematic, guarded localized evidence, 800px fit and disjoint deliberate-action hit boxes")
}

verify_trip_postcard_pixels :: proc() {
	assert(ui_target.id!=0)
	ui_frame_begin()
	rl.ClearBackground(TRIP_INSET)
	ui.Draw_Trip_Absent_Deck({100,81,100,29},LIGHT)
	ui.Draw_Trip_Solid({300,81,100,29},LIGHT,TRIP_SHADE)
	ui.Draw_Trip_Runner({349,81},25,LIGHT)
	ui.Draw_Trip_Runner({462,72},25,LIGHT)
	ui_frame_end()
	im:=rl.LoadImageFromTexture(ui_target.texture)
	defer rl.UnloadImage(im)
	assert(rl.IsImageValid(im))
	rl.ImageFlipVertical(&im)
	rl.ImageColorGrayscale(&im)
	assert(rl.GetImageColor(im,105,81).r>190 && rl.GetImageColor(im,116,81).r<55)
	assert(rl.GetImageColor(im,133,81).r<55 && rl.GetImageColor(im,147,81).r>190)
	assert(rl.GetImageColor(im,150,92).r<55)
	assert(rl.GetImageColor(im,315,81).r>190 && rl.GetImageColor(im,360,81).r>190 && rl.GetImageColor(im,395,81).r>190)
	assert(station_bright_count(im,337,44,27,34)>25 && station_bright_count(im,448,36,28,34)>25)
	assert(rl.GetImageColor(im,462,81).r<55)
	fmt.println("PASS LAN22 hidden grayscale: former footing stays wholly broken and hollow, real support line solid, off-lip runner not bridged")
}
