package game

import "core:fmt"
import "core:os"

editor_verify_lan :: proc() {
	base:=editor_default()
	editor_draft=base
	editor_undo,editor_redo={},{}
	editor_stroke_saved=false
	editor_drag_cell=-1
	editor_stroke(0,.Solid)
	editor_stroke(6,.Solid)
	assert(editor_undo.count==1)
	stroke:=editor_draft
	for i in 0..=6 { assert(stroke.cells[i]==.Solid) }
	editor_change_history(false)
	assert(editor_draft==base && editor_redo.count==1)
	editor_change_history(true)
	assert(editor_draft==stroke && editor_redo.count==0)
	editor_change_history(false)
	editor_stroke_saved=false
	editor_drag_cell=-1
	editor_stroke(21,.Thorns)
	assert(editor_redo.count==0)
	assert(editor_grid_at({ED_GRID_X,ED_GRID_Y})==0)
	assert(editor_grid_at({ED_GRID_X+ED_GRID_W-1,ED_GRID_Y+ED_GRID_H-1})==ED_SIZE-1)
	assert(editor_grid_at({-1,-1})==-1 && editor_grid_at({ED_GRID_X+ED_GRID_W,ED_GRID_Y})==-1)
	p,inside:=ui_screen_point({24,126},640,480)
	assert(inside && editor_grid_at(p)==0)
	bottom,ok:=ui_screen_point({480,366},640,480)
	assert(ok && editor_grid_at(bottom)==ED_SIZE-1)
	_,bar:=ui_screen_point({24,50},640,480)
	assert(!bar)
	r:=base
	editor_place(&r,.Thorns,0)
	editor_place(&r,.Spawn,ED_COLS)
	select:=editor_selection(ED_COLS+1,0)
	cb:Editor_Clipboard
	assert(editor_copy_rectangle(&r,select,&cb))
	assert(cb.box==Editor_Selection{0,0,2,2})
	before:=r
	assert(!editor_paste_rectangle(&r,&cb,ED_SIZE-1) && r==before)
	at:=ED_COLS*3+5
	editor_place(&r,.Solid,at+1)
	assert(editor_paste_rectangle(&r,&cb,at))
	assert(r.cells[at]==.Thorns && r.cells[at+1]==.Empty && r.spawn==at+ED_COLS)
	fmt.println("PASS #13-14: one undo/redo per full stroke, redo forks off on editing; rectangular paste includes blanks/markers, resized viewport and bar hit tests")

	r=base; r.cells[r.spawn+ED_COLS]=.Empty
	bad:=editor_check(&r)
	assert(bad.problem!="" && bad.marked[r.spawn] && bad.marked[r.spawn+ED_COLS])
	r=base
	rail:=ED_COLS*6+3
	r.cells[rail],r.cells[rail+2]=.Ferry,.Solid
	bad=editor_check(&r)
	assert(bad.problem!="" && bad.marked[rail] && bad.marked[rail+2])
	r=base; r.switch_cell=ED_COLS*7+5
	bad=editor_check(&r)
	assert(bad.problem!="" && bad.marked[r.switch_cell])
	fmt.println("PASS #16: checker points at exact spawn/underlay, ferry blocker and unpaired switch cells")

	editor_verify_template()
	if dir,present:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); present {
		defer delete(dir)
		editor_verify_named(dir)
	}
}

editor_verify_template :: proc() {
	room:=editor_template()
	assert(editor_check(&room).problem=="" && editor_check(&room).caution=="")
	assert(editor_template()==room)
	editor_draft,editor_ready,editor_open=room,true,false
	editor_certificate={}
	editor_proof_stale=false
	g:Game
	launch_editor_game(&g)
	rail:=-1
	for t,i in g.level.tiles[:g.level.count] { if t.travel>0 { rail=i; break } }
	assert(rail>=0)
	boarded,jumped:=false,false
	started_at:f32
	for i:=0; i<1750 && g.mode==.Play; i+=1 {
		p:=g.hero.body
		raft:=g.level.tiles[rail].box
		c:=Controls{axis=1,held=true,action=!g.mechanisms.shortcut && overlap(p,g.level.editor_switch)}
		if !boarded && p.x+PW>=raft.x-8 && raft.x>849 { c.axis=0 }
		if !boarded && p.x+PW>=828 && raft.x>849 { c.axis=0 }
		if g.hero.ground==rail {
			if !boarded { started_at=raft.x }
			boarded=true
			if !jumped {
				c.axis=1 if p.x+PW<raft.x+raft.width-6 else 0
				if raft.x>=928 && raft.x-started_at>=45 && p.x+PW>=raft.x+raft.width-13 {
					c.axis,c.jump=1,true
					jumped=true
				}
			}
		}
		step(&g,c)
	}
	if !g.finished_run { fmt.println("Template trace",g.hero.body,g.time,g.mode,g.hero.ground,g.level.tiles[rail].box,boarded,jumped) }
	editor_job_flush()
	assert(boarded && jumped && g.mechanisms.shortcut && g.finished_run && editor_has_proof())
	assert(editor_replay(&room,editor_certificate.tape[:editor_certificate.len],editor_certificate.checksum))
	// Editing and then undoing all the way to the same checksum cannot
	// restore the old claim. A subsequently revalidated run is required.
	editor_undo,editor_redo={},{}
	before:=editor_draft
	editor_draft.cells[0]=.Solid
	editor_commit(before)
	assert(editor_proof_stale && !editor_has_proof())
	editor_change_history(false)
	assert(editor_draft==room && editor_checksum(&editor_draft)==editor_certificate.checksum && !editor_has_proof())
	assert(editor_template()==room)
	editor_ready=false
	fmt.println("PASS #17-18: after edit/undo proof remains stale; actual template switch, gate, ferry ride, jump and input clear proof")
}

editor_verify_named :: proc(dir:string) {
	folder:=editor_catalog_path(dir)
	defer delete(folder)
	a:=editor_default()
	b:=editor_template()
	legacy:=editor_path(dir)
	defer delete(legacy)
	assert(editor_write_file(dir,legacy,&a,nil))
	assert(editor_named_save(folder,"A Training Room",&a,nil,true))
	assert(editor_named_save(folder,"B Copy",&b,nil,true))
	assert(!editor_named_save(folder,"A Training Room",&b,nil,true))
	assert(!editor_named_save(folder,"../Escape",&b,nil,true))
	list:=editor_catalog_list(folder)
	assert(list.count==2 && editor_name_text(&list.names[0])=="A Training Room")
	fa:=editor_named_path(folder,"A Training Room")
	defer delete(fa)
	fb:=editor_named_path(folder,"B Copy")
	defer delete(fb)
	r:Editor_Room
	p:Editor_Proof
	assert(editor_read_file(fa,&r,&p) && r==a)
	assert(editor_read_file(fb,&r,&p) && r==b)
	assert(editor_named_save(folder,"A Training Room",&b,nil,false))
	assert(editor_read_file(fa,&r,&p) && r==b)
	assert(editor_read_file(legacy,&r,&p) && r==a)
	bad:=editor_named_path(folder,"Malformed")
	defer delete(bad)
	assert(os.write_entire_file(bad,transmute([]byte)string("{broken"))==nil)
	assert(!editor_named_save(folder,"Malformed",&a,nil,false))
	assert(!editor_read_file(bad,&r,&p) && r==a)
	assert(os.remove(bad)==nil && os.remove(fa)==nil && os.remove(fb)==nil && os.remove(legacy)==nil)
	fmt.println("PASS #15: named copy/new is no-replace, explicit update only, malformed and traversal rejected, legacy unchanged")
}
