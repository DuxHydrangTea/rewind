package game

WATER_COUNT :: 7
MAX_WATER_BASINS :: 8
MAX_WATER_VALVES :: 8
WATER_EVENTS :: 64
WATER_AIR_TICKS :: 300 // active simulated ticks: 2.5 seconds
WATER_SAFE_AIR :: 78
WATER_VALVE_RATE :: f32(96)
WATER_FLOAT_RATE :: f32(104)

Water_Basin :: struct {box:Rect, depth:f32, current:Vec, float_echo:bool}
Water_Valve :: struct {box:Rect, basin:int, depth:f32}
Water_Layout :: struct {
	basins:[MAX_WATER_BASINS]Water_Basin,
	valves:[MAX_WATER_VALVES]Water_Valve,
	basin_count,valve_count:int,
}
Water_Event_Kind :: enum {Valve,Float,Drown}
Water_Event :: struct {kind:Water_Event_Kind,index,value,tick:int}
Water_State :: struct {
	layout:Water_Layout,
	depth,target:[MAX_WATER_BASINS]f32,
	open:[MAX_WATER_VALVES]bool,
	air,event_seq:int,
	air_history:[PAST_CAP]u16,
	floated:[MAX_BODIES]int,
	events:[WATER_EVENTS]Water_Event,
}

water_check :: proc(level:^Level,layout:^Water_Layout) -> bool {
	if layout.basin_count<0 || layout.basin_count>MAX_WATER_BASINS ||
	   layout.valve_count<0 || layout.valve_count>MAX_WATER_VALVES { return false }
	for basin,i in layout.basins[:layout.basin_count] {
		b:=basin.box
		if !(b.x>=0 && b.y>=0 && b.width>0 && b.height>0 && b.x+b.width<=level.width && b.y+b.height<=H &&
		     basin.depth>=0 && basin.depth<=b.height && abs(basin.current.x)<=180 && abs(basin.current.y)<=700) { return false }
		for j in 0..<i { if overlap(layout.basins[j].box,b) { return false } }
	}
	assigned:[MAX_WATER_BASINS]bool
	for valve in layout.valves[:layout.valve_count] {
		b:=valve.box
		if valve.basin<0 || valve.basin>=layout.basin_count || assigned[valve.basin] ||
		   !(b.x>=0 && b.y>=0 && b.width>0 && b.height>0 && b.x+b.width<=level.width && b.y+b.height<=H) { return false }
		basin:=layout.basins[valve.basin]
		if !(valve.depth>=0 && valve.depth<=basin.box.height) || valve.depth==basin.depth { return false }
		assigned[valve.basin]=true
	}
	return true
}

water_init :: proc(g:^Game) {
	layout:=g.water.layout
	g.water=Water_State{layout=layout,air=WATER_AIR_TICKS}
	for b,i in layout.basins[:layout.basin_count] { g.water.depth[i],g.water.target[i]=b.depth,b.depth }
}

water_surface :: proc(g:^Game,i:int) -> f32 {
	b:=g.water.layout.basins[i].box
	return b.y+b.height-g.water.depth[i]
}

water_wet_box :: proc(g:^Game,i:int) -> Rect {
	b:=g.water.layout.basins[i].box
	return {b.x,water_surface(g,i),b.width,g.water.depth[i]}
}

water_basin_at :: proc(g:^Game,probe:Rect) -> int {
	for i in 0..<g.water.layout.basin_count { if overlap(probe,water_wet_box(g,i)) { return i } }
	return -1
}

water_head_basin :: proc(g:^Game,b:Rect) -> int {
	return water_basin_at(g,{b.x+6,b.y+9,max(1,b.width-12),3})
}

water_head_under :: proc(g:^Game,b:Rect) -> bool {
	return water_head_basin(g,b)>=0
}

water_foot_basin :: proc(g:^Game,b:Rect) -> int {
	return water_basin_at(g,{b.x+4,b.y+b.height-13,max(1,b.width-8),3})
}

water_motion :: proc(g:^Game,b:Rect) -> (f32,Vec,bool) {
	if i:=water_head_basin(g,b); i>=0 { return 0.68,g.water.layout.basins[i].current,true }
	if water_foot_basin(g,b)>=0 { return 0.62,{},false }
	return 1,{},false
}

water_valve_near :: proc(g:^Game,b:Rect) -> int {
	best:=-1
	distance:=f32(48*48+1)
	x,y:=b.x+b.width*0.5,b.y+b.height*0.5
	for v,i in g.water.layout.valves[:g.water.layout.valve_count] {
		h:=v.box
		dx:=x-clamp(x,h.x,h.x+h.width)
		dy:=y-clamp(y,h.y,h.y+h.height)
		d:=dx*dx+dy*dy
		if d<=48*48 && d<distance { best,distance=i,d }
	}
	return best
}

water_record :: proc(g:^Game, kind:Water_Event_Kind,index,value:int) {
	w:=&g.water
	w.events[w.event_seq%WATER_EVENTS]={kind,index,value,g.ticks}
	w.event_seq+=1
	pk_mixed_emit(g,.Water,int(kind),index,value)
}

