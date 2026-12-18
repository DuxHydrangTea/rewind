package main

import "core:fmt"

verify_suspend_core :: proc() {
	src,got:=new(Game),new(Game)
	defer free(src)
	defer free(got)
	rec,resumed:=new(Run_Recorder),new(Run_Recorder)
	defer free(rec)
	defer free(resumed)
	defer run_close(rec)
	defer run_close(resumed)
	src.rec,src.difficulty,src.time=rec,.Hard,1.375
	load_room(src,2)
	for _ in 0..<839 {
		if src.mode==.Rewinding { finish_rewind(src) }
		assert(src.mode==.Play)
		step(src,Controls{})
	}
	pose:=src.hero
	assert(src.history_count==PAST_CAP && src.level.tiles[1].box.x!=312)
	src.mode=.Pause
	file:=suspend_build(src)
	defer delete(file)
	assert(len(file)>0)
	meta:Suspend_Meta
	assert(suspend_open_packet(file,.Hard,&meta)==.Ready)
	assert(meta.stage==2 && meta.lives==3 && meta.ticks==839 && meta.start==1.375)
	assert(suspend_open_packet(file,.Assist,nil)==.Mismatch)
	assert(suspend_open_packet(file[:len(file)-1],.Hard,nil)==.Corrupt)
	file[len(file)-1]~=1
	assert(suspend_open_packet(file,.Hard,nil)==.Corrupt)
	file[len(file)-1]~=1
	got.difficulty,got.unlocked=.Hard,2
	assert(suspend_restore(file,got,resumed))
	assert(got.mode==.Play && got.hero==pose && got.rec==resumed)
	assert(got.history==src.history && got.history_at==src.history_at && got.history_count==src.history_count)
	assert(got.time==src.time && got.level==src.level && resumed.tape.n==rec.tape.n)
	for i in 0..<rec.tape.n { assert(rec.tape.data[i]==resumed.tape.data[i]) }
	src.mode=.Play
	for _ in 0..<200 { step(src,{axis=1}); step(got,{axis=1}) }
	assert(src.hero==got.hero && src.bodies==got.bodies && src.history==got.history && src.mode==got.mode)
	assert(src.serial>0 && src.lives<life_limit(.Hard))
	// Save between the launch and landing, while velocity/coyote and the
	// just-recorded takeoff samples matter on the first resumed frame.
	src^=Game{rec=rec}
	load_room(src,0)
	step(src,{jump=true,held=true})
	for _ in 0..<21 { step(src,{axis=1,held=true}) }
	assert(src.hero.ground==GROUND_AIR && src.hero.vy<0)
	src.mode=.Pause
	air:=suspend_build(src)
	defer delete(air)
	got.difficulty,got.unlocked=.Standard,0
	assert(suspend_restore(air,got,resumed))
	assert(got.hero==src.hero && got.history==src.history && got.time==src.time)
	src.mode=.Play
	for _ in 0..<74 { step(src,{}); step(got,{}) }
	assert(src.mode==.Play && src.hero.ground==0 && got.hero==src.hero && got.history==src.history)
	for sandbox in 0..<8 {
		src^=Game{rec=rec}
		load_room(src,0)
		step(src,{})
		src.mode=.Pause
		switch sandbox {
		case 0: src.practice=true
		case 1: src.editor_room=1
		case 2: src.wind_id=1
		case 3: src.remix_id=1
		case 4: src.challenge.id=201
		case 5: src.finished_run=true
		case 6: src.checkpoint_drill=true
		case 7: src.mode=.Review
		}
		assert(suspend_build(src)==nil)
	}
	fmt.println("PASS suspend: typed fixture phase, ring, midair pose and landing, replay continuity, scope, refused truncation/mutation")
}
