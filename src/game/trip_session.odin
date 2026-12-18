package game

// Local, opted-in facts only. No Controls, route, image, profile path,
// application settings, or input history are retained by this observer.
TRIP_CAP :: 32
Trip_Chapter :: enum {None, Campaign, Momentum, Ferry}
Trip_Lane :: struct {
	chapter:Trip_Chapter,
	room:int,
	mode:Difficulty,
	role:Ferry_Play_Mode,
}
Trip_Key :: struct { lane:Trip_Lane, kind:Trip_Kind }
Trip_Row :: struct { key:Trip_Key, hits:u8 }
Trip_Action :: enum {None,Practice,Dismiss}
Trip_View :: struct {
	enabled,active,practicing,can_practice:bool,
	kind:Trip_Kind,
	evidence:Trip_Evidence,
	drill:Training_Kind,
}
Trip_Tick :: struct {
	live:bool,
	lane:Trip_Lane,
	rewinds,serial:int,
	sample:Trip_Sample,
}
Trip_Session :: struct {
	owner:uintptr,
	rows:[TRIP_CAP]Trip_Row,
	used:int,
	observer:Trip_Observer,
	lane:Trip_Lane,
	tick:int,
	pending,offer:Trip_Evidence,
	pending_rewind,pending_serial:int,
	prior:^Game,
	exercise:Training,
	neutral,pending_jump,pending_action:bool,
	accum:f32,
}

trip_state:Trip_Session

trip_count :: proc(s:^Trip_Session,key:Trip_Key) -> bool {
	if key.lane.chapter==.None || key.kind==.None { return false }
	for &row in s.rows[:s.used] {
		if row.key!=key { continue }
		if row.hits>=2 { return false }
		row.hits+=1
		return row.hits==2
	}
	// Don't evict and re-notify a previously reported key. The maximum
	// retention is fixed, even across long sessions with many exact scopes.
	if s.used<len(s.rows) {
		s.rows[s.used]={key,1}
		s.used+=1
	}
	return false
}

trip_owns :: proc(g:^Game) -> bool {
	return g!=nil && trip_state.owner!=0 && trip_state.owner==uintptr(g)
}

trip_practicing :: proc(g:^Game) -> bool { return trip_owns(g) && trip_state.prior!=nil }

trip_reset :: proc() {
	if trip_state.prior!=nil { free(trip_state.prior) }
	if trip_state.exercise.bookmark!=nil { training_close(&trip_state.exercise) }
	trip_state={}
}

trip_toggle :: proc(g:^Game) -> bool {
	if g==nil || trip_practicing(g) { return false }
	if trip_owns(g) { trip_reset(); return false }
	if trip_state.owner!=0 { return false }
	trip_state.owner=uintptr(g)
	return true
}

trip_lane :: proc(g:^Game) -> Trip_Lane {
	if g.practice || g.checkpoint_drill || g.pack!=nil || g.editor_room!=0 || g.annex_id!=0 ||
	   g.remix_id!=0 || g.challenge.id!=0 || g.wind_id!=0 || g.water_id!=0 ||
	   g.rhythm_id!=0 || g.cable_id!=0 || g.trace_id!=0 || story_live(g) { return {} }
	if g.momentum_id>0 && !g.momentum_practice {
		return {.Momentum,g.momentum_id,g.difficulty,.Solo}
	}
	if g.ferry_id>0 && !g.ferry_practice {
		return {.Ferry,g.ferry_id,g.difficulty,g.ferry_mode}
	}
	if g.momentum_id!=0 || g.ferry_id!=0 || g.stage<0 || g.stage>=ROOM_COUNT { return {} }
	return {.Campaign,g.stage+1,g.difficulty,.Solo}
}

trip_sync :: proc(g:^Game) {
	if !trip_owns(g) || trip_practicing(g) { return }
	s:=&trip_state
	lane:=trip_lane(g)
	if (g.mode!=.Play && g.mode!=.Rewinding && g.mode!=.Pause) || lane!=s.lane || g.ticks<s.tick {
		s.lane,s.tick=lane,g.ticks
		s.pending,s.offer,s.observer={},{},{}
		return
	}
	if g.mode==.Play { trip_rewind_ready(g) }
}

