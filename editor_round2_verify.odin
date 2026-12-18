package main

import "core:fmt"
import "core:os"
import "core:strings"

editor_verify_round2 :: proc() {
	base:=editor_default()
	editor_draft=base
	editor_undo,editor_redo={},{}
	editor_line_live=false
	a,first:=ui_screen_point({24,126},640,480)
	b,last:=ui_screen_point({96,174},640,480)
	assert(first && last)
	from,to:=editor_grid_at(a),editor_grid_at(b)
	editor_line_frame(from,.Solid,true,true,false)
	editor_line_frame(to,.Solid,false,true,false)
	assert(editor_line_live && editor_draft==base && editor_undo.count==0)
	editor_line_frame(to,.Solid,false,false,true)
	assert(!editor_line_live && editor_draft.cells[to]==.Solid && editor_undo.count==1)
	editor_change_history(false)
	assert(editor_draft==base)
	editor_line_frame(from,.Thorns,true,true,false)
	editor_line_frame(-1,.Thorns,false,false,true)
	assert(editor_draft==base && !editor_line_live)
	fmt.println("PASS R2 #17: scaled pointer previews straight line, one history entry at release, outside release cancels")

	room:=editor_template()
	for marker,j in ([5]int{room.spawn,room.exit,room.checkpoint,room.switch_cell,room.gate_cell}) {
		brush,ok:=editor_brush_at(&room,marker)
		assert(ok && brush==Editor_Brush(int(Editor_Brush.Spawn)+j))
	}
	brush,found:=editor_brush_at(&room,ED_COLS*9+13)
	assert(brush==.Ferry && found)
	_,found=editor_brush_at(&room,-1)
	assert(!found)
	fmt.println("PASS R2 #18: eyedropper selects terrain and singleton markers; gutter cannot change brush")

	clip:Editor_Clipboard
	assert(editor_copy_rectangle(&room,editor_selection(ED_COLS*8+4,ED_COLS*9+15),&clip))
	snapshot:=clip
	assert(editor_mirror_clipboard(&clip))
	assert(clip.cells[clip.box.w+2]==.Ferry_Left)
	assert(clip.markers[3]==clip.box.w-2 && clip.markers[4]==clip.box.w-5)
	assert(editor_mirror_clipboard(&clip) && clip==snapshot)
	assert(editor_mirror_clipboard(&clip))
	dest:=editor_default()
	assert(editor_paste_rectangle(&dest,&clip,ED_COLS*4+2))
	assert(dest.cells[ED_COLS*5+4]==.Ferry_Left && dest.switch_cell==ED_COLS*4+2+clip.box.w-2)
	room.cells[ED_COLS*9+13],room.cells[ED_COLS*9+15]=.Empty,.Ferry_Left
	check:=editor_check(&room)
	assert(check.problem=="")
	g:=Game{practice=true,editor_room=1}
	assert(editor_room_load(&g,&room))
	i:=-1
	for v,j in g.level.tiles[:g.level.count] { if v.travel>0 { i=j; break } }
	assert(i>=0)
	x:=g.level.tiles[i].box.x
	for _ in 0..<60 { step(&g,{}) }
	assert(g.level.tiles[i].box.x<x && g.level.tiles[i].box.x>=g.level.tiles[i].base)
	fmt.println("PASS R2 #19: true horizontal mirror restores geometry twice, moves unique markers and reverses actual ferry phase")

	names:Editor_List
	names.count=3
	editor_name_set(&names.names[0],"Bridge Lab")
	editor_name_set(&names.names[1],"Night Ferry")
	editor_name_set(&names.names[2],"Relay BRIDGE")
	m:=editor_catalog_filter(&names,"bRiDgE")
	assert(m.count==2 && editor_name_text(&m.names[0])=="Bridge Lab" && editor_name_text(&m.names[1])=="Relay BRIDGE")
	assert(editor_catalog_filter(&names,"absent").count==0 && editor_catalog_filter(&names,"").count==3)
	fmt.println("PASS R2 #20: case-insensitive room-name search, no-match and reset")

	if dir,isolated:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); isolated {
		defer delete(dir)
		editor_verify_exchange(dir)
	}
}

