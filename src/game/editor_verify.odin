package game

import "core:fmt"
import "core:os"
import "core:strings"

editor_verify :: proc() {
	room := editor_default()
	original := room
	assert(editor_check(&room).problem == "")
	// A stroke crosses all intervening cells and is one undo entry.
	editor_brush_line(&room, .Solid, 0, 4)
	for i in 0..=4 { assert(room.cells[i] == .Solid) }
	assert(editor_checksum(&room) != editor_checksum(&original))
	room=original
	bad := room
	bad.cells[bad.spawn] = .Solid
	assert(editor_check(&bad).problem != "")
	bad=room
	bad.cells[bad.spawn + ED_COLS] = .Empty
	assert(editor_check(&bad).problem != "")
	bad=room
	bad.cells[bad.exit] = .Thorns
	assert(editor_check(&bad).problem != "")
	bad=room
	bad.cells[ED_COLS*7+2]=.Ferry
	bad.cells[ED_COLS*7+4]=.Solid
	assert(editor_check(&bad).problem != "")

	ferry_room:=room
	ferry_room.cells[ED_COLS*7+7]=.Ferry
	ferry_game:=Game{practice=true,editor_room=1}
	assert(editor_room_load(&ferry_game,&ferry_room))
	rail:=-1
	for t,i in ferry_game.level.tiles[:ferry_game.level.count] { if t.travel>0 { rail=i; break } }
	assert(rail>=0)
	x:=ferry_game.level.tiles[rail].box.x
	for _ in 0..<60 { step(&ferry_game,{}) }
	assert(ferry_game.level.tiles[rail].box.x>x)
	trap:=room
	for a in 15..=19 { trap.cells[ED_COLS*6+a]=.Solid }
	for a in 7..=8 { trap.cells[ED_COLS*a+15]=.Solid; trap.cells[ED_COLS*a+19]=.Solid }
	assert(editor_check(&trap).problem=="" && editor_check(&trap).caution=="Exit may be boxed in by solid terrain.")

	g := Game{practice=true, editor_room=1}
	assert(editor_room_load(&g, &room))
	assert(g.hero.body.x == editor_x(room.spawn)-PW*0.5)
	tape: [550]u8
	count := 0
	for g.mode == .Play && count < 550 {
		cmd := Controls{axis=1}
		tape[count] = editor_encode(cmd)
		count += 1
		step(&g, cmd)
	}
	assert(g.finished_run || g.mode==.Won)
	assert(g.level.checkpoint>0)
	assert(editor_replay(&room, tape[:count], editor_checksum(&room)))
	tweaked := room
	tweaked.cells[0] = .Solid
	assert(!editor_replay(&tweaked, tape[:count], editor_checksum(&room)))
	assert(!editor_replay(&room, tape[:1], editor_checksum(&room)))
	broken := tape[0]
	tape[0]=0xff
	assert(!editor_replay(&room, tape[:count], editor_checksum(&room)))
	tape[0]=broken
	doc := editor_serialize(&room, tape[:count])
	assert(doc!=nil)
	defer delete(doc)
	saved: Editor_Room
	certificate: Editor_Proof
	assert(editor_deserialize(doc,&saved,&certificate))
	assert(saved==room && certificate.len==count)
	legacy,_:=strings.replace_all(string(doc), `"version":5`, `"version":1`)
	defer delete(legacy)
	assert(legacy!=string(doc))
	assert(editor_deserialize(transmute([]byte)legacy,&saved,&certificate))
	assert(saved==room && certificate.len==count)
	assert(!editor_deserialize(transmute([]byte)string("{\"version\":1,\"cells\":[]}"),&saved,&certificate))
	if dir,present:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR", context.allocator); present {
		defer delete(dir)
		path:=editor_path(dir)
		defer delete(path)
		assert(editor_write_file(dir,path,&room,tape[:count]))
		assert(editor_read_file(path,&saved,&certificate))
		assert(saved==room && certificate.len==count)
		assert(os.remove(path)==nil)
	}
	editor_verify_rewind()
	editor_verify_switch()
	editor_verify_lan()
	editor_verify_round2()
	editor_verify_gale()
	editor_verify_round4()
	editor_verify_round5()
	editor_verify_round6()
	editor_verify_round7()
	editor_verify_round8()
	editor_verify_round9()
	editor_verify_round10()
	editor_verify_round11()
	editor_verify_round12()
	editor_verify_round14()
	editor_verify_round16()
	editor_verify_round17()

	fmt.println("PASS: workshop grid/geometry, real room clear, versioned JSON and exact checksum input proof")
}

