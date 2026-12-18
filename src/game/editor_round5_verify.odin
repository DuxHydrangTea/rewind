package game

import "core:fmt"
import "core:mem"
import "core:os"
import "core:time"

editor_verify_round5 :: proc() {
	room:=editor_default()
	editor_draft,editor_ready,editor_open=room,true,true
	editor_validate_draft()
	editor_drag_cell,editor_stroke_saved=-1,false
	// Disconnected pillars can overflow the authoritative tile limit. No
	// expensive search or misleading green-checked label during the stroke.
	for x in 0..<10 {
		editor_drag_cell=-1
		editor_stroke(2*x,.Solid)
	}
	assert(editor_validation_pending && editor_validation.problem=="")
	assert(editor_undo.count==1)
	editor_finish_stroke()
	assert(!editor_validation_pending && editor_validation.problem=="Too many blocks: join horizontal cells.")
	editor_change_history(false)
	assert(editor_draft==room && editor_validation.problem=="")
	editor_drag_cell,editor_stroke_saved=-1,false
	editor_stroke(room.spawn+ED_COLS,.Erase)
	assert(editor_validation_pending && editor_validation.marked[room.spawn] && editor_validation.problem!="")
	editor_finish_stroke()
	assert(editor_validation.problem==editor_check(&editor_draft).problem)
	fmt.println("PASS L5 #16-17: local dirty marker/rows during stroke; tile-limit/flood-fill geometry remains authoritative on release")

	if dir,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set && len(dir)>0 {
		defer delete(dir)
		folder:=editor_catalog_path(dir)
		defer delete(folder)
		path:=editor_named_path(folder,"Cache fixture")
		defer delete(path)
		assert(editor_named_save(folder,"Cache fixture",&room,nil,true))
		cache:Editor_Shelf_Cache
		defer delete(cache.folder)
		list:=editor_catalog_list(folder,true,&cache)
		assert(list.count==1 && cache.parsed_last==1 && .Wind not_in list.tags[0])
		list=editor_catalog_list(folder,true,&cache)
		assert(list.count==1 && cache.parsed_last==0)
		gale:=room
		for i in 0..<20 { editor_place(&gale,.Wind,ED_COLS*6+i,1) }
		assert(editor_write_file(folder,path,&gale,nil))
		list=editor_catalog_list(folder,true,&cache)
		assert(cache.parsed_last==1 && editor_catalog_filter(&list,"gio").count==1)
		list=editor_catalog_list(folder,true,&cache,true)
		assert(cache.parsed_last==1 && editor_catalog_filter(&list,"gio").count==1)
		assert(os.remove(path)==nil)
		list=editor_catalog_list(folder,true,&cache)
		assert(list.count==0)
	}
	fmt.println("PASS L5 #18: warm list needs zero JSON reads; tag filter, external replacement/removal and forced refresh")

	editor_draft,editor_meta,editor_ready,editor_open=room,editor_default_metadata(),true,true
	editor_certificate={}
	editor_proof_stale=false
	g:^Game=new(Game)
	defer free(g)
	g^=Game{practice=true,editor_room=1}
	assert(editor_room_load(g,&room))
	walk:Editor_Proof
	walk.checksum=editor_checksum(&room)
	for g.mode==.Play && walk.len<ED_PROOF_CAP {
		walk.tape[walk.len]=editor_encode({axis=1})
		walk.len+=1
		step(g,{axis=1})
	}
	assert(g.finished_run && walk.len>0 && walk.len<ED_PROOF_CAP)
	editor_recording={}
	editor_open=false
	assert(editor_job_start_live(&walk))
	editor_job_flush()
	assert(editor_has_proof() && editor_certificate==walk)

	before:=editor_certificate
	long:=walk
	long.tape={}
	pad:=ED_PROOF_CAP-walk.len
	copy(long.tape[pad:],walk.tape[:walk.len])
	long.len=ED_PROOF_CAP
	assert(editor_job_start_live(&long))
	editor_job_tick()
	assert(editor_job_busy() && editor_proof_job.run.done>0 && editor_proof_job.run.done<=ED_SLICE_INPUTS)
	assert(editor_proof_job.run.total==ED_PROOF_CAP && editor_certificate==before)
	editor_job_cancel()
	assert(!editor_job_busy() && editor_certificate==before)
	assert(editor_job_start_live(&long))
	start:=time.tick_now()
	editor_job_flush()
	elapsed:=time.duration_milliseconds(time.tick_since(start))
	assert(editor_certificate==long && editor_has_proof())
	assert(editor_proof_job.run.game.ticks==ED_PROOF_CAP)
	fmt.printf("PASS L5 #19-20: %d exact inputs in %d frame slices, max compute slice %.3f ms, total %.3f ms\n",
		ED_PROOF_CAP,editor_proof_job.slices,editor_proof_job.max_slice_ms,elapsed)

	before=editor_certificate
	forged:=long
	forged.tape[ED_PROOF_CAP-1]=255
	assert(editor_job_start_live(&forged))
	editor_job_flush()
	assert(editor_certificate==before && editor_has_proof())
	early:=walk
	early.len+=1
	assert(editor_job_start_live(&early))
	editor_job_flush()
	assert(editor_certificate==before)

	editor_meta.rules.max_ticks=walk.len
	assert(editor_job_start_live(&walk))
	editor_job_flush()
	goal_proof:=editor_certificate
	assert(editor_has_goal_proof() && goal_proof.len==walk.len)
	assert(editor_job_start_live(&long))
	editor_job_flush()
	assert(editor_live_verified && !editor_live_goal_verified)
	assert(editor_has_goal_proof() && editor_certificate==goal_proof)

	if dir,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set && len(dir)>0 {
		defer delete(dir)
		share:=editor_share_path(dir)
		defer delete(share)
		assert(editor_named_save(share,"Unfinished max input",&room,long.tape[:long.len],true,&editor_meta))
		bad_path:=editor_named_path(share,"Unfinished max input")
		defer delete(bad_path)
		without_finish:=long
		without_finish.tape={}
		assert(editor_write_file(share,bad_path,&room,without_finish.tape[:without_finish.len],metadata=&editor_meta))
		before_disk,err:=os.read_entire_file(bad_path,context.allocator)
		defer delete(before_disk)
		assert(err==nil)
		old_dialog:=editor_dialog
		editor_dialog=.Import_Picker
		assert(editor_job_read(.Import,bad_path,{}) && editor_job_busy())
		editor_job_tick()
		editor_job_cancel()
		assert(editor_dialog==.Import_Picker && editor_certificate==goal_proof)
		assert(editor_job_read(.Import,bad_path,{}) && editor_job_busy())
		editor_job_flush()
		assert(editor_dialog==.Import_Picker && editor_certificate==goal_proof)
		after_disk,err2:=os.read_entire_file(bad_path,context.allocator)
		defer delete(after_disk)
		assert(err2==nil && mem.compare(before_disk,after_disk)==0)
		assert(os.remove(bad_path)==nil)
		editor_dialog=old_dialog
	}
	fmt.println("PASS L5 #21: cancel, bad word, premature portal, uncompleted max replay and missed goal retain prior proof and source bytes")
	editor_ready,editor_open=false,false
}
