package main

import "core:fmt"
import "core:os"

editor_verify_round12 :: proc() {
	if base,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set && base!="" {
		defer delete(base)
		src,dst:=fmt.aprintf("%s/l12-legacy",base),fmt.aprintf("%s/l12-destination",base)
		defer delete(src); defer delete(dst)
		assert(os.mkdir_all(src)==nil && os.mkdir_all(dst)==nil)
		room,meta:=editor_round10_fixture()
		room.cable_rails=editor_round11_fixture().cable_rails
		room.cable_switch=editor_round11_fixture().cable_switch
		room.cable_echo=editor_round11_fixture().cable_echo
		assert(editor_draft_write(src,"Same", &room,&meta)==.Saved)
		room_folder:=editor_catalog_path(src)
		defer delete(room_folder)
		assert(editor_named_save(room_folder,"Room only",&room,nil,true,&meta))
		changed:=meta
		assert(editor_notes_set(&changed.notes,"Ghi chú khác, phải giữ hai bản."))
		assert(editor_draft_write(dst,"Same",&room,&changed)==.Saved)
		o:=Editor_Transfer_Options{drafts=true,count=3}
		editor_name_set(&o.names[0],"Same")
		editor_name_set(&o.names[1],"Room only")
		editor_name_set(&o.names[2],"Unknown")
		plan:Editor_Transfer_Plan
		assert(editor_transfer_prepare(src,dst,&o,&plan))
		assert(plan.count==3 && plan.entries[0].reason==.Missing && plan.entries[2].reason==.Missing)
		assert(plan.entries[1].action==.Copy && plan.entries[1].renamed && plan.entries[1].source_version==8)
		assert(editor_name_text(&plan.entries[1].target)=="Same copy 2")
		stats:Editor_Transfer_Stats
		assert(editor_transfer_apply(src,dst,&o,plan.token,&stats))
		assert(stats.copied==1 && stats.renamed==1 && stats.skipped==2 && stats.unsupported==0)
		cloned:Editor_Draft_Snapshot
		assert(editor_draft_read(dst,"Same copy 2",&cloned) && cloned.room==room && cloned.meta==meta)
		assert(editor_draft_read(dst,"Same",&cloned) && cloned.meta==changed)
		assert(editor_transfer_prepare(src,dst,&o,&plan))
		assert(plan.entries[1].action==.Duplicate)
		assert(editor_transfer_stats(&plan).duplicates==1)
		o.include_replay=true
		assert(!editor_transfer_prepare(src,dst,&o,&plan))
		editor_verify_migrated_receipts(room_folder)
		fmt.println("PASS L12 #18–23: selected draft scope only, no evidence, exact metadata and deterministic report")
	}
}

editor_verify_migrated_receipts :: proc(folder:string) {
	room:=editor_default()
	meta:=editor_default_metadata()
	meta.rules={0,0,1250,false}
	g:=new(Game)
	defer free(g)
	g.practice,g.editor_room=true,1
	assert(editor_room_load(g,&room))
	tape:[900]u8
	n:=0
	prior:=editor_verifying
	editor_verifying=true
	for g.mode==.Play && n<len(tape) {
		tape[n]=editor_encode({axis=1})
		n+=1
		step(g,{axis=1})
	}
	editor_verifying=prior
	assert(g.finished_run && n>1)
	goal:=editor_goal_checksum(&room,meta.rules)
	assert(editor_named_save(folder,"Opted portal",&room,tape[:n],true,&meta))
	assert(editor_named_save(folder,"Claim not proof",&room,tape[:n-1],true,&meta,goal))
	good,bad:=editor_named_path(folder,"Opted portal"),editor_named_path(folder,"Claim not proof")
	defer delete(good); defer delete(bad)
	pretend:=editor_transfer_load(bad,false,false,false)
	assert(pretend.reason==.None && pretend.claim==.Goal && pretend.receipt==.Omitted && pretend.proof.len==0)
	inspected:=editor_transfer_load(bad,false,true,false)
	assert(inspected.reason==.None && inspected.claim==.Goal && inspected.receipt==.Unverified && inspected.proof.len==0)
	genuine:=editor_transfer_load(good,false,true,false)
	assert(genuine.reason==.None && genuine.claim==.Portal && genuine.receipt==.Portal)
	assert(genuine.proof.len==n && genuine.proof.goal_checksum==0)
}
