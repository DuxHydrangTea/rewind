package game

import "core:fmt"
import "core:strings"
import rl "vendor:raylib"

editor_verify_round9 :: proc() {
	dry:=editor_default()
	room:=dry
	shutter:=ED_COLS*8+6
	platform:=ED_COLS*7+8
	brake:=ED_COLS*8+4
	assert(editor_beat_put(&room,.Shutter,shutter,3,false,120,17))
	assert(editor_beat_put(&room,.Phase,platform,3,true,120,17))
	assert(editor_beat_put(&room,.Brake,brake,3,false,120,17))
	assert(editor_check(&room).problem=="")
	assert(editor_checksum(&dry)!=editor_checksum(&room))
	broken:=room
	broken.beat_groups[3]={}
	assert(editor_check(&broken).problem!="")
	assert(!editor_beat_put(&room,.Brake,ED_SIZE,3,false,120,17))
	assert(!editor_beat_put(&room,.Shutter,shutter,3,false,25,0))
	assert(!editor_beat_put(&room,.Brake,brake,0,false,120,120))
	blocked:=room
	assert(editor_beat_put(&blocked,.Shutter,dry.checkpoint,3,true,120,0))
	report:=editor_check(&blocked)
	assert(report.problem=="" && strings.contains(report.caution,"phase") && report.marked[dry.checkpoint])
	bad_spawn:=blocked
	bad_spawn.cells[dry.spawn]=.Solid
	assert(editor_check(&bad_spawn).problem!="")
	doc:=editor_serialize(&room,nil)
	defer delete(doc)
	assert(doc!=nil && strings.contains(string(doc),`"version":7`))
	d:Editor_Room
	p:Editor_Proof
	assert(editor_deserialize(doc,&d,&p,true) && d==room)
	bad,allocated:=strings.replace_all(string(doc),`"version":7`,`"version":6`)
	defer if allocated { delete(bad) }
	assert(allocated && !editor_deserialize(transmute([]u8)bad,&d,&p,true))
	for pattern in ([3][2]string{
		{`"rhythm_parts"`,`"untrusted_parts"`},
		{`"rhythm_groups":[`,`"rhythm_groups":[],"rhythm_groups":[`},
		{`"rhythm_groups":[0,`,`"rhythm_groups":[1201,`},
	}) {
		malformed,changed:=strings.replace_all(string(doc),pattern[0],pattern[1])
		defer if changed { delete(malformed) }
		assert(changed && !editor_deserialize(transmute([]u8)malformed,&d,&p,true))
	}
	mixed:=room
	assert(editor_tide_paint(&mixed,2,ED_COLS*5+7,ED_COLS*5+10,0x25))
	water:=dry
	water.tide=mixed.tide
	for r,i in ([3]Editor_Room{dry,water,mixed}) {
		source:=r
		data:=editor_serialize(&source,nil)
		defer delete(data)
		assert(data!=nil && strings.contains(string(data),fmt.tprintf(`"version":%d`,5+i)))
		assert(editor_deserialize(data,&d,&p,true) && d==r)
	}
	fmt.println("PASS L9 #18/#19/#21–23: valid devices, exact bounded cadence, restart advisory, dry V5/water V6 and mixed V7 schema")
	editor_verify_beat_runtime(&room)
	editor_verify_beat_reproof(&room)
}

