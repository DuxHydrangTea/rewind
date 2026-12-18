package game

import "core:hash"

CABLE_EVENTS :: 64
CABLE_ROOMS :: 7
CABLE_MIN_TICKS :: 24
CABLE_MAX_TICKS :: 480
CABLE_DRIFT :: 12
CABLE_Rail_Count :: 6
CABLE_Group_Count :: 4
Cable_Rail :: struct {start,primary,alternate:Vec, ticks,group:int}
Cable_Link :: struct {box:Rect,group:int}
Cable_Layout :: struct {
	rails:[CABLE_Rail_Count]Cable_Rail,
	switches,selectors:[CABLE_Group_Count]Cable_Link,
	rail_count,switch_count,selector_count,group_count:int,
}
Cable_Trip :: struct {rail,progress:int,alternate,active:bool}
Cable_Sample :: struct {
	x_drift:f32,
	progress:u16,
	rail,flags,drift_ticks,remount:u8,
}
Cable_Event_Kind :: enum {Attach,Release,Switch,Hold_On,Hold_Off,Blocked,Finish,Branch}
Cable_Event :: struct {tick:int,kind:Cable_Event_Kind,index,value:int}
Cable_State :: struct {
	layout:Cable_Layout,
	trip:Cable_Trip,
	manual,held:[CABLE_Group_Count]bool,
	x_drift:f32,
	drift_ticks,remount:int,
	history:[PAST_CAP]Cable_Sample,
	events:[CABLE_EVENTS]Cable_Event,
	event_seq:int,
	event_digest:u64,
}

cable_box :: proc(p:Vec) -> Rect { return {p.x-PW/2,p.y,PW,PH} }
cable_station :: proc(g:^Game) -> bool { return g.cable.layout.rail_count>0 }
cable_rider :: proc(g:^Game) -> bool {
	return g.cable.trip.active && g.cable.trip.rail>=0 && g.cable.trip.rail<g.cable.layout.rail_count
}

cable_point_ok :: proc(v:Vec) -> bool {
	return v.x>=PW/2 && v.x<=8192-PW/2 && v.y>=-72 && v.y<=H-PH
}
cable_run_ok :: proc(a,b:Vec,ticks:int) -> bool {
	return cable_point_ok(b) && a!=b && abs(a.x-b.x)<=f32(ticks*9) && abs(a.y-b.y)<=f32(ticks*9)
}
cable_layout_ok :: proc(l:^Cable_Layout) -> bool {
	if l==nil || l.rail_count<0 || l.rail_count>len(l.rails) ||
	   l.group_count<0 || l.group_count>CABLE_Group_Count ||
	   l.switch_count<0 || l.switch_count>len(l.switches) ||
	   l.selector_count<0 || l.selector_count>len(l.selectors) { return false }
	if l.rail_count==0 { return l.group_count==0 && l.switch_count==0 && l.selector_count==0 }
	for r,i in l.rails[:l.rail_count] {
		if r.ticks<CABLE_MIN_TICKS || r.ticks>CABLE_MAX_TICKS || r.group< -1 || r.group>=l.group_count ||
		   !cable_point_ok(r.start) || !cable_run_ok(r.start,r.primary,r.ticks) ||
		   (r.group>=0 && (!cable_run_ok(r.start,r.alternate,r.ticks) || r.alternate==r.primary)) { return false }
		for prev in l.rails[:i] { if prev.start==r.start { return false } }
	}
	for link in l.switches[:l.switch_count] {
		if !cable_link_ok(link,l.group_count) { return false }
	}
	for link in l.selectors[:l.selector_count] {
		if !cable_link_ok(link,l.group_count) { return false }
	}
	return true
}
cable_link_ok :: proc(link:Cable_Link,groups:int) -> bool {
	b:=link.box
	return link.group>=0 && link.group<groups && b.x>=0 && b.y>=0 &&
	       b.width>0 && b.height>0 && b.x+b.width<=8192 && b.y+b.height<=H
}

