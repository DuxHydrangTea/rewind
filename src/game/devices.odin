package game

MAX_WINDS :: 8
MAX_BELTS :: 6
MAX_CRUMBLES :: 6
CRUMBLE_TICKS :: 96 // 0.80 simulated seconds at 120 Hz.
DEVICE_EVENTS :: 64
BELT_RIDER_OFFSET :: 2

Device_Direction :: enum {Left,Right,Up,Down}
Device_Wind :: struct {box:Rect, dir:Device_Direction, strong:bool}
Device_Belt :: struct {tile:int, speed:f32, carry:bool}
Device_Crumble :: struct {tile,duration:int}
Device_Layout :: struct {
	winds:[MAX_WINDS]Device_Wind,
	belts:[MAX_BELTS]Device_Belt,
	crumbles:[MAX_CRUMBLES]Device_Crumble,
	wind_count,belt_count,crumble_count:int,
}
Device_Event_Kind :: enum {Collapse,First_Carry}
Device_Event :: struct {kind:Device_Event_Kind, index,value,tick:int}
Devices :: struct {
	layout:Device_Layout,
	crumble_started:[MAX_CRUMBLES]int,
	carry_seen:[MAX_BODIES]int,
	events:[DEVICE_EVENTS]Device_Event,
	event_seq:int,
}

device_check :: proc(level:^Level,d:^Device_Layout) -> bool {
	if d.wind_count<0 || d.wind_count>MAX_WINDS || d.belt_count<0 || d.belt_count>MAX_BELTS ||
	   d.crumble_count<0 || d.crumble_count>MAX_CRUMBLES { return false }
	for w in d.winds[:d.wind_count] {
		b:=w.box
		if !(b.width>0 && b.height>0 && b.x>=0 && b.y>=0 && b.x+b.width<=level.width && b.y+b.height<=H) ||
		   int(w.dir)<int(Device_Direction.Left) || int(w.dir)>int(Device_Direction.Down) { return false }
	}
	assigned:[MAX_TILES]bool
	for b in d.belts[:d.belt_count] {
		if b.tile<0 || b.tile>=level.count || !(abs(b.speed)>=12 && abs(b.speed)<=320) { return false }
		t:=level.tiles[b.tile]
		if assigned[b.tile] || t.travel!=0 || t.box.width<PW || t.box.height<=0 { return false }
		assigned[b.tile]=true
	}
	for c in d.crumbles[:d.crumble_count] {
		if c.tile<0 || c.tile>=level.count || c.duration<0 || c.duration>1200 { return false }
		t:=level.tiles[c.tile]
		if assigned[c.tile] || t.flag || t.travel!=0 || t.spikes!=0 || t.box.width<PW || t.box.height<=0 { return false }
		assigned[c.tile]=true
	}
	return true
}

device_wind :: proc(g:^Game,b:Rect) -> Vec {
	force:Vec
	for w in g.devices.layout.winds[:g.devices.layout.wind_count] {
		if !overlap(b,w.box) { continue }
		x,y:=f32(148),f32(1050)
		if !w.strong { x,y=64,430 }
		switch w.dir {
		case .Left: force.x-=x
		case .Right: force.x+=x
		case .Up: force.y-=y
		case .Down: force.y+=y
		}
	}
	return {clamp(force.x,-192,192),clamp(force.y,-1150,1150)}
}

device_crumble_used :: proc(g:^Game,i:int) -> bool {
	return g.devices.crumble_started[i]>0
}
device_crumble_remaining :: proc(g:^Game,i:int) -> int {
	d:=g.devices.layout.crumbles[i].duration
	if d==0 { d=CRUMBLE_TICKS }
	start:=g.devices.crumble_started[i]
	return d if start==0 else max(0,d-(g.ticks+1-start))
}
device_tile_live :: proc(g:^Game,tile:int) -> bool {
	for c,i in g.devices.layout.crumbles[:g.devices.layout.crumble_count] {
		if c.tile==tile { return device_crumble_remaining(g,i)>0 }
	}
	return true
}

device_belt_for :: proc(g:^Game, id:int) -> int {
	if id<0 || id>=g.level.count { return -1 }
	for rule,i in g.devices.layout.belts[:g.devices.layout.belt_count] {
		if rule.tile==id { return i }
	}
	return -1
}

