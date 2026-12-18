package main

import "core:fmt"
import "core:strings"

editor_round11_fixture :: proc() -> Editor_Room {
	r:=editor_default()
	rail:=&r.cable_rails[0]
	rail.start=u8(ED_COLS*8+4+1)
	rail.main=u8(ED_COLS*8+13+1)
	rail.alt=u8(ED_COLS*8+15+1)
	rail.group=3
	rail.ticks=110
	r.cable_switch[2]=u8(ED_COLS*8+6+1)
	r.cable_echo[2]=u8(ED_COLS*8+1+1)
	return r
}
editor_verify_round11 :: proc() {
	room:=editor_round11_fixture()
	check:=editor_check(&room)
	assert(check.problem=="" && check.cable.group_count==1 && check.cable.rails[0].group==0)
	broken:=room
	broken.cable_rails[0].ticks=481
	assert(editor_check(&broken).problem!="")
	broken=room
	broken.cable_rails[0].start=u8(room.spawn+1)
	assert(editor_check(&broken).problem!="")
	broken=room
	broken.cable_rails[1]={room.cable_rails[0].main,room.cable_rails[0].start,0,0,90}
	assert(editor_check(&broken).problem!="" && strings.contains(editor_check(&broken).problem,"cycle"))
	raw:=editor_serialize(&room,nil)
	defer delete(raw)
	assert(raw!=nil && strings.contains(string(raw),`"version":8`))
	got:Editor_Room
	p:Editor_Proof
	assert(editor_deserialize(raw,&got,&p,true) && got==room)
	for pattern in ([3][2]string{
		{`"version":8`,`"version":7`},
		{`"cable_links"`,`"other_links"`},
		{`"cable_rails":[`,`"cable_rails":[],"cable_rails":[`},
	}) {
		bad,allocated:=strings.replace_all(string(raw),pattern[0],pattern[1])
		defer if allocated { delete(bad) }
		assert(allocated && !editor_deserialize(transmute([]u8)bad,&got,&p,true))
	}
	risk:=room
	assert(editor_beat_put(&risk,.Shutter,int(risk.cable_rails[0].main)-1,0,false,120,0))
	report:=editor_check(&risk)
	assert(report.problem=="" && report.marked[int(risk.cable_rails[0].main)-1] && strings.contains(report.caution,"release"))
	bad_bank:=room
	bad_bank.cells[int(bad_bank.cable_rails[0].main)-1]=.Solid
	assert(editor_check(&bad_bank).problem!="")
	bad_speed:=room
	bad_speed.cable_rails[0].ticks=24
	assert(editor_check(&bad_speed).problem!="")
	without_link:=room
	without_link.cable_switch,without_link.cable_echo={},{}
	assert(editor_check(&without_link).problem!="")
	fmt.println("PASS L11 #18–23: exact cable nodes, strict deterministic directed branches and V8 layout")
	editor_verify_cable_workshop(&room)
}

editor_cable_play_verified :: proc(g:^Game) {
	launch_editor_game(g)
	assert(g.editor_room==1 && g.cable.layout.rail_count==1 && g.rec==nil)
	holder:=g.cable.layout.selectors[0].box
	for _ in 0..<160 {
		x:=g.hero.body.x+PW/2
		if abs(x-holder.x-holder.width/2)<4 { break }
		step(g,{axis=-1})
	}
	step(g,{action=true})
	assert(g.serial==1 && g.count==1 && g.mode==.Rewinding)
	finish_rewind(g)
	assert(g.mode==.Play)
	for _ in 0..<160 {
		if cable_attach_index(g)>=0 { break }
		step(g,{axis=1})
	}
	assert(g.cable.held[0] && !g.cable.manual[0] && cable_attach_index(g)==0)
	step(g,{action=true})
	assert(cable_rider(g) && g.cable.trip.alternate)
	for _ in 0..<34 { step(g,{held=true}) }
	assert(cable_rider(g) && g.cable.trip.progress==34)
	step(g,{jump=true,held=true})
	assert(!cable_rider(g) && g.cable.drift_ticks>0)
	for i:=0; i<700 && g.mode==.Play; i+=1 { step(g,{axis=1,held=i<18}) }
	editor_job_flush()
	assert(g.finished_run && editor_has_proof() && g.serial==1)
	hold,release:=false,false
	for i in 1..=g.cable.event_seq {
		if e,ok:=cable_event(g,i); ok {
			hold=hold || e.kind==.Hold_On
			release=release || e.kind==.Release && e.value==1
		}
	}
	assert(hold && release)
}

editor_verify_cable_workshop :: proc(room:^Editor_Room) {
	old_room,old_meta,old_proof,old_status:=editor_draft,editor_meta,editor_certificate,editor_status
	old_ready,old_open,old_stale:=editor_ready,editor_open,editor_proof_stale
	defer {
		editor_draft,editor_meta,editor_certificate,editor_status=old_room,old_meta,old_proof,old_status
		editor_ready,editor_open,editor_proof_stale=old_ready,old_open,old_stale
	}
	editor_draft,editor_meta,editor_certificate=room^,editor_default_metadata(),{}
	editor_ready,editor_open,editor_proof_stale=true,false,false
	g:=new(Game)
	defer free(g)
	// A genuine E on the manual switch flips only the shared authored
	// branch before the separate echo-held run below.
	editor_open=true
	launch_editor_game(g)
	m:=g.cable.layout.switches[0].box
	for _ in 0..<160 {
		if abs(g.hero.body.x+PW/2-m.x-m.width/2)<4 { break }
		step(g,{axis=1})
	}
	step(g,{action=true})
	assert(g.cable.manual[0] && !g.cable.held[0] && g.serial==0)
	editor_open=false
	editor_cable_play_verified(g)
	old:=editor_certificate
	board:=editor_draft
	assert(editor_replay(&board,old.tape[:old.len],old.checksum))
	speed:=board
	speed.cable_rails[0].ticks+=12
	branch:=board
	branch.cable_rails[0].alt+=1
	assert(!editor_replay(&speed,old.tape[:old.len],old.checksum) && !editor_replay(&branch,old.tape[:old.len],old.checksum))
	editor_draft=branch
	editor_draft.cable_rails[0].ticks=speed.cable_rails[0].ticks
	editor_commit(board)
	assert(editor_proof_stale && !editor_has_proof())
	editor_cable_play_verified(g)
	p:=editor_certificate
	raw:=editor_serialize(&editor_draft,p.tape[:p.len])
	defer delete(raw)
	reopened:Editor_Room
	receipt:Editor_Proof
	assert(editor_deserialize(raw,&reopened,&receipt,true) && reopened==editor_draft && receipt==p)
	pack:Pack_Layout
	pack.count=1
	assert(pack_name_set(&pack.name,&pack.name_len,"Ga Cáp Workshop"))
	assert(pack_name_set(&pack.rooms[0].name,&pack.rooms[0].name_len,"Nhả cáp qua nhánh"))
	pack.rooms[0].board,pack.rooms[0].meta=reopened,editor_meta
	proofs:Editor_Pack_Proofs
	proofs[0]=receipt
	container:=editor_pack_export_bytes(&pack,&proofs)
	defer delete(container)
	newpack:Pack_Layout
	assert(container!=nil && editor_pack_open_layout(container,&newpack) && newpack.rooms[0].board==reopened)
	fmt.println("PASS L11 #20/#21/#23: real manual selector/E echo altered branch, actual jump release V8/Pack proof, speed/branch edits invalidate prior")
}
