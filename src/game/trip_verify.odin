package game

import "core:testing"

@(test)
trip_match_is_scoped_once_and_bounded :: proc(_:^testing.T) {
	s: Trip_Session
	base:=Trip_Key{lane={chapter=.Campaign,room=2,mode=.Standard},kind=.No_Jump}
	other_mode:=base
	other_mode.lane.mode=.Hard
	other_room:=base
	other_room.lane.room=3
	other_kind:=base
	other_kind.kind=.Beam_Shutter
	assert(!trip_count(&s,base))
	assert(!trip_count(&s,other_mode))
	assert(!trip_count(&s,other_room))
	assert(!trip_count(&s,other_kind))
	assert(trip_count(&s,base))
	assert(!trip_count(&s,base))
	assert(trip_count(&s,other_mode))
	assert(trip_count(&s,other_room))
	assert(trip_count(&s,other_kind))
	for i in 10..<10+TRIP_CAP*2 {
		k:=base
		k.lane.room=i
		assert(!trip_count(&s,k))
	}
	assert(!trip_count(&s,base))
	assert(s.used==TRIP_CAP)
}

@(test)
trip_actual_unknown_kill_discards_old_offer :: proc(_:^testing.T) {
	trip_reset()
	defer trip_reset()
	g:=new(Game)
	defer free(g)
	restart(g)
	assert(trip_toggle(g))
	trip_sync(g)
	key:=Trip_Key{lane=trip_lane(g),kind=.No_Jump}
	assert(!trip_count(&trip_state,key) && trip_count(&trip_state,key))
	trip_state.offer={kind=.No_Jump}
	assert(trip_view(g).active)
	for _ in 0..<300 {
		before:=trip_before(g,false,true)
		step(g,{axis=1})
		trip_after(g,before)
		if g.serial>0 { break }
	}
	assert(g.serial==1 && g.death_kind==.Thorns && g.mode==.Rewinding)
	assert(trip_state.offer.kind==.None)
	for _ in 0..<150 {
		if g.mode!=.Rewinding { break }
		step(g,{})
	}
	assert(g.mode==.Play)
	trip_rewind_ready(g)
	assert(!trip_view(g).active && trip_state.used==1 && !trip_count(&trip_state,key))
}

@(test)
trip_clipped_jump_cannot_be_called_no_jump :: proc(_:^testing.T) {
	// Native air state after an eligible jump consumed both the buffer and
	// coyote time, then a flush ceiling canceled upward velocity in-tick.
	// No visible displacement is not evidence that the impulse never fired.
	o:Trip_Observer
	p:=Player{ground=GROUND_AIR,body={172,500,PW,PH}}
	b:=Trip_Sample{valid=true,jump_edge=true,supported=true,
	               ground=0,pose=p.body,support={0,548,200,24},grace=COYOTE}
	trip_observe_air(&o,b,p,false)
	assert(!o.departed)
}
