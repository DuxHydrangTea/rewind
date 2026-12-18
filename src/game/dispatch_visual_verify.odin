package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

verify_dispatch_visual :: proc() {
	deck:=Rect{255,550,118,26}
	p:=Player{body={284,502,PW,PH},ground=2,face=1}
	initial:=p.body
	assert(dispatch_supported(p,deck,2))
	assert(!dispatch_supported(p,deck,1))
	q:=p
	q.body.y-=1
	assert(!dispatch_supported(q,deck,2))
	q=p; q.body.x=392
	assert(!dispatch_supported(q,deck,2))
	for low in ([2]bool{false,true}) {
		v:=hero_silhouette(p,.Ride,low)
		old:=hero_silhouette(p,.Idle,low)
		assert(v.foot_front.y==550 && v.foot_rear.y==550 &&
			v.foot_front.x-v.foot_rear.x>old.foot_front.x-old.foot_rear.x && v.hand_front.y<old.hand_front.y && p.body==initial)
	}
	s:=Ferry_State{current=2,target=2}
	a,b,_,_:=dispatch_motion_state(&s)
	assert(a==.Parked && b==0)
	s.current,s.target,s.speed=0,1,-99
	a,b,_,_=dispatch_motion_state(&s)
	assert(a==.Moving && b==-1)
	s.current,s.speed,s.arrivals=1,0,1
	a,b,_,_=dispatch_motion_state(&s)
	assert(a==.Settled && b==0)
	s.current,s.blocked=0,true
	a,_,_,_=dispatch_motion_state(&s)
	assert(a==.Conflict)
	assert(dispatch_dock_letter(1)=="A" && dispatch_dock_letter(2)=="B" && dispatch_dock_letter(3)=="C" && dispatch_dock_letter(0)=="")
	assert(!rl.CheckCollisionRecs(DISPATCH_HUB_RECT,MOMENTUM_HUB_RECT) && !rl.CheckCollisionRecs(DISPATCH_HUB_RECT,profile_help_link_rect(.Menu)))
	for i in 0..<UI_HUB_COUNT { assert(!rl.CheckCollisionRecs(DISPATCH_HUB_RECT,ui_hub_card_rect(i))) }
	for i in 1..=FERRY_COUNT {
		assert(ferry_picker_hit({610,162+f32(i-1)*102})==i)
		for vi in ([2]bool{false,true}) {
			v:=ui.Wrap_Two(dispatch_hint(i,vi),2.05,334)
			assert(!v.clipped && v.first!="" && ui.Measure(v.first,v.scale)<=334 && ui.Measure(v.second,v.scale)<=334)
		}
	}
	assert(ferry_picker_move(1,{up=true})==FERRY_COUNT && ferry_picker_move(FERRY_COUNT,{right=true})==1)
	fmt.println("PASS LAN21 visuals: actual support-only riding with planted soles, parked/moving/settled/blocked authoritative signals, distinct focus and 800-fit bilingual labels")
}
