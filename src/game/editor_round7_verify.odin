package game

import "core:fmt"
import "core:strings"

editor_verify_round7 :: proc() {
	plain:=editor_default()
	room:=plain
	start,finish:=ED_COLS*8+5,ED_COLS*8+8
	assert(editor_tide_paint(&room,3,finish,start,0x25))
	zone:=room.tide[3]
	assert(int(zone.first)-1==start && int(zone.last)-1==finish)
	assert(!editor_tide_paint(&room,ED_TIDE_CAP,start,finish,0x25))
	assert(!editor_tide_paint(&room,3,-1,finish,0x25))
	assert(room.tide[3]==zone && editor_checksum(&plain)!=editor_checksum(&room))

	valve_at:=ED_COLS*8+4
	assert(editor_tide_valve(&room,3,valve_at,0))
	assert(editor_check(&room).problem=="")
	lone:=room
	lone.tide[3]={}
	assert(editor_check(&lone).problem!="" && editor_check(&lone).marked[valve_at])
	crossed:=room
	assert(editor_tide_paint(&crossed,1,start,finish,0x24))
	assert(editor_check(&crossed).problem!="")
	fmt.println("PASS L7 #21/#23: bounded clipped grid input, canonical rect, distinct basin IDs, dangling and overlapping links rejected")

	state:=plain
	assert(editor_tide_paint(&state,2,plain.spawn-1,plain.spawn+1,1))
	assert(editor_tide_valve(&state,2,valve_at,2))
	check:=editor_check(&state)
	assert(check.problem=="" && strings.contains(check.caution,"restart") && check.marked[plain.spawn])
	state.cells[plain.spawn]=.Solid
	assert(editor_check(&state).problem!="" && editor_check(&state).marked[plain.spawn])
	checkpoint:=plain
	assert(editor_tide_paint(&checkpoint,7,plain.checkpoint-1,plain.checkpoint+1,1))
	assert(editor_tide_valve(&checkpoint,7,valve_at,2))
	check=editor_check(&checkpoint)
	assert(check.problem=="" && strings.contains(check.caution,"restart") && check.marked[plain.checkpoint] && !check.marked[plain.spawn])
	fmt.println("PASS L7 #24: alternative flooded spawn/checkpoint advisories, real overlapping solid remains hard")

	doc:=editor_serialize(&room,nil)
	defer delete(doc)
	assert(strings.contains(string(doc),`"version":6`))
	parsed:Editor_Room
	proof:Editor_Proof
	assert(editor_deserialize(doc,&parsed,&proof,true) && parsed==room && proof.len==0)
	old_version,_:=strings.replace_all(string(doc),`"version":6`,`"version":5`)
	defer delete(old_version)
	assert(!editor_deserialize(transmute([]byte)old_version,&parsed,&proof,true))
	for variant in ([3][2]string{
		{`"water_valves"`,`"invalid_valves"`},
		{`"water_basins":[`,`"water_basins":[],"water_basins":[`},
		{`"water_basins":[0,`,`"water_basins":[256,`},
	}) {
		bad,allocated:=strings.replace_all(string(doc),variant[0],variant[1])
		defer if allocated { delete(bad) }
		assert(allocated && !editor_deserialize(transmute([]byte)bad,&parsed,&proof,true))
	}
	old:=editor_serialize(&plain,nil)
	defer delete(old)
	assert(strings.contains(string(old),`"version":5`) && !strings.contains(string(old),"water_"))
	for prior in 2..=6 {
		converted,allocated:=strings.replace_all(string(old),fmt.tprintf(`"version":%d`,5),fmt.tprintf(`"version":%d`,prior))
		defer if allocated { delete(converted) }
		assert(editor_deserialize(transmute([]byte)converted,&parsed,&proof,true) && parsed==plain)
	}
	fmt.println("PASS L7 #25: V6 water fields and exact dry V2–V6 compatibility")
	editor_verify_tide_currents(&plain)
	editor_verify_tide_proof(&plain)
}


