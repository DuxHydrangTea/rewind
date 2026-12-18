// Fixed-tick, spatially local Rhythm devices. No animation clock, random
// number, platform sound state or renderer feeds into this solver.
package game

RHYTHM_COUNT :: 7
MAX_RHYTHM_GROUPS :: 4
MAX_RHYTHM_SHUTTERS :: 6
MAX_RHYTHM_PLATFORMS :: 6
MAX_RHYTHM_LINKS :: 4
RHYTHM_EVENTS :: 64
RHYTHM_BASE :: ANNEX_BASE+MAX_ANNEX_SOLIDS
RHYTHM_SOLIDS :: MAX_RHYTHM_SHUTTERS+MAX_RHYTHM_PLATFORMS

Rhythm_Group :: struct {period,offset:int}
Rhythm_Block :: struct {box:Rect,group,from,ticks:int}
Rhythm_Link :: struct {box:Rect,group:int}
Rhythm_Layout :: struct {
	groups:[MAX_RHYTHM_GROUPS]Rhythm_Group,
	shutters:[MAX_RHYTHM_SHUTTERS]Rhythm_Block,
	platforms:[MAX_RHYTHM_PLATFORMS]Rhythm_Block,
	brakes,switches:[MAX_RHYTHM_LINKS]Rhythm_Link,
	group_count,shutter_count,platform_count,brake_count,switch_count:int,
}
Rhythm_Event_Kind :: enum {Shutter_Hold,Brake_On,Brake_Off,Switch,Platform_On,Platform_Off,Shutter_On,Shutter_Off}
Rhythm_Event :: struct {kind:Rhythm_Event_Kind,index,value,tick:int}
Rhythm_State :: struct {
	layout:Rhythm_Layout,
	clock:[MAX_RHYTHM_GROUPS]int,
	braked,flipped:[MAX_RHYTHM_GROUPS]bool,
	shutter_live,shutter_held:[MAX_RHYTHM_SHUTTERS]bool,
	platform_live,platform_held:[MAX_RHYTHM_PLATFORMS]bool,
	events:[RHYTHM_EVENTS]Rhythm_Event,
	event_seq:int,
}

rhythm_window :: proc(phase,period,from,ticks:int) -> bool {
	if period<=0 || ticks<=0 || phase<0 || phase>=period || from<0 || from>=period { return false }
	return (phase+period-from)%period<ticks
}

rhythm_phase :: proc(g:^Game,i:int) -> int {
	if i<0 || i>=g.rhythm.layout.group_count { return 0 }
	p:=g.rhythm.layout.groups[i].period
	if p<1 { return 0 }
	return (g.rhythm.clock[i]+(p/2 if g.rhythm.flipped[i] else 0))%p
}

rhythm_box_valid :: proc(l:^Level,b:Rect) -> bool {
	return b.x>=0 && b.y>=0 && b.width>0 && b.height>0 && b.x+b.width<=l.width && b.y+b.height<=H
}
rhythm_block_ok :: proc(level:^Level,l:^Rhythm_Layout,a:Rhythm_Block) -> bool {
	if a.group<0 || a.group>=l.group_count || !rhythm_box_valid(level,a.box) { return false }
	p:=l.groups[a.group].period
	return a.from>=0 && a.from<p && a.ticks>0 && a.ticks<p
}

rhythm_check :: proc(level:^Level,l:^Rhythm_Layout) -> bool {
	if l.group_count<0 || l.group_count>MAX_RHYTHM_GROUPS ||
	   l.shutter_count<0 || l.shutter_count>MAX_RHYTHM_SHUTTERS ||
	   l.platform_count<0 || l.platform_count>MAX_RHYTHM_PLATFORMS ||
	   l.brake_count<0 || l.brake_count>MAX_RHYTHM_LINKS ||
	   l.switch_count<0 || l.switch_count>MAX_RHYTHM_LINKS { return false }
	for group in l.groups[:l.group_count] {
		if group.period<24 || group.period>1200 || group.period%2!=0 ||
		   group.offset<0 || group.offset>=group.period { return false }
	}
	for s,i in l.shutters[:l.shutter_count] {
		if !rhythm_block_ok(level,l,s) { return false }
		for prev in l.shutters[:i] { if overlap(prev.box,s.box) { return false } }
	}
	for p,i in l.platforms[:l.platform_count] {
		if !rhythm_block_ok(level,l,p) { return false }
		for s in l.shutters[:l.shutter_count] { if overlap(s.box,p.box) { return false } }
		for prev in l.platforms[:i] { if overlap(prev.box,p.box) { return false } }
	}
	for b in l.brakes[:l.brake_count] { if b.group<0 || b.group>=l.group_count || !rhythm_box_valid(level,b.box) { return false } }
	for s in l.switches[:l.switch_count] { if s.group<0 || s.group>=l.group_count || !rhythm_box_valid(level,s.box) { return false } }
	return true
}

