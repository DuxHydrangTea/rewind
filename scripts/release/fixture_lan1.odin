package main

import "core:fmt"
import "core:os"

// Copied into the exact lan-1 archive only in a release scratch directory.
// Generate old data with the old game, not a hand-edited v2 header.
write_round_one_fixture :: proc() {
	dir:=rec_directory()
	defer delete(dir)
	assert(dir!="" && os.mkdir(dir)==nil)
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	run_init(r)
	g.rec=r
	restart(g)
	for _ in 0..<1800 {
		if g.mode==.Review { break }
		step(g,navigator(g))
	}
	assert(g.mode==.Review && r.unlocked==2 && r.tape.valid)
	assert(rt_export(r)=="REPLAY SAVED / SEE TERMINAL FOR PATH")
	begin_practice(g,0)
	for _ in 0..<1800 {
		if g.mode==.Review { break }
		step(g,navigator(g))
	}
	assert(g.mode==.Review && r.unlocked==2 && r.practice_best[0][0].ticks>0)

	room:=editor_default()
	work:=Game{practice=true,editor_room=1}
	assert(editor_room_load(&work,&room))
	inputs:[550]u8
	n:=0
	for n<len(inputs) && work.mode==.Play {
		c:=Controls{axis=1}
		inputs[n]=editor_encode(c)
		n+=1
		step(&work,c)
	}
	assert(work.finished_run && editor_replay(&room,inputs[:n],editor_checksum(&room)))
	legacy:=editor_path(dir)
	defer delete(legacy)
	folder:=editor_catalog_path(dir)
	defer delete(folder)
	assert(editor_write_file(dir,legacy,&room,inputs[:n],true))
	assert(editor_named_save(folder,"Lan 1 Test Room",&room,inputs[:n],true))
	fmt.println("PASS lan-1: generated real campaign, practice, replay and Workshop files")
}