editor_verify_exchange :: proc(dir:string) {
	folder,share:=editor_catalog_path(dir),editor_share_path(dir)
	defer delete(folder)
	defer delete(share)
	r:=editor_default()
	g:=Game{practice=true,editor_room=1}
	assert(editor_room_load(&g,&r))
	tape:[550]u8
	n:=0
	for g.mode==.Play && n<len(tape) {
		c:=Controls{axis=1}
		tape[n]=editor_encode(c)
		n+=1
		step(&g,c)
	}
	assert(g.finished_run && editor_replay(&r,tape[:n],editor_checksum(&r)))
	assert(editor_named_save(folder,"Test Original",&r,tape[:n],true))
	assert(editor_named_save(folder,"Test Existing",&r,nil,true))
	assert(!editor_rename_room(folder,"Test Original","Test Existing"))
	assert(!editor_rename_room(folder,"Test Original","../escape"))
	p1:=editor_named_path(folder,"Test Original")
	defer delete(p1)
	data,err:=os.read_entire_file(p1,context.allocator)
	assert(err==nil)
	defer delete(data)
	assert(editor_rename_room(folder,"Test Original","Test Renamed") && !os.exists(p1))
	p2:=editor_named_path(folder,"Test Renamed")
	defer delete(p2)
	got,read_err:=os.read_entire_file(p2,context.allocator)
	assert(read_err==nil && string(got)==string(data))
	defer delete(got)
	saved:Editor_Room
	proof:Editor_Proof
	assert(editor_read_file(p2,&saved,&proof) && saved==r && proof.len==n)
	fmt.println("PASS R2 #21: no-clobber rename and preserved exact file/replay bytes")

	assert(editor_export_room(share,"Offline Sample",&r,tape[:n]))
	assert(!editor_export_room(share,"Offline Sample",&r,tape[:n]))
	assert(!editor_export_room(share,"Wrong Replay",&r,tape[:1]))
	before:=editor_draft
	assert(editor_preview_file(share,"Offline Sample",&saved,&proof) && saved==r && proof.len==n)
	assert(editor_draft==before && editor_catalog_list(folder).count==2)
	assert(!editor_named_save(folder,"Test Existing",&saved,proof.tape[:proof.len],true))
	assert(editor_named_save(folder,"Imported Explicitly",&saved,proof.tape[:proof.len],true))
	assert(editor_draft==before && editor_catalog_list(folder).count==3)
	fmt.println("PASS R2 #22-23: offline versioned export; validated preview leaves draft/disk alone; explicit import copy; no replacement")

	// Direct decoder: strict data format, missing pair and fake proof all fail without mutating outputs.
	prior:=saved
	unknown:=fmt.aprintf("{\"script\":0,%s",string(data)[1:])
	defer delete(unknown)
	assert(!editor_deserialize(transmute([]byte)unknown,&saved,&proof,true) && saved==prior)
	duplicate:=fmt.aprintf("{\"version\":5,%s",string(data)[1:])
	defer delete(duplicate)
	assert(!editor_deserialize(transmute([]byte)duplicate,&saved,&proof,true))
	invalid:=r
	invalid.gate_cell=ED_COLS*8+5
	bad:=editor_serialize(&invalid,nil)
	defer delete(bad)
	assert(!editor_deserialize(bad,&saved,&proof,true))
	wrong:=editor_serialize(&r,tape[:1])
	defer delete(wrong)
	assert(!editor_deserialize(wrong,&saved,&proof,true))
	legacy,_:=strings.replace_all(string(data), "\"version\":5","\"version\":2")
	defer delete(legacy)
	assert(editor_deserialize(transmute([]byte)legacy,&saved,&proof,true) && saved==r && proof.len==n)
	huge:=make([]byte,ED_FILE_CAP+1)
	defer delete(huge)
	assert(!editor_deserialize(huge,&saved,&proof,true))
	for name in ([3]string{"Test Existing","Test Renamed","Imported Explicitly"}) {
		path:=editor_named_path(folder,name)
		defer delete(path)
		assert(os.remove(path)==nil)
	}
	out:=editor_named_path(share,"Offline Sample")
	defer delete(out)
	assert(os.remove(out)==nil)
	fmt.println("PASS R2 #23 strict import: v2 compatible, rejects oversize, unknown/duplicate fields, dangling gates and fabricated partial proof")
}