rhythm_event :: proc(g:^Game,seq:int) -> (Rhythm_Event,bool) {
	r:=&g.rhythm
	if seq<1 || seq>r.event_seq || r.event_seq-seq>=RHYTHM_EVENTS { return {},false }
	return r.events[(seq-1)%RHYTHM_EVENTS],true
}
rhythm_record :: proc(g:^Game,kind:Rhythm_Event_Kind,index,value:int) {
	r:=&g.rhythm
	r.events[r.event_seq%RHYTHM_EVENTS]={kind,index,value,g.ticks}
	r.event_seq+=1
	pk_mixed_emit(g,.Rhythm,int(kind),index,value)
}

rhythm_due :: proc(g:^Game,b:Rhythm_Block) -> bool {
	p:=g.rhythm.layout.groups[b.group].period
	return rhythm_window(rhythm_phase(g,b.group),p,b.from,b.ticks)
}
rhythm_occupied :: proc(g:^Game,b:Rect) -> bool {
	// Strict positive overlap only. Standing on top or brushing a shared
	// edge never keeps a shutter or bridge invisible.
	if overlap(g.hero.body,b) { return true }
	for e in g.bodies[:g.count] { if overlap(e.box,b) { return true } }
	return false
}

rhythm_refresh :: proc(g:^Game,report:=true) {
	r:=&g.rhythm
	for s,i in r.layout.shutters[:r.layout.shutter_count] {
		live,held:=r.shutter_live[i],r.shutter_held[i]
		due:=rhythm_due(g,s)
		r.shutter_held[i]=due && rhythm_occupied(g,s.box)
		r.shutter_live[i]=due && !r.shutter_held[i]
		if report {
			if r.shutter_held[i] && !held { rhythm_record(g,.Shutter_Hold,i,s.group) }
			if live!=r.shutter_live[i] { rhythm_record(g,.Shutter_On if r.shutter_live[i] else .Shutter_Off,i,s.group) }
		}
		if !r.shutter_live[i] && g.hero.ground==RHYTHM_BASE+i { g.hero.ground=GROUND_AIR }
	}
	for p,i in r.layout.platforms[:r.layout.platform_count] {
		live:=r.platform_live[i]
		due:=rhythm_due(g,p)
		r.platform_held[i]=due && rhythm_occupied(g,p.box)
		r.platform_live[i]=due && !r.platform_held[i]
		if report && live!=r.platform_live[i] {
			rhythm_record(g,.Platform_On if r.platform_live[i] else .Platform_Off,i,p.group)
		}
		if !r.platform_live[i] && g.hero.ground==RHYTHM_BASE+MAX_RHYTHM_SHUTTERS+i {
			g.hero.ground=GROUND_AIR
		}
	}
}

rhythm_init :: proc(g:^Game) {
	layout:=g.rhythm.layout
	g.rhythm=Rhythm_State{layout=layout}
	for r,i in layout.groups[:layout.group_count] { g.rhythm.clock[i]=r.offset }
	rhythm_refresh(g,false)
}

rhythm_solid_boxes :: proc(g:^Game) -> (out:[RHYTHM_SOLIDS]Rect) {
	r:=&g.rhythm
	for b,i in r.layout.shutters[:r.layout.shutter_count] { if r.shutter_live[i] { out[i]=b.box } }
	for b,i in r.layout.platforms[:r.layout.platform_count] { if r.platform_live[i] { out[MAX_RHYTHM_SHUTTERS+i]=b.box } }
	return
}

rhythm_solid_overlap :: proc(g:^Game,b:Rect) -> bool {
	r:=&g.rhythm
	for s,i in r.layout.shutters[:r.layout.shutter_count] { if r.shutter_live[i] && overlap(s.box,b) { return true } }
	for p,i in r.layout.platforms[:r.layout.platform_count] { if r.platform_live[i] && overlap(p.box,b) { return true } }
	return false
}

