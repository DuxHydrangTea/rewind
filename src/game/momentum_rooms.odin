package game

import chapters "../chapters"

momentum_title :: proc(id:int) -> string { return chapters.Momentum_Title(id-MOMENTUM_FIRST+1) }
momentum_title_vi :: proc(id:int) -> string { return chapters.Momentum_Title(id-MOMENTUM_FIRST+1,true) }

// Five standalone rooms; tile indices below belong solely to this authored set.
momentum_room_load :: proc(g:^Game,id:int) -> bool {
	if id<MOMENTUM_FIRST || id>=MOMENTUM_FIRST+MOMENTUM_COUNT { return false }
	load_room(g,0)
	g.level=Level{high_ferry=-1}
	g.momentum={}
	switch id-MOMENTUM_FIRST {
	case 0: // Vạch Hãm: safe entry, long slick coast, embedded rough stopping strip.
		build(&g.level,[]Row{{0,580,1280,0,0,1}})
		momentum_authored_strip(g,0,272,566,.Slick)
		momentum_authored_strip(g,0,566,760,.Rough)
	case 1: // Cú Nhảy Mang Đà: carry VX across a wide gap, stop on the far rough dock.
		build(&g.level,[]Row{{0,580,468,0,0,1},{674,580,606,0,0,0}})
		momentum_authored_strip(g,0,160,468,.Slick)
		momentum_authored_strip(g,1,674,952,.Rough)
	case 2: // Hai Lối Qua: upper grippy steps or shorter low slick leap.
		build(&g.level,[]Row{{0,580,448,0,0,1},{656,580,624,0,0,0}})
		momentum_authored_strip(g,0,250,448,.Slick)
		momentum_authored_strip(g,1,656,849,.Rough)
		momentum_authored_shelf(g,{114,508,105,16}) // #2 accessible side staircase
		momentum_authored_shelf(g,{237,442,112,16}) // #3
		momentum_authored_shelf(g,{365,376,132,15}) // #4
		momentum_authored_shelf(g,{547,341,140,16}) // #5
		momentum_authored_shelf(g,{742,375,134,16}) // #6
		momentum_authored_shelf(g,{927,453,104,16}) // #7
	case 3: // Bậc Đổi Hướng: the upper lip is higher than an unaided jump.
		build(&g.level,[]Row{{0,580,518,88,0,1},{518,442,762,0,0,0}})
		momentum_authored_strip(g,0,147,294,.Slick)
		momentum_authored_strip(g,1,518,691,.Rough)
	case 4: // Nhịp Xưởng: small carried gap, rough brake, then a safe zigzag.
		build(&g.level,[]Row{{0,580,398,0,0,1},{590,583,430,0,0,0},{1020,458,260,0,0,0}})
		momentum_authored_strip(g,0,142,398,.Slick)
		momentum_authored_strip(g,1,590,810,.Rough)
		momentum_authored_strip(g,2,1020,1110,.Rough)
		momentum_authored_shelf(g,{872,506,119,16})
	}
	spawn(g)
	return true
}

momentum_authored_strip :: proc(g:^Game,tile:int,left,right:f32,material:Momentum_Material) {
	l:=&g.momentum
	assert(l.count<len(l.strips))
	l.strips[l.count]={tile,left,right,material}
	l.count+=1
}

momentum_authored_shelf :: proc(g:^Game,b:Rect) {
	l:=&g.level
	assert(l.count<MAX_TILES)
	l.tiles[l.count]={box=b,base=b.x}
	l.count+=1
}
