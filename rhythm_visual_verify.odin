package main

import "core:fmt"

verify_rhythm_visual :: proc() {
	p:=Player{body={55,500,PW,PH},face=-1,ground=0}
	m:=hero_turn_curve(p,3,false)
	assert(m < -0.65 && hero_turn_curve(p,HERO_TURN_TICKS,false)==0 && hero_turn_curve(p,3,true)==0)
	first:=hero_silhouette(p,.Idle,false)
	turn:=hero_silhouette(p,.Idle,false,m)
	assert(turn.tilt<0 && turn.center==first.center &&
	       turn.foot_front==first.foot_front && turn.foot_rear==first.foot_rear &&
	       turn.hand_front.x<first.hand_front.x)
	assert(hero_silhouette(p,.Idle,true,m)==hero_silhouette(p,.Idle,true))
	p.face=1
	assert(hero_turn_curve(p,3,false)>0)
	p.ground=-1
	assert(hero_turn_curve(p,3,false)==0 && p.body==(Rect{55,500,PW,PH}))

	periods:=[?]int{24,72,120,228,294}
	for period in periods {
		for from in 0..<period {
			duration:=1+((from*29+7)%(period-1))
			for phase in 0..<period {
				d:=rhythm_ui_deadline(phase,period,from,duration)
				assert(d.next>=1 && d.next<=d.span && d.solid==rhythm_window(phase,period,from,duration))
				assert(rhythm_window((phase+d.next-1)%period,period,from,duration)==d.solid)
				assert(rhythm_window((phase+d.next)%period,period,from,duration)!=d.solid)
			}
		}
	}
	g:=new(Game)
	defer free(g)
	rhythm_build(g,1)
	rhythm_init(g)
	g.mode=.Play
	b:=g.rhythm.layout.shutters[0]
	g.rhythm.clock[0]=b.ticks-1
	rhythm_refresh(g,false)
	c:=rhythm_ui_cue(g,b,g.rhythm.shutter_live[0],g.rhythm.shutter_held[0])
	assert(c.solid && !c.held && !c.paused && c.next==1)
	g.mode=.Pause
	c=rhythm_ui_cue(g,b,true,false)
	assert(c.solid && c.paused && c.next==-1)
	g.mode=.Play
	g.rhythm.braked[0]=true
	assert(rhythm_ui_cue(g,b,true,false).next==-1)
	g.rhythm.braked[0]=false
	g.hero.body=b.box
	rhythm_refresh(g,false)
	c=rhythm_ui_cue(g,b,g.rhythm.shutter_live[0],g.rhythm.shutter_held[0])
	assert(c.held && !c.solid && c.next==-1)
	g.hero.body.x-=400
	g.rhythm.clock[0]=b.ticks
	rhythm_refresh(g,false)
	c=rhythm_ui_cue(g,b,g.rhythm.shutter_live[0],g.rhythm.shutter_held[0])
	assert(!c.solid && !c.held && c.next==g.rhythm.layout.groups[0].period-b.ticks)

	texts:=RHYTHM_HINT_VI
	for i in 1..=RHYTHM_COUNT {
		r:=station_card_rect(i)
		assert(rhythm_picker_hit({r.x+3,r.y+3})==i && len(rhythm_title(i))>0 && len(texts[i-1])>0)
	}
	assert(rhythm_picker_move(7,{right=true})==1 && rhythm_picker_move(1,{left=true})==7)
	pad:=UI_Pad_Link{id=-1}
	_=ui_pad_step(&pad,2,true,0,0)
	_=ui_pad_step(&pad,2,true,0,0)
	_=ui_pad_step(&pad,2,false,0,1)
	assert(pad.edge_y>0 && rhythm_picker_move(1,{down=pad.edge_y>0})==5)
	fmt.println("PASS Rhythm visuals #14–17: true-facing turn anchored at boots, exact transition ticks/hold states, seven-room picker and software pad navigation")
}