water_event :: proc(g:^Game,seq:int) -> (Water_Event,bool) {
	w:=&g.water
	if seq<1 || seq>w.event_seq || w.event_seq-seq>=WATER_EVENTS { return {},false }
	return w.events[(seq-1)%WATER_EVENTS],true
}

water_toggle :: proc(g:^Game,i:int) {
	w:=&g.water
	v:=w.layout.valves[i]
	w.open[i]=!w.open[i]
	w.target[v.basin]=v.depth if w.open[i] else w.layout.basins[v.basin].depth
	water_record(g,.Valve,i,int(w.open[i]))
}

water_echo_clear :: proc(g:^Game,id:int,box:Rect) -> bool {
	for other,i in room_solids(g) { if i!=ECHO_BASE+id && overlap(box,other) { return false } }
	return true
}

water_float_once :: proc(g:^Game,basin,serial:int) {
	w:=&g.water
	slot:=-1
	for n,i in w.floated {
		if n==serial { return }
		live:=false
		if n>0 {
			for e in g.bodies[:g.count] { if n==e.number { live=true; break } }
		}
		if slot<0 && !live { slot=i }
	}
	// A serial is tracked only while the corresponding echo is still live.
	if slot>=0 { w.floated[slot]=serial; water_record(g,.Float,basin,serial) }
}

water_move_echo :: proc(g:^Game,id:int) {
	e:=&g.bodies[id]
	if e.ferry!=-1 { return } // A marked ferry/belt already owns this echo.
	for basin,i in g.water.layout.basins[:g.water.layout.basin_count] {
		w:=water_wet_box(g,i)
		if !basin.float_echo || !overlap(w,e.box) { continue }
		next:=e.box
		next.y-=min(WATER_FLOAT_RATE*STEP,max(0,e.box.y-(w.y-8)))
		dy:=next.y-e.box.y
		if dy==0 || next.y<0 || !water_echo_clear(g,id,next) { return }
		passenger:=g.hero.body
		if g.hero.ground==ECHO_BASE+id {
			passenger.y+=dy
			if passenger.y<0 || !water_echo_clear(g,id,passenger) { return }
			g.hero.body=passenger
		} else if overlap(next,passenger) { return }
		e.box=next
		water_float_once(g,i,e.number)
		return
	}
}

water_step :: proc(g:^Game,cmd:Controls,target:Mixed_Target={}) {
	w:=&g.water
	if target.kind==.Water_Valve {
		mixed_applied(g,target)
		water_toggle(g,target.index)
	} else if target.kind==.Water_Float {
		mixed_applied(g,target)
		kill(g,.Water)
		return
	} else if cmd.action {
		if valve:=water_valve_near(g,g.hero.body); valve>=0 { water_toggle(g,valve) }
		else if i:=water_foot_basin(g,g.hero.body); i>=0 && w.layout.basins[i].float_echo {
			// Opt-in placement in marked zones only; exactly the ordinary
			// sacrifice/rewind transaction and one real solid echo.
			kill(g,.Water)
			return
		}
	}
	for i in 0..<w.layout.basin_count {
		delta:=clamp(w.target[i]-w.depth[i],-WATER_VALVE_RATE*STEP,WATER_VALVE_RATE*STEP)
		w.depth[i]+=delta
	}
	for i in 0..<g.count { water_move_echo(g,i) }
}

water_air_step :: proc(g:^Game) {
	w:=&g.water
	basin:=water_head_basin(g,g.hero.body)
	if basin<0 {
		w.air=WATER_AIR_TICKS
		return
	}
	w.air=max(0,w.air-1)
	if w.air==0 && hazard_kind(g,g.hero.body)==.None {
		water_record(g,.Drown,basin,0)
		kill(g,.Drown)
	}
}

water_restore_clear :: proc(g:^Game,p:Player,sample:int) -> bool {
	if g.water.layout.basin_count==0 { return true }
	if !water_head_under(g,p.body) { return true }
	if sample<0 { return false } // Beacons are air pockets, not submerged emergency spawns.
	return int(g.water.air_history[(g.history_at-1-sample+PAST_CAP)%PAST_CAP])>=WATER_SAFE_AIR
}

water_restore_air :: proc(g:^Game) {
	if g.water.layout.basin_count==0 { return }
	if g.preview_ago<0 || !water_head_under(g,g.hero.body) { g.water.air=WATER_AIR_TICKS; return }
	g.water.air=int(g.water.air_history[(g.history_at-1-g.preview_ago+PAST_CAP)%PAST_CAP])
}

launch_water :: proc(g:^Game,id:int) {
	r:=g.rec
	g.rec=nil
	g.time=0
	g.practice=true
	load_room(g,0)
	g.water_id=clamp(id,1,WATER_COUNT)
	water_build(g,g.water_id)
	assert(water_check(&g.level,&g.water.layout))
	water_init(g)
	g.rec=r
	if g.rec!=nil { record_reset(g.rec,g) }
}
