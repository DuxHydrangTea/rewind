package main

import "core:fmt"
import "core:os"

verify_suspend_autosave :: proc(parent:string) {
	assert(len(parent)>1 && parent[0]=='/')
	dir,e:=os.mkdir_temp(parent,"auto-private-",context.allocator)
	assert(e==nil && dir!="" && os.set_env("REWIND_SAVE_DIR",dir)==nil)
	defer delete(dir)
	defer os.remove_all(dir)
	g:Game
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g.rec,g.unlocked=r,1
	load_room(&g,1)
	suspend_flow_start()
	for _ in 0..<18 { step(&g,{}) }
	manual:=suspend_build(&g)
	defer delete(manual)
	assert(suspend_write(.Standard,manual))
	other:=suspend_read(.Standard)
	defer delete(other.bytes)
	assert(other.status==.Ready && !other.automatic)
	suspend_play_to_flag(&g)
	path:=fmt.tprintf("%s/campaign-suspend/standard/auto.suspend",dir)
	assert(ss_leaf_state(path)==.None) // default off, even after real activation

	load_room(&g,1)
	suspend_session.view.autosave=true
	suspend_play_to_flag(&g)
	made:=ss_read_leaf(path,.Standard)
	defer delete(made.bytes)
	assert(made.status==.Ready && made.meta.beacon==1 && made.meta.stage==1 && made.meta.ticks==g.ticks)
	old,old_err:=os.lstat(path,context.allocator)
	defer os.file_info_delete(old,context.allocator)
	assert(old_err==nil)
	for _ in 0..<220 {
		before,b:=g.mode,g.level.checkpoint
		step(&g,{})
		suspend_autosave_tick(&g,before,g.stage,b)
	}
	still,s_err:=os.lstat(path,context.allocator)
	defer os.file_info_delete(still,context.allocator)
	assert(s_err==nil && os.same_file(old,still) && old.modification_time==still.modification_time)
	disk:=suspend_read(.Standard)
	defer delete(disk.bytes)
	assert(disk.status==.Ready && !disk.automatic && disk.meta.checksum==other.meta.checksum)
	// Altering the difficulty changes the owned namespace, not the file.
	other_mode:=suspend_read(.Hard)
	defer delete(other_mode.bytes)
	assert(other_mode.status==.None)
	fmt.printf("PASS beacon auto: real room 2 safety at tick %d; default off; one file; manual bytes untouched\n",made.meta.ticks)
}

suspend_play_to_flag :: proc(g:^Game) {
	for _ in 0..<4800 {
		before,stage,b:=g.mode,g.stage,g.level.checkpoint
		replay_step(g,navigator(g))
		suspend_autosave_tick(g,before,stage,b)
		if g.level.checkpoint>0 && g.mode==.Play { break }
		assert(g.mode==.Play || g.mode==.Rewinding)
	}
	assert(g.stage==1 && g.level.checkpoint==1 && g.hero.ground==1)
}
