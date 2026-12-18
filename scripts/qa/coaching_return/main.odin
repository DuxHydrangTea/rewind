// Detached test driver only. Every fall/jump and training move comes from
// the original player and its ordinary Controls, never a patched pose.
package main

import g "./src/game"
import "core:fmt"
import "core:mem"

same_bytes :: proc(l,r:[]byte) -> bool {
	if len(l)!=len(r) { return false }
	for x,i in l { if x!=r[i] { return false } }
	return true
}
remember_bytes :: proc(data:[]byte) -> (copy_of:[]byte) {
	copy_of=make([]byte,len(data))
	copy(copy_of,data)
	return
}

observe :: proc(w:^g.Game,t:^g.Training,c:g.Controls) {
	if w.mode==.Rewinding {
		g.finish_rewind(w)
		g.trip_rewind_ready(w)
		return
	}
	assert(w.mode==.Play)
	first:=g.trip_before(w,c.axis==0,true,c.jump)
	g.training_step(w,t,c)
	g.trip_after(w,first)
}

fall_once :: proc(w:^g.Game,t:^g.Training,short:=false) {
	serial:=w.serial
	for _ in 0..<500 {
		observe(w,t,{axis=0 if short && w.hero.ground==g.GROUND_AIR else 1})
		if w.mode==.Rewinding { break }
	}
	assert(w.mode==.Rewinding && w.serial==serial+1 && w.death_kind==.Void,
		fmt.tprintf("room=%d attempt=%d outcome=%v/%v hero=%v",w.stage+1,serial+1,w.mode,w.death_kind,w.hero.body))
	assert(!g.trip_enter(w,t),"The active rewind must not be interrupted by an invitation.")
	observe(w,t,{})
	assert(w.mode==.Play)
}

native_valid_jump :: proc() {
	w:=new(g.Game)
	defer free(w)
	t:g.Training
	g.training_init(&t)
	defer g.training_close(&t)
	g.load_room(w,1)
	g.trip_toggle(w)
	defer g.trip_toggle(w)
	for w.hero.body.x<211 {
		observe(w,&t,{axis=1})
		assert(w.ticks<200 && w.mode==.Play)
	}
	assert(w.hero.ground==0)
	observe(w,&t,{axis=1,jump=true,held=true})
	assert(w.hero.ground==g.GROUND_AIR && w.hero.vy<0)
	for _ in 0..<140 {
		if w.hero.ground==1 { break }
		observe(w,&t,{axis=1,held=true})
		assert(w.mode==.Play && w.serial==0)
	}
	assert(w.hero.ground==1 && w.serial==0 && !g.trip_enter(w,&t))
	fmt.println("PASS verified jump: real Room 2 takeoff crosses the gap; no drill cue")
}

return_game :: proc(stage:int) {
	w:=new(g.Game)
	defer free(w)
	r:=new(g.Run_Recorder)
	defer { g.run_close(r); free(r) }
	r.unlocked=5
	w.rec,w.unlocked=r,4
	g.load_room(w,stage)
	t:g.Training
	g.training_init(&t)
	defer g.training_close(&t)
	g.trip_toggle(w)
	defer g.trip_toggle(w)
	assert(!g.trip_enter(w,&t))
	assert(!g.trip_view(w).active)
	fall_once(w,&t)
	assert(!g.trip_enter(w,&t),"A single actual fall must not force or offer a drill.")
	fall_once(w,&t,true)
	for _ in 0..<15 { observe(w,&t,{}) }
	assert(w.ticks>0 && w.history_count==15 && w.count==2 && w.rec==r && r.tape.n>0)
	assert(!w.finished_run && t.kind==.None && w.unlocked==4)
	// Exercise an ordinary attached recorder with persistence enabled
	// while the local fork actually runs. Detached test uses a private save.
	r.persist=true
	keep_game:=remember_bytes(mem.ptr_to_bytes(w))
	defer delete(keep_game)
	keep_rec:=remember_bytes(mem.ptr_to_bytes(r))
	defer delete(keep_rec)
	keep_tape:=remember_bytes(r.tape.data)
	defer delete(keep_tape)
	keep_bookmark:=remember_bytes(mem.ptr_to_bytes(t.bookmark))
	defer delete(keep_bookmark)
	saved_training:=t
	age,ticks,serial:=w.time,w.ticks,w.serial
	ferry_x:=w.level.tiles[1].box.x
	input_count:=r.tape.n
	oracle:=new(g.Game)
	defer free(oracle)
	oracle^=w^
	oracle.rec=nil
	assert(same_bytes(keep_rec,mem.ptr_to_bytes(r)) && same_bytes(keep_tape,r.tape.data))
	assert(g.trip_enter(w,&t),"Explicit selection after two observed void falls must open its Turn drill.")
	assert(w.practice && w.rec==nil && g.trip_state.exercise.kind==.Turn && t==saved_training && !w.finished_run)
	used,rows:=g.trip_state.used,g.trip_state.rows
	assert(w.level.portal.x<0 && !g.trip_enter(w,&t),"The selected real drill is isolated, not a nested fork.")
	for i in 0..<150 {
		if w.mode!=.Play && w.mode!=.Rewinding { break }
		c:=g.Controls{axis=1 if i<45 else -1 if i<94 else 0,jump=i==30,held=i>=30 && i<95}
		observe(w,&g.trip_state.exercise,c)
		assert(w.rec==nil && !w.finished_run)
	}
	assert(w.ticks>0 && w.level.portal.x<0 && g.trip_state.used==used && g.trip_state.rows==rows)
	assert(g.trip_leave(w,&t))
	assert(w.time==age && w.ticks==ticks && w.serial==serial && w.rec==r)
	assert(same_bytes(keep_game,mem.ptr_to_bytes(w)),"The exact live Game data, not a second runner, must come back.")
	assert(same_bytes(keep_rec,mem.ptr_to_bytes(r)) && same_bytes(keep_tape,r.tape.data))
	assert(t==saved_training && same_bytes(keep_bookmark,mem.ptr_to_bytes(t.bookmark)))
	assert(!g.trip_leave(w,&t) && !g.trip_enter(w,&t),"The consumed card may not retrigger.")
	// The oracle is a disposable read-only copy of the exact pre-fork
	// state. Continue the LIVE returned runner with identical real input.
	for i in 0..<48 {
		c:=g.Controls{axis=-1 if i<22 else 0}
		g.step(oracle,c)
		g.training_step(w,&t,c)
		assert(w.hero==oracle.hero && w.level==oracle.level &&
			w.mechanisms==oracle.mechanisms && w.bodies==oracle.bodies &&
			w.history==oracle.history && w.history_at==oracle.history_at &&
			w.camera_look==oracle.camera_look && w.scroll==oracle.scroll &&
			w.time==oracle.time && w.ticks==oracle.ticks && w.unlocked==4)
	}
	assert(w.rec==r && r.tape.n==input_count+48 && !w.finished_run)
	if stage==2 { assert(w.level.tiles[1].travel>0 && w.level.tiles[1].box.x!=ferry_x) }
	assert(same_bytes(keep_tape[:input_count],r.tape.data[:input_count]))
	fmt.printf("PASS same live Campaign room %d: full Game, history, camera, echoes, recorder bytes and 48 continued input ticks; native ferry phase where present\n",stage+1)
}