rhythm_switch_near :: proc(g:^Game,b:Rect) -> int {
	x,y:=b.x+b.width*0.5,b.y+b.height*0.5
	best:=-1
	dist:=f32(48*48+1)
	for s,i in g.rhythm.layout.switches[:g.rhythm.layout.switch_count] {
		dx:=x-clamp(x,s.box.x,s.box.x+s.box.width)
		dy:=y-clamp(y,s.box.y,s.box.y+s.box.height)
		d:=dx*dx+dy*dy
		if d<=48*48 && d<dist { best,dist=i,d }
	}
	return best
}
rhythm_brake_contact :: proc(brake,b:Rect) -> bool {
	w:=min(brake.x+brake.width,b.x+b.width)-max(brake.x,b.x)
	return w>=6 && abs(brake.y-b.y-b.height)<=8
}
rhythm_brake_near :: proc(g:^Game,b:Rect) -> int {
	for brake,i in g.rhythm.layout.brakes[:g.rhythm.layout.brake_count] {
		if rhythm_brake_contact(brake.box,b) { return i }
	}
	return -1
}

// A key fires at most one rhythm interaction. Callers can withhold this
// action from other optional mechanisms while still advancing their clocks.
rhythm_step :: proc(g:^Game,cmd:Controls,target:Mixed_Target={}) -> bool {
	r:=&g.rhythm
	braked:[MAX_RHYTHM_GROUPS]bool
	for brake in r.layout.brakes[:r.layout.brake_count] {
		for e in g.bodies[:g.count] {
			if rhythm_brake_contact(brake.box,e.box) { braked[brake.group]=true; break }
		}
	}
	for _,i in r.layout.groups[:r.layout.group_count] {
		if r.braked[i]!=braked[i] {
			r.braked[i]=braked[i]
			rhythm_record(g,.Brake_On if braked[i] else .Brake_Off,i,int(braked[i]))
		}
	}
	switch_id:=-1
	imprint:=false
	if target.kind==.Rhythm_Switch {
		switch_id=target.index
		group:=r.layout.switches[switch_id].group
		mixed_applied(g,target)
		r.flipped[group]=!r.flipped[group]
		rhythm_record(g,.Switch,switch_id,group)
	} else if target.kind==.Rhythm_Brake {
		mixed_applied(g,target)
		imprint=true
	} else if cmd.action {
		switch_id=rhythm_switch_near(g,g.hero.body)
		if switch_id>=0 {
			group:=r.layout.switches[switch_id].group
			r.flipped[group]=!r.flipped[group]
			rhythm_record(g,.Switch,switch_id,group)
		} else {
			imprint=g.hero.ground>=0 && rhythm_brake_near(g,g.hero.body)>=0
		}
	}
	for group,i in r.layout.groups[:r.layout.group_count] {
		if !r.braked[i] { r.clock[i]=(r.clock[i]+1)%group.period }
	}
	rhythm_refresh(g)
	if imprint { kill(g,.Rhythm) }
	return switch_id>=0 || imprint
}

rhythm_restore_clear :: proc(g:^Game,p:Player,projected:Rect) -> bool {
	r:=&g.rhythm
	// Even where blocked closure is temporarily deferred by a separate
	// occupant, avoid adding a rewound actor into a due wall or deck.
	for s in r.layout.shutters[:r.layout.shutter_count] {
		if rhythm_due(g,s) && (overlap(p.body,s.box) || overlap(projected,s.box)) { return false }
	}
	for b in r.layout.platforms[:r.layout.platform_count] {
		if rhythm_due(g,b) && (overlap(p.body,b.box) || overlap(projected,b.box)) { return false }
	}
	if p.ground>=RHYTHM_BASE && p.ground<RHYTHM_BASE+RHYTHM_SOLIDS {
		boxes:=rhythm_solid_boxes(g)
		b:=boxes[p.ground-RHYTHM_BASE]
		return b.width>0 && p.body.x<b.x+b.width && b.x<p.body.x+p.body.width &&
		       abs(p.body.y+p.body.height-b.y)<0.55
	}
	return true
}

launch_rhythm :: proc(g:^Game,id:int,record:=true) {
	r:=g.rec
	g.rec=nil
	g.time=0
	g.practice=true
	load_room(g,0)
	g.rhythm_id=clamp(id,1,RHYTHM_COUNT)
	g.rhythm_practice=!record
	rhythm_build(g,g.rhythm_id)
	assert(rhythm_check(&g.level,&g.rhythm.layout))
	rhythm_init(g)
	if record { g.rec=r }
	if g.rec!=nil { record_reset(g.rec,g) }
}