editor_verify_rewind :: proc() {
	room:=editor_default()
	hazard:=ED_COLS*8+7
	room.cells[hazard]=.Thorns
	// Enter the hazard once, then actually jump past it in the same playback.
	g:=Game{practice=true,editor_room=1}
	assert(editor_room_load(&g,&room))
	tape:[1200]u8
	deaths,n:=0,0
	jumped:=false
	for n<1200 && g.mode==.Play {
		c:=Controls{axis=1,held=true}
		if deaths>0 && !jumped && g.hero.body.x>=editor_x(hazard)-ED_WORLD_CELL/2-PW-48 {
			c.jump=true
			jumped=true
		}
		tape[n]=editor_encode(c)
		n+=1
		step(&g,c)
		if g.mode==.Rewinding {
			deaths+=1
			finish_rewind(&g)
		}
	}
	if deaths!=1 || !jumped || !g.finished_run { fmt.println("Workshop failed trace:",deaths,jumped,g.finished_run,n,g.hero.body,g.mode,g.count) }
	assert(deaths==1 && jumped && g.finished_run)
	assert(editor_replay(&room,tape[:n],editor_checksum(&room)))
	fmt.println("PASS: actual workshop thorn death and rewind, then jump to the exit on matching input proof")
}

editor_verify_switch :: proc() {
	room:=editor_default()
	room.switch_cell=ED_COLS*8+5
	assert(editor_check(&room).problem!="")
	room.gate_cell=ED_COLS*8+13
	check:=editor_check(&room)
	assert(check.problem=="" && check.caution=="")
	assert(check.level.editor_gate.height==2*ED_WORLD_CELL)
	closed:=Game{practice=true,editor_room=1}
	assert(editor_room_load(&closed,&room))
	for _ in 0..<400 { step(&closed,{axis=1}) }
	assert(!closed.finished_run && !closed.mechanisms.shortcut)
	assert(closed.hero.body.x+PW <= closed.level.editor_gate.x)

	old_room,old_ready,old_proof,old_record,old_status,old_open:=
		editor_draft,editor_ready,editor_certificate,editor_recording,editor_status,editor_open
	defer {
		editor_draft,editor_ready,editor_certificate,editor_recording,editor_status,editor_open=
			old_room,old_ready,old_proof,old_record,old_status,old_open
	}
	editor_draft,editor_ready,editor_open=room,true,false
	editor_certificate={}
	g:Game
	launch_editor_game(&g)
	for i:=0; i<600 && g.mode==.Play; i+=1 {
		press:=overlap(g.hero.body,g.level.editor_switch) && !g.mechanisms.shortcut
		step(&g,{axis=1,action=press})
	}
	assert(g.editor_room==1 && g.practice && g.rec==nil)
	editor_job_flush()
	assert(g.mechanisms.shortcut && g.finished_run && editor_has_proof())
	n:=editor_certificate.len
	inactive:[600]u8
	for i in 0..<n { inactive[i]=editor_certificate.tape[i]&~u8(32) }
	assert(!editor_replay(&room,inactive[:n],editor_checksum(&room)))
	boxed:=room
	boxed.switch_cell=ED_COLS*8+7
	for x in 5..=9 { boxed.cells[ED_COLS*6+x]=.Solid }
	for y in 7..=8 { boxed.cells[ED_COLS*y+5]=.Solid; boxed.cells[ED_COLS*y+9]=.Solid }
	boxed_result:=editor_check(&boxed)
	assert(boxed_result.problem=="" && boxed_result.caution=="Switch may be unreachable while its gate is shut.")
	fmt.println("PASS: workshop gate blocks; actual E action opens it and auto-attaches a clear proof; boxed switch warning")
}