trip_before :: proc(g:^Game,neutral_axis,eligible:bool,jump_edge:=false) -> Trip_Tick {
	if !eligible || !trip_owns(g) || trip_practicing(g) || g.mode!=.Play { return {} }
	trip_sync(g)
	lane:=trip_lane(g)
	if lane.chapter==.None { return {} }
	return {true,lane,g.rewinds,g.serial,trip_sample(g,neutral_axis,jump_edge)}
}

trip_after :: proc(g:^Game,before:Trip_Tick) {
	if !before.live || !trip_owns(g) || trip_practicing(g) || before.lane!=trip_lane(g) { return }
	s:=&trip_state
	s.tick=g.ticks
	e:=trip_decide(&s.observer,before.sample,g)
	if g.serial!=before.serial+1 || g.rewinds!=before.rewinds+1 { return }
	// A new incident invalidates what we were about to say about the
	// previous one, even when the new cause is unknown. Keep only counts.
	s.offer,s.pending={},{}
	if e.kind==.None { return }
	s.pending,s.pending_rewind,s.pending_serial=e,g.rewinds,g.serial
	// An empty historical route may finish as part of the same step.
	if g.mode==.Play { trip_rewind_ready(g) }
}

trip_rewind_ready :: proc(g:^Game) {
	if !trip_owns(g) || trip_practicing(g) || g.mode!=.Play { return }
	s:=&trip_state
	if s.pending.kind==.None { return }
	match:=trip_lane(g)==s.lane && g.rewinds==s.pending_rewind && g.serial==s.pending_serial
	e:=s.pending
	s.pending={}
	if match && trip_count(s,{s.lane,e.kind}) && s.offer.kind==.None { s.offer=e }
}

trip_drill :: proc(lane:Trip_Lane,kind:Trip_Kind) -> Training_Kind {
	#partial switch kind {
	case .No_Jump:
		if lane.chapter==.Campaign || lane.chapter==.Ferry { return .Turn }
	case .Departed_Ferry:
		if lane.chapter==.Campaign && lane.room==3 { return .Ferry }
	}
	return .None
}

trip_view :: proc(g:^Game) -> Trip_View {
	if !trip_owns(g) { return {} }
	s:=&trip_state
	v:=Trip_View{enabled=true,practicing=s.prior!=nil}
	if !v.practicing && g.mode==.Play && s.offer.kind!=.None && trip_lane(g)==s.lane {
		v.active,v.kind,v.evidence=true,s.offer.kind,s.offer
		v.drill=trip_drill(s.lane,s.offer.kind)
		v.can_practice=v.drill!=.None
	}
	return v
}

trip_enter :: proc(g:^Game,_:^Training) -> bool {
	v:=trip_view(g)
	if !v.active || !v.can_practice { return false }
	s:=&trip_state
	s.prior=new(Game)
	s.prior^=g^
	s.offer,s.pending,s.observer={},{},{}
	training_init(&s.exercise)
	training_start(g,&s.exercise,v.drill)
	// The caller's exact Game and Training remain untouched by the exercise.
	// Nothing from the fork can be uploaded as a continuous native run.
	assert(g.rec==nil && g.practice)
	s.neutral,s.pending_jump,s.pending_action,s.accum=true,false,false,0
	return true
}

trip_leave :: proc(g:^Game,_:^Training) -> bool {
	if !trip_practicing(g) { return false }
	s:=&trip_state
	g^=s.prior^
	free(s.prior)
	s.prior=nil
	training_close(&s.exercise)
	s.exercise={}
	s.neutral,s.pending_jump,s.pending_action,s.accum=true,false,false,0
	return true
}

trip_observed_step :: proc(g:^Game,cmd:Controls) {
	// Only the live frame controllers call this, and the pointer permit is
	// established by the human's toggle. All history/replay solvers still
	// enter untouched `step`, never this adapter.
	before:=trip_before(g,cmd.axis==0,true,cmd.jump)
	step(g,cmd)
	trip_after(g,before)
}
