package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

verify_momentum_visual :: proc() {
	g:=new(Game,context.temp_allocator)
	g.mode,g.momentum_id=.Play,MOMENTUM_FIRST
	g.hero.body={302,532,PW,PH}
	g.hero.ground=0
	g.hero.vx,g.last_axis=209,-1
	original:=g.hero.body
	positive:=momentum_skid(g)
	assert(positive>0)
	for reduced in ([2]bool{false,true}) {
		plain:=hero_silhouette(g.hero,.Idle,reduced)
		brake:=hero_silhouette(g.hero,.Skid,reduced,skid=positive)
		assert(brake.tilt<0 && brake.foot_front.y==580 && brake.foot_rear.y==580)
		assert(brake.foot_front.x>plain.foot_front.x && brake.foot_rear.x<plain.foot_rear.x)
		assert(g.hero.body==original)
		mirrored:=hero_silhouette(g.hero,.Skid,reduced,skid=-positive)
		assert(mirrored.tilt>0 && mirrored.foot_front.x<brake.center)
		assert(mirrored.foot_front.y==brake.foot_front.y)
	}
	g.last_axis=0; assert(momentum_skid(g)==0)
	g.last_axis=1; assert(momentum_skid(g)==0)
	g.last_axis=-1; g.hero.ground=-1; assert(momentum_skid(g)==0)
	g.hero.ground=0; g.mode=.Rewinding; assert(momentum_skid(g)==0)
	g.mode=.Play; g.momentum_id=0; assert(momentum_skid(g)==0)
	assert(momentum_mark(.Grip)!=momentum_mark(.Rough) && momentum_mark(.Rough)!=momentum_mark(.Slick) && momentum_mark(.Slick)!=momentum_mark(.Grip))
	assert(momentum_picker_move(1,{up=true})==MOMENTUM_COUNT && momentum_picker_move(MOMENTUM_COUNT,{right=true})==1)
	assert(!rl.CheckCollisionRecs(MOMENTUM_HUB_RECT,profile_help_link_rect(.Menu)))
	for i in 0..<UI_HUB_COUNT { assert(!rl.CheckCollisionRecs(MOMENTUM_HUB_RECT,ui_hub_card_rect(i))) }
	assert(momentum_picker_hit({501,160})==1 && momentum_picker_hit({600,239})==2 && momentum_picker_hit({499,230})==0)
	for i in 1..=MOMENTUM_COUNT {
		for vi in ([2]bool{false,true}) {
			line:=momentum_tip(i,vi)
			wrap:=ui.Wrap_Two(line,2.0,335)
			assert(!wrap.clipped && wrap.first!="" && ui.Measure(wrap.first,wrap.scale)<=335 && ui.Measure(wrap.second,wrap.scale)<=335)
		}
	}
	fmt.println("PASS LAN20 visual: signed and grounded draw-only planted brake, three shape identities, bilingual 800-fit picker, controller edges")
}