editor_verify_beat_runtime :: proc(room:^Editor_Room) {
	r:=room^
	assert(editor_beat_put(&r,.Phase,ED_COLS*6+13,1,false,48,0))
	g:=new(Game)
	defer free(g)
	prior:=editor_verifying
	editor_verifying=true
	defer editor_verifying=prior
	g.practice,g.editor_room=true,1
	assert(editor_room_load(g,&r) && g.rhythm.layout.group_count==2)
	assert(g.rhythm.layout.brakes[0].group==1 && g.rhythm.layout.shutters[0].group==1)
	assert(g.rhythm.layout.platforms[0].group==1 && g.rhythm.layout.platforms[1].group==0)
	for _ in 0..<150 {
		phase:=rhythm_phase(g,1)
		assert(g.rhythm.shutter_live[0]==rhythm_window(phase,120,0,60))
		assert(g.rhythm.platform_live[0]==rhythm_window(phase,120,60,60))
		step(g,{})
	}
	center:=editor_x(int(r.brakes[0].cell)-1)
	for _ in 0..<120 {
		if abs(g.hero.body.x+PW/2-center)<5 { break }
		step(g,{axis=1})
	}
	assert(abs(g.hero.body.x+PW/2-center)<5)
	step(g,{action=true})
	assert(g.mode==.Rewinding && g.serial==1 && g.count==1)
	finish_rewind(g)
	assert(g.mode==.Play)
	step(g,{})
	phase:=rhythm_phase(g,1)
	other:=rhythm_phase(g,0)
	for _ in 0..<16 { step(g,{}) }
	assert(g.rhythm.braked[1] && !g.rhythm.braked[0])
	assert(rhythm_phase(g,1)==phase && rhythm_phase(g,0)==(other+16)%48)
	fmt.println("PASS L9 #18–21: native shutter/foothold alternating at exact tick boundaries, E echo brakes its linked group only")
}
editor_verify_beat_play :: proc(g:^Game) {
	launch_editor_game(g)
	for i:=0; i<950 && g.mode==.Play; i+=1 { step(g,{axis=1}) }
	editor_job_flush()
}
editor_verify_beat_reproof :: proc(room:^Editor_Room) {
	old_draft,old_meta,old_proof,old_status:=editor_draft,editor_meta,editor_certificate,editor_status
	old_ready,old_open,old_stale:=editor_ready,editor_open,editor_proof_stale
	defer {
		editor_draft,editor_meta,editor_certificate,editor_status=old_draft,old_meta,old_proof,old_status
		editor_ready,editor_open,editor_proof_stale=old_ready,old_open,old_stale
	}
	editor_draft,editor_meta,editor_certificate=room^,editor_default_metadata(),{}
	editor_ready,editor_open,editor_proof_stale=true,false,false
	g:=new(Game)
	defer free(g)
	editor_verify_beat_play(g)
	assert(g.finished_run && g.rec==nil && editor_has_proof())
	prior:=editor_certificate
	old_id:=editor_portable_identity(&editor_draft,&editor_meta,&prior)
	editor_beat_select_group(3)
	assert(editor_beat_preset(.Shutter,rl.KeyboardKey.UP))
	assert(editor_draft.beat_groups[3].offset==room.beat_groups[3].offset+1)
	assert(editor_proof_stale && !editor_has_proof())
	editor_change_history(false)
	assert(editor_draft==room^)
	// Another arrow edit starts from the restored clock, not a stale knob.
	assert(editor_beat_preset(.Shutter,rl.KeyboardKey.UP))
	assert(editor_draft.beat_groups[3].offset==room.beat_groups[3].offset+1)
	assert(!editor_replay(&editor_draft,prior.tape[:prior.len],prior.checksum))
	assert(editor_portable_identity(&editor_draft,&editor_meta,&prior).layout!=old_id.layout)
	editor_verify_beat_play(g)
	assert(g.finished_run && editor_has_proof() && editor_certificate.checksum!=prior.checksum)
	doc:=editor_serialize(&editor_draft,editor_certificate.tape[:editor_certificate.len])
	defer delete(doc)
	parsed:Editor_Room
	p:Editor_Proof
	assert(editor_deserialize(doc,&parsed,&p,true) && parsed==editor_draft && p==editor_certificate)
	pack:Pack_Layout
	pack.count=1
	assert(pack_name_set(&pack.name,&pack.name_len,"Nhịp Workshop") &&
	       pack_name_set(&pack.rooms[0].name,&pack.rooms[0].name_len,"Phòng pha"))
	pack.rooms[0].board,pack.rooms[0].meta=parsed,editor_meta
	proofs:Editor_Pack_Proofs
	proofs[0]=p
	bundle:=editor_pack_export_bytes(&pack,&proofs)
	defer delete(bundle)
	reopened:Pack_Layout
	assert(bundle!=nil && editor_pack_open_layout(bundle,&reopened) && reopened.rooms[0].board==parsed)
	fmt.println("PASS L9 #23: one-tick phase edit retires only old exact receipt; fresh live route replays from V7 JSON")
}
