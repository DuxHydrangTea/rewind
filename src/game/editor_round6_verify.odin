package game

import "core:fmt"
import "core:os"
import "core:strings"

editor_verify_round6 :: proc() {
	room:=editor_default()
	g:Game
	g.editor_room,g.practice=1,true
	assert(editor_room_load(&g,&room))
	proof:Editor_Proof
	proof.checksum=editor_checksum(&room)
	for g.mode==.Play && !g.finished_run {
		ctrl:=Controls{axis=1}
		proof.tape[proof.len]=editor_encode(ctrl)
		proof.len+=1
		step(&g,ctrl)
		assert(proof.len<1000)
	}
	assert(g.finished_run && proof.len>0)
	meta:=editor_default_metadata()
	meta.rules.max_ticks=proof.len
	assert(editor_notes_set(&meta.notes,"Bước qua cổng trước khi đồng hồ hết."))
	if dir,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set && dir!="" {
		defer delete(dir)
		editor_verify_round6_files(dir,&room,&meta,&proof)
	}
}
editor_verify_round6_files :: proc(dir:string,room:^Editor_Room,meta:^Editor_Metadata,proof:^Editor_Proof) {
	share:=editor_share_path(dir)
	defer delete(share)
	path:=editor_named_path(share,"Room only fixture")
	defer delete(path)
	assert(editor_proof_export_reason(room,proof,false)=="")
	assert(editor_proof_export_reason(room,proof,true)!="")
	// New names chosen in the UI must omit even a true, passing receipt
	// unless the author deliberately turns on replay attachment.
	assert(editor_write_export(share,"Room only fixture",room,meta,nil))
	decoded:Editor_Room
	got:Editor_Proof
	author:Editor_Metadata
	assert(editor_read_file(path,&decoded,&got,true,&author))
	assert(decoded==room^ && author==meta^ && got.len==0 && got.goal_checksum==0)
	assert(os.remove(path)==nil)

	with_note:=meta^
	assert(editor_notes_set(&with_note.notes,"Một ghi chú khác, cùng cấu trúc."))
	plain:=Editor_Proof{}
	generic:=editor_portable_identity(room,meta,&plain)
	edited:=editor_portable_identity(room,&with_note,&plain)
	with_proof:=editor_portable_identity(room,meta,proof)
	assert(generic.layout==edited.layout && generic.document!=edited.document)
	assert(with_proof.layout==generic.layout && with_proof.document!=generic.document)
	assert(editor_portable_identity(room,meta,&plain)==generic)
	fmt.println("PASS L6 #15/#19: default omits proof and canonical SHA-256 differentiates independent notes/proof on same layout")

	assert(strings.contains(editor_proof_export_reason(room,proof,true),"stale"))

	src:=fmt.aprintf("%s/l6-source",dir)
	dst:=fmt.aprintf("%s/l6-target",dir)
	defer delete(src)
	defer delete(dst)
	assert(os.mkdir_all(src)==nil && os.mkdir_all(dst)==nil)
	source:=editor_catalog_path(src)
	dest:=editor_catalog_path(dst)
	defer delete(source)
	defer delete(dest)
	assert(editor_named_save(source,"Alpha",room,proof.tape[:proof.len],true,meta))
	assert(editor_named_save(source,"Duplicate alias",room,proof.tape[:proof.len],true,meta))
	assert(editor_named_save(source,"Notes variant",room,nil,true,&with_note))
	assert(editor_named_save(source,"Unselected",room,nil,true))
	assert(editor_named_save(dest,"Alpha",room,nil,true,&with_note))
	// A malformed collision is still occupied and cannot be overwritten.
	occupied:=editor_named_path(dest,"Alpha copy 2")
	defer delete(occupied)
	assert(os.write_entire_file(occupied,transmute([]byte)string("not JSON"))==nil)

	o:Editor_Transfer_Options
	o.count=3
	editor_name_set(&o.names[0],"Alpha")
	editor_name_set(&o.names[1],"Duplicate alias")
	editor_name_set(&o.names[2],"Notes variant")
	plan:Editor_Transfer_Plan
	bad_plan:Editor_Transfer_Plan
	assert(!editor_transfer_prepare(src,src,&o,&bad_plan))
	alpha:=editor_named_path(source,"Alpha")
	defer delete(alpha)
	old:=editor_read_bytes(alpha)
	defer delete(old)
	assert(old!=nil)
	before:=editor_digest(old)
	assert(editor_transfer_prepare(src,dst,&o,&plan))
	assert(plan.count==3 && plan.entries[0].action==.Copy && plan.entries[0].same_layout)
	assert(editor_name_text(&plan.entries[0].target)=="Alpha copy 3" && plan.entries[0].receipt==.Omitted)
	assert(plan.entries[1].action==.Duplicate && plan.entries[2].action==.Duplicate)
	assert(editor_catalog_list(dest).count==2)
	assert(editor_write_file(source,alpha,room,proof.tape[:proof.len],metadata=&with_note))
	stats:Editor_Transfer_Stats
	assert(!editor_transfer_apply(src,dst,&o,plan.token,&stats) && editor_catalog_list(dest).count==2)
	assert(os.write_entire_file(alpha,old)==nil)
	assert(editor_transfer_apply(src,dst,&o,plan.token,&stats))
	assert(stats.copied==1 && stats.duplicates==2)
	copy_file:=editor_named_path(dest,"Alpha copy 3")
	defer delete(copy_file)
	assert(editor_read_file(copy_file,&decoded,&got,true,&author))
	assert(decoded==room^ && author==meta^ && got.len==0 && .Challenge in editor_room_tags(&decoded,author))
	unselected:=editor_named_path(dest,"Unselected")
	defer delete(unselected)
	assert(!editor_read_file(unselected,&decoded,&got))
	after:=editor_read_bytes(alpha)
	defer delete(after)
	assert(after!=nil && editor_digest(after)==before)
	fmt.println("PASS L6 #17–19: selected read-only preview, changed-plan rejection, deterministic copy 3, exact duplicate skip, metadata variant and source preserved")

	legacy_path:=editor_path(src)
	defer delete(legacy_path)
	legacy:=editor_serialize(room,proof.tape[:proof.len])
	defer delete(legacy)
	legacy_v4,_:=strings.replace_all(string(legacy),`"version":5`,`"version":4`)
	defer delete(legacy_v4)
	assert(legacy_v4!=string(legacy))
	assert(os.write_entire_file(legacy_path,transmute([]byte)legacy_v4)==nil)
	goal:=editor_goal_checksum(room,meta.rules)
	assert(editor_named_save(source,"Challenge attested",room,proof.tape[:proof.len],true,meta,goal))
	assert(editor_named_save(source,"Broken tape",room,proof.tape[:proof.len-1],true,meta))
	o={}
	o.include_replay,o.legacy,o.count=true,true,3
	editor_name_set(&o.names[0],"Alpha")
	editor_name_set(&o.names[1],"Broken tape")
	editor_name_set(&o.names[2],"Challenge attested")
	assert(editor_transfer_prepare(src,dst,&o,&plan))
	assert(plan.count==4 && plan.entries[0].receipt==.Portal && plan.entries[1].receipt==.Unverified)
	assert(plan.entries[2].receipt==.Goal && plan.entries[3].receipt==.Portal)
	assert(editor_transfer_apply(src,dst,&o,plan.token,&stats))
	assert(stats.copied==3 && stats.duplicates==1) // Broken tape degrades to the existing room-only copy.
	copy_legacy:=editor_named_path(dest,"Legacy room")
	defer delete(copy_legacy)
	assert(editor_read_file(copy_legacy,&decoded,&got,true,&author))
	assert(decoded==room^ && got.len==proof.len && got.goal_checksum==0 && author.rules==CHALLENGE_OPEN)
	copy_portal:=editor_named_path(dest,"Alpha copy 4")
	defer delete(copy_portal)
	assert(editor_read_file(copy_portal,&decoded,&got,true,&author))
	assert(decoded==room^ && author==meta^ && got.len==proof.len && got.goal_checksum==0)
	copy_goal:=editor_named_path(dest,"Challenge attested")
	defer delete(copy_goal)
	assert(editor_read_file(copy_goal,&decoded,&got,true,&author))
	assert(decoded==room^ && author==meta^ && got.len==proof.len && got.goal_checksum==goal)
	fmt.println("PASS L6 #16/#20: exact opt-in replay verified, stale stripped, legacy V4 and finish-only never become goal proof, annotations preserved")
}