disarm :: proc(change_room:bool) {
	w:=new(g.Game)
	defer free(w)
	t:g.Training
	g.training_init(&t)
	defer g.training_close(&t)
	g.load_room(w,1)
	g.trip_toggle(w)
	fall_once(w,&t)
	fall_once(w,&t,true)
	if change_room {
		g.load_room(w,2)
		observe(w,&t,{})
		assert(!g.trip_enter(w,&t) && w.stage==2)
		g.trip_toggle(w)
	} else {
		g.trip_toggle(w)
		assert(!g.trip_enter(w,&t) && w.stage==1)
	}
	fmt.printf("PASS invitation cleared on %s\n","room change" if change_room else "explicit opt-out")
}

practice_ignored :: proc() {
	w:=new(g.Game)
	defer free(w)
	t:g.Training
	g.training_init(&t)
	defer g.training_close(&t)
	w.practice=true
	g.load_room(w,1)
	assert(g.trip_toggle(w))
	defer { _=g.trip_toggle(w) }
	assert(g.training_tag(w,&t))
	fall_once(w,&t)
	fall_once(w,&t,true)
	assert(w.serial==2 && g.trip_state.used==0)
	assert(!g.trip_view(w).active && !g.trip_enter(w,&t))
	fmt.println("PASS ordinary Practice produces no coach observation or drill invitation")
}

unsupported :: proc() {
	w:=new(g.Game)
	defer free(w)
	t:g.Training
	g.training_init(&t)
	defer g.training_close(&t)
	assert(g.launch_momentum(w,702,false))
	assert(g.trip_toggle(w))
	defer { _=g.trip_toggle(w) }
	for count in 1..=2 {
		release_x:=f32(359 if count==1 else 215)
		for _ in 0..<360 {
			if w.hero.body.x>=release_x { break }
			observe(w,&t,{axis=1})
			assert(w.mode==.Play && w.serial==count-1)
		}
		assert(w.hero.ground==0 && w.hero.vx>0 && w.hero.body.x>=release_x)
		for _ in 0..<300 {
			observe(w,&t,{})
			if w.mode==.Rewinding { break }
		}
		assert(w.mode==.Rewinding && w.death_kind==.Void && w.serial==count,
			fmt.tprintf("coast attempt %d: %v %v at %v",count,w.mode,w.death_kind,w.hero.body))
		observe(w,&t,{})
	}
	v:=g.trip_view(w)
	assert(v.active && v.kind==.Slick_Coast && !v.can_practice && v.drill==.None)
	assert(!g.trip_enter(w,&t) && !g.trip_practicing(w) && w.momentum_id==702 && w.mode==.Play)
	fmt.println("PASS actual neutral slick coast shows text-only evidence; no substitute drill or mode change")
}

main :: proc() {
	g.ui_settings_state,g.ui_settings_loaded=g.ui_default_settings(),true
	native_valid_jump()
	return_game(1)
	return_game(2)
	practice_ignored()
	unsupported()
	disarm(false)
	disarm(true)
}
