package main

Editor_Selection :: struct {x,y,w,h:int}
Editor_Clipboard :: struct {
	box: Editor_Selection,
	cells:[ED_SIZE]Editor_Cell,
	tunes:[ED_SIZE]u8,
	markers:[5]int,
}
Editor_History :: struct {
	items:[ED_UNDO_CAP]Editor_Room,
	next,count:int,
}
editor_history_push :: proc(h:^Editor_History,r:Editor_Room) {
	h.items[h.next]=r
	h.next=(h.next+1)%ED_UNDO_CAP
	h.count=min(h.count+1,ED_UNDO_CAP)
}
editor_history_pop :: proc(h:^Editor_History,r:^Editor_Room) -> bool {
	if h.count==0 { return false }
	h.next=(h.next+ED_UNDO_CAP-1)%ED_UNDO_CAP
	h.count-=1
	r^=h.items[h.next]
	return true
}

editor_selection :: proc(a,b:int) -> Editor_Selection {
	if !editor_cell_valid(a) || !editor_cell_valid(b) { return {} }
	ax,ay:=a%ED_COLS,a/ED_COLS
	bx,by:=b%ED_COLS,b/ED_COLS
	return {min(ax,bx),min(ay,by),abs(ax-bx)+1,abs(ay-by)+1}
}

editor_copy_rectangle :: proc(r:^Editor_Room,selection:Editor_Selection,out:^Editor_Clipboard) -> bool {
	b:=selection
	if b.w<1 || b.h<1 || b.x<0 || b.y<0 || b.x>=ED_COLS || b.y>=ED_ROWS ||
	   b.w>ED_COLS-b.x || b.h>ED_ROWS-b.y { return false }
	out^={box=b,markers={-1,-1,-1,-1,-1}}
	for y in 0..<b.h {
		for x in 0..<b.w {
			dst,src:=y*b.w+x,(b.y+y)*ED_COLS+b.x+x
			out.cells[dst],out.tunes[dst]=r.cells[src],r.device_tune[src]
		}
	}
	for i,j in ([5]int{r.spawn,r.exit,r.checkpoint,r.switch_cell,r.gate_cell}) {
		if !editor_cell_valid(i) { continue }
		x,y:=i%ED_COLS-b.x,i/ED_COLS-b.y
		if x>=0 && y>=0 && x<b.w && y<b.h { out.markers[j]=y*b.w+x }
	}
	return true
}

editor_paste_rectangle :: proc(r:^Editor_Room,board:^Editor_Clipboard,at:int) -> bool {
	b:=board.box
	if !editor_cell_valid(at) || b.w<1 || b.h<1 { return false }
	ox,oy:=at%ED_COLS,at/ED_COLS
	if b.w>ED_COLS-ox || b.h>ED_ROWS-oy { return false }
	// Paste blanks as well, and re-anchor each included unique marker.
	for y in 0..<b.h {
		for x in 0..<b.w { editor_place(r,editor_terrain_brush(board.cells[y*b.w+x]),(oy+y)*ED_COLS+ox+x,board.tunes[y*b.w+x]) }
	}
	for i,j in board.markers {
		if i>=0 { editor_place(r,Editor_Brush(j+int(Editor_Brush.Spawn)),(oy+i/b.w)*ED_COLS+ox+i%b.w) }
	}
	return true
}

editor_template :: proc() -> Editor_Room {
	r:=Editor_Room{
		spawn=ED_COLS*8+2,checkpoint=ED_COLS*8+10,exit=ED_COLS*7+18,
		switch_cell=ED_COLS*8+5,gate_cell=ED_COLS*8+8,
	}
	for x in 0..<13 { r.cells[ED_COLS*9+x]=.Solid }
	r.cells[ED_COLS*9+13]=.Ferry
	for x in 17..<ED_COLS { r.cells[ED_COLS*8+x]=.Solid }
	return r
}

editor_terrain_brush :: proc(cell:Editor_Cell) -> Editor_Brush {
	return .Ferry_Left if cell==.Ferry_Left else .Wind if cell==.Wind else .Crumble if cell==.Crumble else .Belt if cell==.Belt else Editor_Brush(cell)
}
editor_brush_at :: proc(r:^Editor_Room,at:int) -> (Editor_Brush,bool) {
	if !editor_cell_valid(at) { return .Erase,false }
	for i,j in ([5]int{r.spawn,r.exit,r.checkpoint,r.switch_cell,r.gate_cell}) {
		if i==at { return Editor_Brush(j+int(Editor_Brush.Spawn)),true }
	}
	return editor_terrain_brush(r.cells[at]),true
}

editor_mirror_clipboard :: proc(cb:^Editor_Clipboard) -> bool {
	w,h:=cb.box.w,cb.box.h
	if w<1 || h<1 || w>ED_COLS || h>ED_ROWS { return false }
	for y in 0..<h {
		for x in 0..<w/2 {
			a,b:=y*w+x,y*w+w-1-x
			cb.cells[a],cb.cells[b]=cb.cells[b],cb.cells[a]
			cb.tunes[a],cb.tunes[b]=cb.tunes[b],cb.tunes[a]
		}
	}
	for &cell,i in cb.cells[:w*h] {
		if cell==.Ferry { cell=.Ferry_Left }
		else if cell==.Ferry_Left { cell=.Ferry }
		else if cell==.Wind && cb.tunes[i]&3<2 { cb.tunes[i]~=1 }
		else if cell==.Belt { cb.tunes[i]~=1 }
	}
	for &k in cb.markers {
		if k>=0 && k<w*h { k=(k/w)*w+w-1-(k%w) }
	}
	return true
}