cable_words :: proc(seed:u64,xs:..u32) -> u64 {
	wire:[48]byte
	assert(len(xs)<=12)
	for x,i in xs { rt_u32(wire[:],i*4,x) }
	return hash.fnv64a(wire[:len(xs)*4],seed)
}
cable_layout_hash :: proc(l:^Cable_Layout) -> u64 {
	if !cable_layout_ok(l) { return 0 }
	h:=cable_words(0xcbf29ce484222325,u32(l.rail_count),u32(l.group_count),u32(l.switch_count),u32(l.selector_count))
	for r in l.rails[:l.rail_count] {
		h=cable_words(h,transmute(u32)r.start.x,transmute(u32)r.start.y,
			transmute(u32)r.primary.x,transmute(u32)r.primary.y,u32(r.ticks),u32(r.group))
		if r.group>=0 { h=cable_words(h,transmute(u32)r.alternate.x,transmute(u32)r.alternate.y) }
	}
	groups:=[2][]Cable_Link{l.switches[:l.switch_count],l.selectors[:l.selector_count]}
	for links in groups {
		for item in links {
			b:=item.box
			h=cable_words(h,u32(item.group),transmute(u32)b.x,transmute(u32)b.y,transmute(u32)b.width,transmute(u32)b.height)
		}
	}
	return h
}

cable_init :: proc(g:^Game,l:Cable_Layout) {
	g.cable=Cable_State{layout=l,event_digest=0xcbf29ce484222325}
	assert(cable_layout_ok(&g.cable.layout))
}

cable_mark :: proc(g:^Game,k:Cable_Event_Kind,i,v:int) {
	c:=&g.cable
	e:=Cable_Event{g.ticks,k,i,v}
	c.events[c.event_seq%CABLE_EVENTS]=e
	c.event_seq+=1
	c.event_digest=cable_words(c.event_digest,u32(e.tick),u32(k),u32(i),u32(v))
	pk_mixed_emit(g,.Cable,int(k),i,v)
}
cable_event :: proc(g:^Game,seq:int) -> (Cable_Event,bool) {
	c:=&g.cable
	if seq<=max(0,c.event_seq-CABLE_EVENTS) || seq>c.event_seq { return {},false }
	return c.events[(seq-1)%CABLE_EVENTS],true
}

cable_branch :: proc(g:^Game,group:int) -> bool {
	return group>=0 && group<g.cable.layout.group_count && (g.cable.manual[group] || g.cable.held[group])
}

cable_feet :: proc(b,p:Rect) -> bool {
	return min(b.x+b.width,p.x+p.width)-max(b.x,p.x)>=6 &&
	       abs((b.y+b.height)-(p.y+p.height/2))<=9
}
cable_refresh :: proc(g:^Game) {
	c:=&g.cable
	holds:[CABLE_Group_Count]bool
	for l in c.layout.selectors[:c.layout.selector_count] {
		for e in g.bodies[:g.count] {
			if cable_feet(e.box,l.box) { holds[l.group]=true; break }
		}
	}
	for i in 0..<c.layout.group_count {
		if holds[i]==c.held[i] { continue }
		c.held[i]=holds[i]
		cable_mark(g,.Hold_On if holds[i] else .Hold_Off,i,int(holds[i]))
	}
}

cable_target :: proc(r:Cable_Rail,alt:bool) -> Vec { return r.alternate if alt else r.primary }
cable_point :: proc(r:Cable_Rail,tick:int,alt:bool) -> Vec {
	return r.start+(cable_target(r,alt)-r.start)*(f32(tick)/f32(r.ticks))
}

// Sample the swept player body, not a point on the cable. Four-pixel
// subdivisions safely cover thin stock obstacles, preserving first contact.
cable_sweep :: proc(g:^Game,from,to:Rect) -> (Rect,bool,Death_Kind) {
	boxes:=room_solids(g)
	dx,dy:=to.x-from.x,to.y-from.y
	n:=max(1,1+int(max(abs(dx),abs(dy))/4))
	last:=from
	for i in 1..=n {
		t:=f32(i)/f32(n)
		p:=Rect{from.x+dx*t,from.y+dy*t,PW,PH}
		if p.x<0 || p.x+p.width>g.level.width || p.y< -72 { return last,false,.None }
		for b in boxes { if overlap(p,b) { return last,false,.None } }
		if hazard:=hazard_kind(g,p); hazard!=.None { return p,false,hazard }
		last=p
	}
	return to,true,.None
}

cable_attach_index :: proc(g:^Game) -> int {
	if cable_rider(g) || g.cable.remount>0 { return -1 }
	p:=g.hero.body
	nearest,best:=-1,f32(1e7)
	for r,i in g.cable.layout.rails[:g.cable.layout.rail_count] {
		dx,dy:=abs(p.x+PW/2-r.start.x),abs(p.y-r.start.y)
		if dx>42 || dy>26 || dx+dy>=best { continue }
		if _,ok,_:=cable_sweep(g,p,cable_box(r.start)); ok { nearest,best=i,dx+dy }
	}
	return nearest
}