editor_verify_tide_currents :: proc(base:^Editor_Room) {
	dx,dy:[3][4]f32
	prev_ready:=editor_ready
	editor_ready=false
	defer editor_ready=prev_ready
	for strength in 0..=2 {
		for direction in 0..=3 {
			room:=base^
			tune:=u8(0x20|strength<<2|direction)
			assert(editor_tide_paint(&room,3,ED_COLS*6,ED_COLS*8+8,tune))
			g:=new(Game)
			defer free(g)
			g.editor_room,g.practice=1,true
			assert(editor_room_load(g,&room))
			probe:=g.hero.body
			// Real swim input from rest avoids jump's shared vertical cap,
			// which otherwise masks differences between upward currents.
			for _ in 0..<26 { step(g,{held=true}) }
			assert(g.mode==.Play && g.water.air<WATER_AIR_TICKS)
			dx[strength][direction],dy[strength][direction]=g.hero.body.x-probe.x,g.hero.body.y-probe.y
		}
	}
	assert(dx[0][0]==0 && dx[0][1]==0 && dx[0][2]==0 && dx[0][3]==0)
	assert(dx[2][0]<dx[1][0] && dx[1][0]<0 && 0<dx[1][1] && dx[1][1]<dx[2][1])
	assert(dy[2][2]<dy[1][2] && dy[1][2]<dy[0][2] && dy[0][3]<dy[1][3] && dy[1][3]<dy[2][3])
	fmt.println("PASS L7 #22: native steps measured left/right drift and up/down swim with distinct still/light/strong tuning")
}

editor_verify_tide_proof :: proc(base:^Editor_Room) {
	room:=base^
	assert(editor_tide_paint(&room,1,ED_COLS*7+13,ED_COLS*7+15,0x20))
	assert(editor_tide_paint(&room,6,ED_COLS*8+6,ED_COLS*8+9,0x25))
	assert(editor_tide_valve(&room,6,base.spawn,0))
	check:=editor_check(&room)
	assert(check.problem=="" && check.water.basin_count==2 && check.water.valve_count==1 && check.water.valves[0].basin==1)
	known:=editor_portable_identity(&room,&editor_meta,&editor_certificate)
	old_draft,old_meta,previous_proof,old_status:=editor_draft,editor_meta,editor_certificate,editor_status
	old_ready,old_open,old_stale:=editor_ready,editor_open,editor_proof_stale
	defer {
		editor_draft,editor_meta,editor_certificate,editor_status=old_draft,old_meta,previous_proof,old_status
		editor_ready,editor_open,editor_proof_stale=old_ready,old_open,old_stale
	}
	editor_draft,editor_meta,editor_certificate=room,editor_default_metadata(),{}
	editor_ready,editor_open,editor_proof_stale=true,false,false
	g:=new(Game)
	defer free(g)
	launch_editor_game(g)
	assert(g.editor_room==1 && g.water.depth[0]==64 && g.water.depth[1]==64)
	step(g,{axis=1,action=true})
	assert(g.water.target[0]==64 && g.water.target[1]==0 && g.water.depth[1]<64)
	opened,recorded:=water_event(g,1)
	assert(recorded && opened.kind==.Valve && opened.index==0 && opened.value==1)
	for i:=1; i<700 && g.mode==.Play; i+=1 { step(g,{axis=1}) }
	editor_job_flush()
	assert(g.finished_run && g.rec==nil && editor_has_proof())
	old:=editor_certificate
	assert(editor_replay(&room,old.tape[:old.len],old.checksum))
	before:=editor_draft
	assert(editor_tide_paint(&editor_draft,6,ED_COLS*8+6,ED_COLS*8+9,0x66))
	editor_commit(before)
	assert(editor_proof_stale && !editor_has_proof() && editor_checksum(&editor_draft)!=old.checksum)
	assert(!editor_replay(&editor_draft,old.tape[:old.len],old.checksum))
	assert(editor_portable_identity(&editor_draft,&editor_meta,&editor_certificate).layout!=known.layout)
	assert(editor_tide_valve(&editor_draft,6,base.spawn,1))
	new_checksum:=editor_checksum(&editor_draft)
	assert(new_checksum!=old.checksum && editor_check(&editor_draft).problem=="")
	launch_editor_game(g)
	for i:=0; i<760 && g.mode==.Play; i+=1 { step(g,{axis=1,action=i==0}) }
	editor_job_flush()
	assert(g.finished_run && g.rec==nil && editor_has_proof() && editor_certificate.checksum==new_checksum)
	doc:=editor_serialize(&editor_draft,editor_certificate.tape[:editor_certificate.len])
	defer delete(doc)
	p:Editor_Proof
	parsed:Editor_Room
	assert(editor_deserialize(doc,&parsed,&p,true) && parsed==editor_draft && p.len==editor_certificate.len && p.checksum==new_checksum)
	// ID 6's physical basin was compacted behind ID 1, and no other basin changed.
	assert(g.water.target[0]==64 && g.water.target[1]==32)
	fmt.println("PASS L7 #23/#26: actual valve E only affects its ID, changed tune/float/depth stales exact proof, current live playtest proves and exports V6")
}
