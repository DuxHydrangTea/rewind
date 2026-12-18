package main

import "core:fmt"
import "core:encoding/json"
import "core:os"
import "core:strings"

editor_round10_fixture :: proc() -> (room:Editor_Room,meta:Editor_Metadata) {
	room=editor_default()
	editor_place(&room,.Wind,ED_COLS*7+4,5)
	assert(editor_tide_paint(&room,2,ED_COLS*7+11,ED_COLS*7+12,0x25))
	assert(editor_tide_valve(&room,2,ED_COLS*8+11,0))
	assert(editor_beat_put(&room,.Shutter,ED_COLS*8+7,3,false,120,17))
	assert(editor_beat_put(&room,.Phase,ED_COLS*7+8,3,true,120,17))
	assert(editor_beat_put(&room,.Brake,ED_COLS*8+5,3,false,120,17))
	meta=editor_default_metadata()
	meta.rules={1,2,1500,false}
	assert(editor_notes_set(&meta.notes,"Bản nháp: kiểm tra gió, nước, và pha."))
	assert(editor_check(&room).problem=="")
	return
}
editor_verify_round10 :: proc() {
	room,meta:=editor_round10_fixture()
	doc:=editor_draft_encode(&room,&meta)
	defer delete(doc)
	assert(doc!=nil && !strings.contains(string(doc),"replay"))
	received:Editor_Draft_Snapshot
	assert(editor_draft_decode(doc,&received))
	assert(received.room==room && received.meta==meta && received.version==1 && received.room_version==7)
	unplayable:=room
	unplayable.cells[unplayable.spawn]=.Solid
	incomplete:=editor_draft_encode(&unplayable,&meta)
	defer delete(incomplete)
	assert(editor_draft_decode(incomplete,&received))
	assert(editor_check(&received.room).problem!="")
	fmt.println("PASS L10 #18/#21: proof-free versioned draft restores Wind/Water/Rhythm and author notes/rules, including safe unfinished drafts")

	g:=new(Game)
	defer free(g)
	g.practice,g.editor_room=true,1
	assert(editor_room_load(g,&room))
	tape:Editor_Proof
	tape.checksum=editor_checksum(&room)
	prior:=editor_verifying
	editor_verifying=true
	for g.mode==.Play && tape.len<1000 {
		tape.tape[tape.len]=editor_encode({axis=1})
		tape.len+=1
		step(g,{axis=1})
	}
	editor_verifying=prior
	assert(g.finished_run)
	tape.goal_checksum=editor_goal_checksum(&room,meta.rules)
	embedded:=editor_serialize(&room,tape.tape[:tape.len],&meta,tape.goal_checksum)
	defer delete(embedded)
	wrapped,err:=json.marshal(Editor_Draft_Wire{ED_DRAFT_SCOPE,ED_DRAFT_VERSION,string(embedded)})
	defer delete(wrapped)
	assert(err==nil && !editor_draft_decode(wrapped,&received))
	assert(!editor_draft_decode(embedded,&received))
	assert(!editor_draft_decode(doc[:len(doc)-1],&received))
	assert(editor_draft_decode(doc,&received))
	if dir,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set && dir!="" {
		defer delete(dir)
		editor_verify_draft_disk(dir,&room,&meta,&tape)
	}

	old_room,old_meta,old_proof,old_record,old_status:=editor_draft,editor_meta,editor_certificate,editor_recording,editor_status
	old_ready,old_open,old_stale:=editor_ready,editor_open,editor_proof_stale
	old_name,old_local:=editor_current_name,editor_local_draft_name
	defer {
		editor_draft,editor_meta,editor_certificate,editor_recording,editor_status=old_room,old_meta,old_proof,old_record,old_status
		editor_ready,editor_open,editor_proof_stale=old_ready,old_open,old_stale
		editor_current_name,editor_local_draft_name=old_name,old_local
	}
	editor_draft,editor_meta,editor_certificate,editor_recording=room,meta,tape,tape
	editor_name_set(&editor_current_name,"Same Label")
	assert(editor_has_proof())
	draft_name:Editor_Name
	editor_name_set(&draft_name,"Same Label")
	editor_draft_apply_snapshot(&received,draft_name)
	assert(editor_draft==room && editor_meta==meta && editor_current_name.len==0 && editor_local_draft_name==draft_name)
	assert(editor_certificate.len==0 && editor_recording.len==0 && !editor_has_proof() && !editor_has_goal_proof())
	editor_ready,editor_open=true,false
	launch_editor_game(g)
	assert(g.devices.layout.wind_count==1 && g.water.layout.basin_count==1 && g.rhythm.layout.group_count==1)
	for word in tape.tape[:tape.len] { step(g,editor_decode(word)) }
	editor_job_flush()
	assert(g.finished_run && editor_has_goal_proof() && editor_certificate.checksum==tape.checksum)
	fmt.println("PASS L10 #19/#22: validated draft refuses embedded/published receipts, clears aliases, requires actual fresh mixed-device native playtest")
}
editor_verify_draft_disk :: proc(dir:string,room:^Editor_Room,meta:^Editor_Metadata,proof:^Editor_Proof) {
	src,dst:=fmt.aprintf("%s/draft-a",dir),fmt.aprintf("%s/draft-b",dir)
	defer delete(src); defer delete(dst)
	folder:=editor_catalog_path(src)
	defer delete(folder)
	assert(editor_named_save(folder,"Same Label",room,proof.tape[:proof.len],true,meta,proof.goal_checksum))
	path:=editor_named_path(folder,"Same Label")
	defer delete(path)
	before:=editor_read_bytes(path)
	defer delete(before)
	assert(before!=nil)
	meta2:=meta^
	assert(editor_notes_set(&meta2.notes,"Ghi chú B: chỉ đổi bản nháp."))
	assert(editor_draft_write(src,"Same Label",room,meta)==.Saved)
	assert(editor_draft_write(src,"../escape",room,meta)==.Invalid)
	a,b:Editor_Draft_Snapshot
	assert(editor_draft_read(src,"Same Label",&a) && a.room==room^ && a.meta==meta^)
	assert(!editor_draft_read(dst,"Same Label",&b))
	assert(editor_draft_list(src,"same").count==1 && editor_draft_list(dst,"").count==0)
	assert(editor_draft_write(src,"Same Label",room,&meta2,existing=&b)==.Exists)
	assert(a.raw==b.raw && b.meta==meta^)
	wrong:=a.raw
	wrong[0]~=1
	assert(editor_draft_write(src,"Same Label",room,&meta2,&wrong)==.Changed)
	assert(editor_draft_write(src,"Same Label",room,&meta2,&b.raw)==.Saved)
	assert(editor_draft_read(src,"Same Label",&b) && b.raw!=a.raw && b.meta==meta2)
	after:=editor_read_bytes(path)
	defer delete(after)
	assert(after!=nil && editor_digest(after)==editor_digest(before))
	parsed:Editor_Room
	p:Editor_Proof
	assert(editor_read_file(path,&parsed,&p,true) && p.goal_checksum==proof.goal_checksum)
	fmt.println("PASS L10 #20/#23: same-name published replay stays byte-identical; replace draft requires exact confirmation, other profile sees no drafts")
}
