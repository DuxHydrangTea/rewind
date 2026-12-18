package main

import "core:fmt"
import "core:os"

// Read-only QA for the synthetic release fixture prepared by lan-1.
verify_legacy_profile :: proc() {
	dir,ok:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
	defer delete(dir)
	assert(ok && dir!="")
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	run_init(r)
	assert(r.unlocked==2 && r.best[0][0].ticks>0 && r.practice_best[0][0].ticks>0)
	assert(r.notes.levels[0][0].best.ticks>0 && r.notes.practice_levels[0][0].best.ticks>0)
	assert(r.best[0][0].ticks==r.notes.levels[0][0].best.ticks)
	assert(r.practice_best[0][0].ticks==r.notes.practice_levels[0][0].best.ticks)
	folder:=editor_catalog_path(dir)
	defer delete(folder)
	legacy:=editor_path(dir)
	defer delete(legacy)
	name:=editor_named_path(folder,"Lan 1 Test Room")
	defer delete(name)
	for path in ([2]string{legacy,name}) {
		room:Editor_Room
		proof:Editor_Proof
		assert(editor_read_file(path,&room,&proof))
		assert(room==editor_default() && proof.len>0)
		assert(editor_replay(&room,proof.tape[:proof.len],proof.checksum))
	}
	fmt.println("PASS L2 #30: lan-1 campaign unlock, distinct past PB/notes and legacy/named Workshop proofs loaded")
}
