package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:unicode/utf8"

editor_verify_round4 :: proc() {
	note:Editor_Notes
	message:="Ghi chú: thử vượt phà.\nÉn nhanh 🧭"
	assert(editor_notes_set(&note,message))
	assert(editor_notes_text(&note)==message)
	editor_notes_back(&note)
	assert(utf8.valid_string(editor_notes_text(&note)) && editor_notes_text(&note)=="Ghi chú: thử vượt phà.\nÉn nhanh ")
	assert(!editor_notes_set(&note,"invalid\u202e"))
	assert(!editor_notes_set(&note,"invalid\u0000"))
	assert(!editor_notes_set(&note,"\xff"))
	wide:Editor_Notes
	for _ in 0..<ED_NOTE_CAP/4 { assert(editor_notes_add(&wide,'🧭')) }
	assert(wide.len==ED_NOTE_CAP && !editor_notes_add(&wide,'a') && utf8.valid_string(editor_notes_text(&wide)))
	for _ in 0..<ED_NOTE_CAP/4 { editor_notes_back(&wide) }
	assert(wide.len==0)
	fmt.println("PASS L4 #17: bounded typed UTF-8, rune deletion, malformed/control text rejected atomically")

	room:=editor_default()
	meta:=editor_default_metadata()
	assert(editor_notes_set(&meta.notes,message))
	meta.rules={0,1,1200,false}
	tag_room:=room
	editor_place(&tag_room,.Wind,ED_COLS*7+4,5)
	editor_place(&tag_room,.Ferry,ED_COLS*7+7)
	editor_place(&tag_room,.Belt,ED_COLS*9+14,1)
	shelf:=Editor_List{count=2}
	editor_name_set(&shelf.names[0],"Bridge lesson")
	editor_name_set(&shelf.names[1],"Plain course")
	shelf.tags[0]=editor_room_tags(&tag_room,meta)
	shelf.tags[1]=editor_room_tags(&room,editor_default_metadata())
	assert(.Wind in shelf.tags[0] && .Ferry in shelf.tags[0] && .Belt in shelf.tags[0] && .Challenge in shelf.tags[0])
	assert(editor_catalog_filter(&shelf,"BRIDGE gio").count==1 && editor_catalog_filter(&shelf,"Challenge ferry").count==1)
	assert(editor_catalog_filter(&shelf,"crumble").count==0)
	fmt.println("PASS L4 #18: derived mechanism tags and multi-term ASCII alias search, no claims inferred from tags")

	tape:[600]u8
	g:Game
	g.practice,g.editor_room=true,1
	assert(editor_room_load(&g,&room))
	n:=0
	for n<len(tape) && g.mode==.Play {
		c:=Controls{axis=1,jump=n==40,held=true}
		tape[n]=editor_encode(c)
		n+=1
		step(&g,c)
	}
	assert(g.finished_run && n>0)
	h:=editor_checksum(&room)
	miss:=meta
	miss.rules={0,0,n,false}
	ok:=meta
	ok.rules={0,1,n,false}
	after:Challenge_Outcome
	assert(editor_replay(&room,tape[:n],h,&miss.rules,&after))
	assert(after.reached && !after.passed && after.echo_ok && !after.jump_ok && after.time_ok && after.jumps==1)
	assert(editor_replay(&room,tape[:n],h,&ok.rules,&after))
	assert(after.reached && after.passed && after.jumps==1 && after.echoes==0 && after.ticks==n)
	good_goal:=editor_goal_checksum(&room,ok.rules)
	bad_goal:=editor_goal_checksum(&room,miss.rules)
	assert(good_goal!=0 && bad_goal!=good_goal)
	too_fast:=ok.rules
	too_fast.max_ticks=2
	assert(editor_goal_caution(&room,too_fast)=="Tick cap is below a straight floor run; shortcuts or carriers may help.")
	assert(editor_goal_caution(&room,ok.rules)=="")
	assert(editor_goal_caution(&tag_room,ok.rules)!="")
	fmt.println("PASS L4 #19-21: real takeoff counted; zero-jump goal misses but portal succeeds; exact 1-jump/tick goal passes; warnings advisory")

	ordinary:=editor_serialize(&room,tape[:n],&miss)
	defer delete(ordinary)
	attested:=editor_serialize(&room,tape[:n],&ok,good_goal)
	defer delete(attested)
	fake:=editor_serialize(&room,tape[:n],&miss,bad_goal)
	defer delete(fake)
	saved:Editor_Room
	receipt:Editor_Proof
	decoded:Editor_Metadata
	assert(editor_deserialize(ordinary,&saved,&receipt,true,&decoded))
	assert(saved==room && decoded==miss && receipt.len==n && receipt.goal_checksum==0)
	assert(editor_deserialize(attested,&saved,&receipt,true,&decoded))
	assert(decoded==ok && receipt.goal_checksum==good_goal && receipt.len==n)
	assert(!editor_deserialize(fake,&saved,&receipt,true,&decoded))
	assert(decoded==ok && receipt.goal_checksum==good_goal)
	assert(editor_deserialize(fake,&saved,&receipt,false,&decoded))
	assert(decoded==miss && receipt.len==n && receipt.goal_checksum==0)
	bad_number,_:=strings.replace_all(string(attested),`"goal_echoes":0`,`"goal_echoes":99999999`)
	defer delete(bad_number)
	assert(bad_number!=string(attested) && !editor_deserialize(transmute([]byte)bad_number,&saved,&receipt,true,&decoded))

	// Legacy file: actual V4 layout/checksum and inputs, no claim/metadata.
	legacy:=editor_serialize(&room,tape[:n])
	defer delete(legacy)
	legacy_v4,_:=strings.replace_all(string(legacy),`"version":5`,`"version":4`)
	defer delete(legacy_v4)
	assert(editor_deserialize(transmute([]byte)legacy_v4,&saved,&receipt,true,&decoded))
	assert(receipt.len==n && receipt.checksum==h && receipt.goal_checksum==0 && decoded.rules==CHALLENGE_OPEN)

	editor_draft,editor_meta,editor_ready,editor_open=room,miss,true,false
	editor_proof_stale=false
	for run in ([2]Editor_Metadata{miss,ok}) {
		editor_meta=run
		launch_editor_game(&g)
		assert(g.challenge.id==CHALLENGE_WORKSHOP && g.rec==nil)
		for word in tape[:n] { step(&g,editor_decode(word)) }
		editor_job_flush()
		assert(g.finished_run && editor_has_proof())
		assert(editor_has_goal_proof()==(run==ok))
	}
	mutated_text:=ok
	assert(editor_notes_set(&mutated_text.notes,"Đổi ghi chú, không đổi luật"))
	assert(editor_apply_metadata(mutated_text) && editor_has_goal_proof())
	assert(editor_apply_metadata(miss) && editor_has_proof() && !editor_has_goal_proof())
	assert(editor_apply_metadata(ok) && editor_has_proof() && !editor_has_goal_proof())
	editor_meta=editor_default_metadata()
	editor_ready=false
	if dir,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set {
		defer delete(dir)
		share:=editor_share_path(dir)
		defer delete(share)
		assert(editor_export_room(share,"Goal fixture",&room,tape[:n],&ok,good_goal))
		original:=editor_draft
		assert(editor_preview_file(share,"Goal fixture",&saved,&receipt,&decoded))
		assert(decoded==ok && receipt.goal_checksum==good_goal && editor_draft==original)
		// Library metadata inspection cannot grant a verified badge.
		path:=editor_named_path(share,"Goal fixture")
		defer delete(path)
		assert(editor_read_file(path,&saved,&receipt,metadata=&decoded,verify_replay=false))
		assert(.Challenge in editor_room_tags(&saved,decoded) && receipt.len==0 && receipt.goal_checksum==0)
		assert(os.remove(path)==nil)
	}
	fmt.println("PASS L4 #20/#22: distinct goal attestation; forged import rejected; legacy stays finish-only; live caps, preview, metadata-only shelf and exact export pass")
}
