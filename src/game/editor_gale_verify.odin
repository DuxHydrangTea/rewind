package game

import "core:fmt"
import "core:os"
import "core:strings"

editor_verify_gale :: proc() {
	base:=editor_default()
	assert(editor_checksum(&base)==0xf301cf3bf07219f6)
	room:=base
	spot:=ED_COLS*7+2
	assert(editor_device_preset(.Wind,.RIGHT) && editor_device_preset(.Wind,.LEFT_BRACKET))
	editor_place(&room,.Wind,spot,editor_brush_tuning(.Wind))
	weak:=editor_verify_gust(&room)
	assert(editor_device_preset(.Wind,.RIGHT_BRACKET))
	editor_place(&room,.Wind,spot,editor_brush_tuning(.Wind))
	strong:=editor_verify_gust(&room)
	assert(weak>0.45 && weak<0.60 && strong>1.15 && strong<1.30)
	assert(editor_device_preset(.Wind,.LEFT))
	editor_place(&room,.Wind,spot,editor_brush_tuning(.Wind))
	assert(editor_verify_gust(&room)<-1.15)
	assert(editor_device_preset(.Wind,.UP))
	editor_place(&room,.Wind,spot,editor_brush_tuning(.Wind))
	assert(editor_check(&room).devices.winds[0].dir==.Up)
	assert(editor_device_preset(.Wind,.DOWN))
	editor_place(&room,.Wind,spot,editor_brush_tuning(.Wind))
	assert(editor_check(&room).devices.winds[0].dir==.Down)
	fmt.println("PASS L3 #19/#23: Workshop wind presets from keyboard helper; real jump verifies light/strong and left/right; vertical presets typed")

	room=base
	spot=ED_COLS*9+6
	editor_sample_tuning(.Crumble,1)
	assert(editor_device_preset(.Crumble,.LEFT_BRACKET))
	editor_place(&room,.Crumble,spot,editor_brush_tuning(.Crumble))
	crumble:Game
	assert(editor_room_load(&crumble,&room))
	c:=crumble.devices.layout.crumbles[0]
	assert(c.duration==48 && crumble.devices.layout.crumble_count==1)
	target:=crumble.level.tiles[c.tile].box
	for _ in 0..<250 {
		if crumble.hero.body.x>=target.x+16 { break }
		step(&crumble,{axis=1})
	}
	assert(crumble.hero.ground==c.tile && device_crumble_used(&crumble,0))
	for device_tile_live(&crumble,c.tile) { step(&crumble,{}) }
	e,ok:=device_event(&crumble,1)
	assert(ok && e.kind==.Collapse && e.tick==crumble.devices.crumble_started[0]+47)
	assert(editor_device_preset(.Crumble,.RIGHT_BRACKET) && editor_device_preset(.Crumble,.RIGHT_BRACKET))
	editor_place(&room,.Crumble,spot,editor_brush_tuning(.Crumble))
	assert(editor_check(&room).devices.crumbles[0].duration==144)
	fmt.println("PASS L3 #20: painted crumble starts on actual contact and drops at selected tick; alternate timer verified")

	room=base
	for x in 5..=7 {
		assert(editor_device_preset(.Belt,.RIGHT))
		editor_place(&room,.Belt,ED_COLS*9+x,editor_brush_tuning(.Belt))
	}
	belt:=Game{practice=true,editor_room=1}
	assert(editor_room_load(&belt,&room))
	rule:=belt.devices.layout.belts[0]
	assert(belt.devices.layout.belt_count==1 && rule.carry && rule.speed>0)
	target=belt.level.tiles[rule.tile].box
	for _ in 0..<240 {
		if belt.hero.body.x>=target.x+20 { break }
		step(&belt,{axis=1})
	}
	assert(belt.hero.ground==rule.tile)
	step(&belt,{action=true})
	assert(belt.count==1 && belt.mode==.Rewinding && belt.bodies[0].ferry<=-BELT_RIDER_OFFSET)
	finish_rewind(&belt)
	assert(belt.mode==.Play)
	leave_echo(&belt) // Independent ordinary echo to confirm only the marked one moves.
	assert(belt.count==2 && belt.bodies[1].ferry==-1)
	start,still:=belt.bodies[0].box,belt.bodies[1].box
	for _ in 0..<30 { step(&belt,{}) }
	assert(belt.bodies[0].box.x>start.x && belt.bodies[1].box==still)
	for x in 5..=7 {
		assert(editor_device_preset(.Belt,.LEFT))
		editor_place(&room,.Belt,ED_COLS*9+x,editor_brush_tuning(.Belt))
	}
	assert(editor_check(&room).devices.belts[0].speed<0)
	fmt.println("PASS L3 #21: painted directional belt; real E imprint moves marked echo only")

	room=base
	marker:=room.checkpoint
	editor_place(&room,.Crumble,marker+ED_COLS,1)
	bad:=editor_check(&room)
	assert(bad.problem!="" && bad.marked[marker] && bad.marked[marker+ED_COLS])
	room=base
	editor_place(&room,.Belt,room.spawn+ED_COLS,1)
	bad=editor_check(&room)
	assert(bad.problem!="" && bad.marked[room.spawn])
	room=base
	near:=room.spawn+1
	editor_place(&room,.Wind,near,5)
	bad=editor_check(&room)
	assert(bad.problem=="" && bad.caution=="Wind near a restart point. Playtest the first landing." &&
		bad.marked[room.spawn] && bad.marked[near])
	editor_place(&room,.Erase,near)
	bad=editor_check(&room)
	assert(bad.problem=="" && bad.caution=="" && !bad.marked[near] && !bad.marked[room.spawn])
	fmt.println("PASS L3 #22: restart on device flagged precisely; near wind is an advisory and clears when corrected")
	editor_verify_gale_proof()
}
editor_verify_gust :: proc(room:^Editor_Room) -> f32 {
	g:Game
	assert(editor_room_load(&g,room))
	for i in 0..<24 {
		before:=g.hero.body.x
		step(&g,{jump=i==0,held=true})
		if abs(g.hero.body.x-before)>0.1 { return g.hero.body.x-before }
	}
	return 0
}
editor_verify_gale_proof :: proc() {
	room:=editor_default()
	editor_place(&room,.Wind,ED_COLS*7+3,5)
	editor_place(&room,.Wind,ED_COLS*7+4,5)
	editor_place(&room,.Crumble,ED_COLS*9+6,2)
	for x in 12..=13 { editor_place(&room,.Belt,ED_COLS*9+x,1) }
	assert(editor_check(&room).problem=="")
	editor_draft,editor_ready,editor_open=room,true,false
	editor_certificate={}
	editor_proof_stale=false
	g:Game
	launch_editor_game(&g)
	for i in 0..<550 {
		if g.mode!=.Play { break }
		step(&g,{axis=1,jump=i==20,held=true})
	}
	editor_job_flush()
	assert(g.finished_run && editor_has_proof())
	verified:=editor_certificate
	before:=editor_draft
	editor_place(&editor_draft,.Wind,ED_COLS*7+4,1)
	editor_commit(before)
	assert(editor_proof_stale && !editor_has_proof())
	assert(!editor_replay(&editor_draft,verified.tape[:verified.len],verified.checksum))
	editor_change_history(false)
	assert(editor_draft==room && !editor_has_proof())
	editor_ready=false

	data:=editor_serialize(&room,verified.tape[:verified.len])
	assert(data!=nil)
	defer delete(data)
	saved:Editor_Room
	proof:Editor_Proof
	assert(editor_deserialize(data,&saved,&proof,true) && saved==room && proof.len==verified.len)
	invalid:=room
	invalid.device_tune[ED_COLS*7+4]=255
	bad:=editor_serialize(&invalid,nil)
	defer delete(bad)
	assert(!editor_deserialize(bad,&saved,&proof,true))
	stale:=editor_serialize(&room,verified.tape[:1])
	defer delete(stale)
	assert(!editor_deserialize(stale,&saved,&proof,true))
	old,_:=strings.replace_all(string(data),"\"version\":5","\"version\":3")
	defer delete(old)
	assert(!editor_deserialize(transmute([]byte)old,&saved,&proof,true))
	if dir,isolated:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); isolated {
		defer delete(dir)
		share:=editor_share_path(dir)
		defer delete(share)
		assert(editor_export_room(share,"Gale Fixture",&room,verified.tape[:verified.len]))
		assert(!editor_export_room(share,"Gale Fixture",&room,verified.tape[:verified.len]))
		assert(editor_preview_file(share,"Gale Fixture",&saved,&proof) && saved==room && proof.len==verified.len)
		shared:=editor_named_path(share,"Gale Fixture")
		defer delete(shared)
		assert(os.remove(shared)==nil)
	}
	fmt.println("PASS L3 #24-25: V4 strict settings and version guard, old FNV ID preserved, valid exact-input replay/transfer; setting edit and undo invalidate")
}