device_belt_speed :: proc(g:^Game,p:Player) -> f32 {
	i:=device_belt_for(g,p.ground)
	if i<0 { return 0 }
	b:=g.devices.layout.belts[i]
	t:=g.level.tiles[b.tile].box
	if p.body.x+p.body.width<=t.x || p.body.x>=t.x+t.width { return 0 }
	return b.speed
}

device_belt_rider :: proc(g:^Game,p:Player) -> int {
	i:=device_belt_for(g,p.ground)
	if i<0 || !g.devices.layout.belts[i].carry { return -1 }
	if device_belt_speed(g,p)==0 { return -1 }
	return -i-BELT_RIDER_OFFSET
}

device_record :: proc(g:^Game,kind:Device_Event_Kind,index,value:int) {
	d:=&g.devices
	d.events[d.event_seq%DEVICE_EVENTS]={kind,index,value,g.ticks}
	d.event_seq+=1
	pk_mixed_emit(g,.Wind,int(kind),index,value)
}
device_event :: proc(g:^Game,seq:int) -> (Device_Event,bool) {
	d:=&g.devices
	if seq<1 || seq>d.event_seq || d.event_seq-seq>=DEVICE_EVENTS { return {},false }
	return d.events[(seq-1)%DEVICE_EVENTS],true
}

device_move_echo :: proc(g:^Game,id:int) {
	e:=&g.bodies[id]
	slot:=-e.ferry-BELT_RIDER_OFFSET
	if slot<0 || slot>=g.devices.layout.belt_count { return }
	rule:=g.devices.layout.belts[slot]
	belt:=g.level.tiles[rule.tile].box
	// Exact death origin can hang over the belt. Movement stops at the
	// departing edge without snapping toward the interior.
	lo,hi:=belt.x,belt.x+belt.width-PW
	v:=rule.speed*STEP
	next_x:=min(e.box.x+v,max(e.box.x,hi)) if v>0 else max(e.box.x+v,min(e.box.x,lo))
	next:=e.box
	next.x=next_x
	if g.rhythm.layout.group_count>0 && rhythm_solid_overlap(g,next) { return }
	for b,i in g.level.tiles[:g.level.count] {
		if tile_active(g,i) && overlap(next,b.box) { return }
	}
	for b,i in g.bodies[:g.count] {
		if i!=id && overlap(next,b.box) { return }
	}
	for b in extra_solids(g) { if overlap(next,b) { return } }
	if overlap(next,g.hero.body) && g.hero.ground!=ECHO_BASE+id {
		// A newly deposited echo may already overlap the rewinding avatar
		// in source poses, but active physics never drags it into the player.
		return
	}
	dx:=next.x-e.box.x
	if dx==0 { return }
	if g.hero.ground==ECHO_BASE+id {
		passenger:=g.hero.body
		passenger.x+=dx
		boxes:=room_solids(g)
		for b,i in boxes {
			if i!=ECHO_BASE+id && overlap(passenger,b) { return }
		}
		if passenger.x<0 || passenger.x+PW>g.level.width { return }
		g.hero.body=passenger
	}
	e.box,e.anchor=next,e.anchor+dx
	if g.devices.carry_seen[id]!=e.number {
		g.devices.carry_seen[id]=e.number
		device_record(g,.First_Carry,slot,e.number)
	}
}

device_step :: proc(g:^Game) {
	d:=&g.devices
	for c,i in d.layout.crumbles[:d.layout.crumble_count] {
		if d.crumble_started[i]==0 && g.hero.ground==c.tile {
			d.crumble_started[i]=g.ticks+1
		}
		if !device_crumble_used(g,i) { continue }
		length:=c.duration if c.duration>0 else CRUMBLE_TICKS
		if g.ticks+1-d.crumble_started[i]==length {
			device_record(g,.Collapse,i,c.tile)
			if g.hero.ground==c.tile { g.hero.ground=GROUND_AIR }
		}
	}
	if d.layout.belt_count>0 {
		for i in 0..<g.count { device_move_echo(g,i) }
	}
}

device_imprint :: proc(g:^Game,cmd:Controls) -> bool {
	if !cmd.action || device_belt_rider(g,g.hero)==-1 { return false }
	kill(g,.Belt)
	return true
}

launch_wind :: proc(g:^Game,id:int) {
	r:=g.rec
	g.rec=nil
	g.time=0
	g.practice=true
	load_room(g,0)
	g.wind_id=clamp(id,1,WIND_COUNT)
	wind_build(g,g.wind_id)
	assert(device_check(&g.level,&g.devices.layout))
	g.rec=r
	if g.rec!=nil { record_reset(g.rec,g) }
}