cable_mount :: proc(g:^Game,rail:int) {
	c:=&g.cable
	r:=c.layout.rails[rail]
	alt:=cable_branch(g,r.group)
	c.trip={rail,0,alt,true}
	c.x_drift,c.drift_ticks=0,0
	p:=&g.hero
	p.body,p.ground,p.vy,p.grace,p.buffer=cable_box(r.start),GROUND_AIR,0,0,0
	if d:=cable_target(r,alt).x-r.start.x; d!=0 { p.face=1 if d>0 else -1 }
	cable_mark(g,.Attach,rail,int(alt))
	if r.group>=0 { cable_mark(g,.Branch,rail,int(alt)) }
}
cable_detach :: proc(g:^Game,k:Cable_Event_Kind,leap:bool=false) {
	c:=&g.cable
	j:=c.trip
	r:=c.layout.rails[j.rail]
	vel:=(cable_target(r,j.alternate)-r.start)/(f32(r.ticks)*STEP)
	c.trip.active=false
	c.remount=10
	if k==.Blocked { vel={} }
	c.x_drift=clamp(vel.x,-0.82*SPEED,0.82*SPEED)
	c.drift_ticks=CABLE_DRIFT if c.x_drift!=0 else 0
	p:=&g.hero
	p.vy=clamp(vel.y,-190,170)
	if leap {
		p.vy=min(p.vy,-260)
		if g.challenge.id!=0 { g.challenge.jumps+=1 }
		if g.pack!=nil { g.pack_jumps+=1 }
	}
	p.ground,p.grace,p.buffer=GROUND_AIR,0,0
	mixed_wet_release(g)
	cable_mark(g,k,j.rail,int(j.alternate))
}

cable_step :: proc(g:^Game,cmd:Controls,target:Mixed_Target={}) -> (consumed,moved:bool) {
	c:=&g.cable
	c.remount=max(0,c.remount-1)
	cable_refresh(g)
	if cable_rider(g) {
		if cmd.jump || cmd.action || target.kind==.Cable_Release {
			if target.kind==.Cable_Release { mixed_applied(g,target) }
			cable_detach(g,.Release,cmd.jump)
			return cmd.action || target.kind==.Cable_Release,true
		}
		j:=&c.trip
		r:=c.layout.rails[j.rail]
		last:=cable_box(cable_point(r,j.progress,j.alternate))
		if abs(g.hero.body.x-last.x)>0.02 || abs(g.hero.body.y-last.y)>0.02 {
			cable_detach(g,.Blocked)
			return false,true
		}
		to:=cable_box(cable_point(r,j.progress+1,j.alternate))
		pos,clear,hazard:=cable_sweep(g,g.hero.body,to)
		g.hero.body=pos
		if hazard!=.None { kill(g,hazard); return false,true }
		if !clear { cable_detach(g,.Blocked); return false,true }
		j.progress+=1
		if j.progress==r.ticks { cable_detach(g,.Finish) }
		return false,true
	}
	if g.mixed.enabled {
		#partial switch target.kind {
		case .Cable_Switch:
			l:=c.layout.switches[target.index]
			mixed_applied(g,target)
			c.manual[l.group]=!c.manual[l.group]
			cable_mark(g,.Switch,target.index,l.group)
			return true,false
		case .Cable_Attach:
			if _,ok,_:=cable_sweep(g,g.hero.body,cable_box(c.layout.rails[target.index].start)); ok {
				mixed_applied(g,target)
				cable_mount(g,target.index)
				return true,true
			}
		case .Cable_Selector:
			mixed_applied(g,target)
			kill(g,.Cable)
			return true,true
		}
		return false,false
	}
	if !cmd.action { return false,false }
	p:=g.hero.body
	for l,i in c.layout.switches[:c.layout.switch_count] {
		b:=l.box
		b.x-=10
		b.width+=20
		if overlap(p,b) {
			// A solid echo can hold its channel on alternate while the
			// manual setting changes; it never freezes other channels.
			c.manual[l.group]=!c.manual[l.group]
			cable_mark(g,.Switch,i,l.group)
			return true,false
		}
	}
	if i:=cable_attach_index(g); i>=0 { cable_mount(g,i); return true,true }
	for l in c.layout.selectors[:c.layout.selector_count] {
		if g.hero.ground>=0 && cable_feet(p,l.box) { kill(g,.Cable); return true,true }
	}
	return false,false
}
cable_horizontal :: proc(g:^Game,dx:f32) -> f32 {
	c:=&g.cable
	if c.drift_ticks<=0 { return dx }
	n:=c.drift_ticks
	c.drift_ticks-=1
	return clamp(dx+c.x_drift*STEP*f32(n)/CABLE_DRIFT,-SPEED*STEP*1.20,SPEED*STEP*1.20)
}
