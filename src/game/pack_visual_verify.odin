package game

import "core:fmt"

verify_pack_visual :: proc() {
	p:=Player{body={51,500,PW,PH},face=1,ground=0,squash=0.23}
	impact:=hero_silhouette(p,.Land)
	reduced:=hero_silhouette(p,.Land,true)
	assert(impact.head>reduced.head+5 && impact.coat_width>1.1)
	assert(impact.foot_front==reduced.foot_front && impact.foot_rear==reduced.foot_rear)
	p.squash=0.115
	recovery:=hero_silhouette(p,.Land)
	assert(reduced.head<recovery.head && recovery.head<impact.head)
	p.squash,p.ground,p.vy=-0.16,-1,-300
	jump:=hero_silhouette(p,.Rise)
	assert(jump.head<hero_silhouette(p,.Rise,true).head-3 && jump.coat_width<1)
	assert(p.body==(Rect{51,500,PW,PH}) && hero_elastic(p,true)==(Hero_Elastic{1,1}))
	s:=new(Pack_Session)
	defer free(s)
	sample_pack(&s.layout)
	s.bundled=true
	for i in 0..<s.layout.count {
		box:=pack_room_row(i)
		assert(pack_room_theme(s,i)==Pack_Theme(i+1))
		assert(pack_picker_hit(s,{box.x+1,box.y+1})==i)
		assert(pack_picker_hit(s,{box.x-1,box.y+1})==-1)
		assert(pack_ui_state(s,i)==(.Ready if i==0 else .Locked))
	}
	assert(pack_picker_move(s,0,{up=true})==s.layout.count-1 && pack_picker_move(s,s.layout.count-1,{down=true})==0)
	pad:=UI_Pad_Link{id=-1}
	_=ui_pad_step(&pad,3,true,0,0)
	_=ui_pad_step(&pad,3,true,0,0)
	_=ui_pad_step(&pad,3,false,0,1)
	assert(pad.edge_y>0 && pack_picker_move(s,1,{down=pad.edge_y>0})==2)
	s.cleared[0]=true
	assert(pack_ui_state(s,0)==.Cleared && pack_ui_state(s,1)==.Ready && pack_ui_state(s,2)==.Locked)
	s.bundled=false
	assert(pack_room_theme(s,0)==.Plain && pack_room_theme(s,4)==.Plain)
	fmt.println("PASS Pack visuals #14–17: draw-only landing and jump, certified five room identities, ordered cover, distinct states, mouse and controller selection")
}
