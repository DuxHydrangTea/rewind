package game

import chapters "../chapters"

ferry_title :: proc(id:int) -> string { return chapters.Ferry_Title(id-FERRY_FIRST+1) }
ferry_title_vi :: proc(id:int) -> string { return chapters.Ferry_Title(id-FERRY_FIRST+1,true) }

ferry_room_load :: proc(g:^Game,id:int) -> bool {
	if id<FERRY_FIRST || id>=FERRY_FIRST+FERRY_COUNT { return false }
	load_room(g,0)
	g.level=Level{high_ferry=-1}
	switch id-FERRY_FIRST {
	case 0: // The uncommanded ferry waits across a gap too wide to jump.
		build(&g.level,[]Row{{0,580,230,0,0,1},{827,580,453,0,0,1}})
		ferry_authored_rail(g,{255,686,0},2,2,550)
		ferry_authored_pad(g,0,166,226,1)
	case 1: // Reach the waiting deck; move the now-unloaded ferry onward.
		build(&g.level,[]Row{{0,580,230,0,0,1},{938,580,442,0,0,0}})
		ferry_authored_shelf(g,{500,456,158,16})
		ferry_authored_rail(g,{255,465,736},3,1,550)
		ferry_authored_pad(g,0,166,226,1)
		ferry_authored_pad(g,2,523,640,3)
	case 2: // The thorn echo is on the bank, never in the ferry's sweep.
		build(&g.level,[]Row{{0,580,230,0,0,1},{827,580,271,88,0,0},{1098,442,302,0,0,0}})
		ferry_authored_rail(g,{255,686,0},2,1,550)
		ferry_authored_pad(g,0,166,226,1)
	case 3: // Middle dock and wide steps, or far dock and a precision jump.
		build(&g.level,[]Row{{0,580,230,0,0,1},{1210,454,326,0,0,0}})
		ferry_authored_shelf(g,{617,486,122,16})
		ferry_authored_shelf(g,{782,440,127,16})
		ferry_authored_shelf(g,{957,452,114,16})
		ferry_authored_shelf(g,{1124,510,70,16})
		ferry_authored_rail(g,{255,529,980},3,1,550)
		ferry_authored_pad(g,0,166,226,1)
	}
	spawn(g)
	return true
}

ferry_authored_shelf :: proc(g:^Game,b:Rect) {
	l:=&g.level
	assert(l.count<MAX_TILES)
	l.tiles[l.count]={box=b,base=b.x}
	l.count+=1
}

ferry_authored_rail :: proc(g:^Game,docks:[3]f32,count,start:int,top:f32) {
	l:=&g.level
	assert(l.count<MAX_TILES)
	g.ferry.layout={tile=l.count,count=count,docks=docks,start=start}
	l.tiles[l.count]={box={docks[start-1],top,118,26},base=docks[0],travel=docks[count-1]-docks[0]}
	l.count+=1
}

ferry_authored_pad :: proc(g:^Game,tile:int,left,right:f32,dock:u8) {
	l:=&g.ferry.layout
	assert(l.pad_count<len(l.pads))
	l.pads[l.pad_count]={tile,left,right,dock}
	l.pad_count+=1
}
