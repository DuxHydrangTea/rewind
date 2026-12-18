package main

import "core:math"

Tile :: struct {
	box: Rect,
	base, travel, spikes: f32,
	flag: bool,
}

Level :: struct {
	tiles: [MAX_TILES]Tile,
	count, checkpoint, high_ferry: int,
	width: f32,
	portal: Vec,
	editor_switch, editor_gate: Rect,
}

ROOMS :: [ROOM_COUNT]string{"FIRST LIGHT","THE BREACH","NIGHT FERRY","TWO DEBTS","LAST RETURN"}

// x, top, width, trailing spike belt, horizontal travel, checkpoint.
// A ferry has no spike belt; its entire swept corridor stays inside a gap.
Row :: [6]f32

load_room :: proc(g: ^Game, index: int) {
	t,d,practice,unlocked:=g.time,g.difficulty,g.practice,g.unlocked
	rec, ghost, skip, debug, lore := g.rec, g.ghost_enabled, g.skip_fx, g.debug_hitboxes, g.lore_enabled
	g^=Game{mode=.Play,lives=life_limit(d),stage=index,time=t,difficulty=d,practice=practice,
		unlocked=unlocked, rec=rec,ghost_enabled=ghost,skip_fx=skip,debug_hitboxes=debug,lore_enabled=lore}
	g.level.high_ferry=-1
	switch index {
	case 0:
		build(&g.level, []Row{{0,560,490,92,0,1}, {490,426,294,0,0,0}, {888,406,392,0,0,0}})
	case 1:
		build(&g.level, []Row{{0,575,266,0,0,1}, {396,536,450,110,0,1},
			{846,398,244,0,0,0}, {1240,434,294,0,0,0}})
	case 2:
		build(&g.level, []Row{{0,558,276,0,0,1}, {312,538,130,0,246,0},
			{736,526,430,114,0,1}, {1166,390,288,0,0,0}, {1594,404,300,0,0,0}})
	case 3:
		build(&g.level, []Row{{0,612,424,110,0,1}, {424,474,330,0,0,0},
			{890,474,426,116,0,1}, {1316,334,224,0,0,0}, {1685,360,306,0,0,0}})
	case 4:
		build(&g.level, []Row{{0,596,436,116,0,1}, {436,454,270,0,0,0},
			{750,435,120,0,274,0}, {1190,444,422,120,0,1},
			{1612,302,210,0,0,0}, {1970,282,154,0,0,0}, {2270,300,274,0,0,0}})
	}
	if index==3 {
		l:=&g.level
		l.high_ferry=l.count
		l.tiles[l.count]=Tile{{640,378,112,26},640,555,0,false}
		l.count+=1
	}
	spawn(g)
	if g.rec!=nil { record_reset(g.rec,g) }
}

build :: proc(l: ^Level, data: []Row) {
	l.count = len(data)
	for row,i in data {
		height: f32 = H-row[1]+60
		if row[4]>0 { height = 26 }
		l.tiles[i] = Tile{{row[0],row[1],row[2],height},row[0],row[4],row[3],row[5]>0}
	}
	last := l.tiles[l.count-1].box
	l.width = last.x+last.width
	l.portal = {l.width-142,last.y-54}
}

move_ferry :: proc(g: ^Game) {
	for &tile,i in g.level.tiles[:g.level.count] {
		if tile.travel <= 0 || !tile_active(g,i) { continue }
		last := tile.box.x
		if custom_physics(g) && tile.spikes<0 {
			tile.box.x=tile.base+tile.travel*(1+math.cos(g.time*1.65))*0.5
		} else {
			tile.box.x = tile.base+tile.travel*(1-math.cos(g.time*1.65))*0.5
		}
		delta:=tile.box.x-last
		if g.hero.ground == i { g.hero.body.x += delta }
		else { solve_x(&g.hero,tile.box,-delta) }
		for &echo,j in g.bodies[:g.count] {
			if echo.ferry!=i { continue }
			echo.box.x+=delta
			echo.anchor+=delta
			if g.hero.ground==ECHO_BASE+j { g.hero.body.x+=delta }
			else { solve_x(&g.hero,echo.box,-delta) }
		}
	}
}

beacon :: proc(tile:Tile) -> f32 {
	return -tile.base if tile.travel==0 && tile.base<0 else tile.box.x+76
}

hazard_kind :: proc(g:^Game,b:Rect) -> Death_Kind {
	for tile in g.level.tiles[:g.level.count] { if overlap(b,spike_rect(tile)) { return .Thorns } }
	if b.y+b.height>H-12-SPIKE_H { return .Void }
	if overlap(b,beam_rect(g)) { return .Laser }
	if g.annex_id>0 && annex_hazard(g,b) { return .Annex }
	return .None
}

traps_and_flags :: proc(g: ^Game) {
	b := g.hero.body
	for tile,i in g.level.tiles[:g.level.count] {
		if tile.flag && i > g.level.checkpoint && g.hero.ground == i &&
		   b.x+b.width >= beacon(tile)-18 {
			activate_checkpoint(g,i)
		}
	}
	if h:=hazard_kind(g,b); h!=.None { kill(g,h); return }
	pos := g.level.portal
	if overlap(b, {pos.x-26,pos.y-40,52,90}) &&
	   (g.annex_id==0 || annex_can_exit(g)) {
		if g.pack!=nil { pack_portal(g); return }
		g.finished_run=true
		g.mode=.Review
		challenge_seal(g)
		if g.rec!=nil { record_finish(g.rec,g) }
	}
}

advance_room :: proc(g:^Game) {
	if g.pack!=nil { pack_advance(g); return }
	if !g.finished_run { return }
	g.finished_run=false
	if g.practice || g.wind_id>0 || g.stage+1>=ROOM_COUNT { g.mode=.Won; return }
	g.unlocked=max(g.unlocked,g.stage+1)
	load_room(g,g.stage+1)
}
