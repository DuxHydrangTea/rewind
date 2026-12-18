package main

// Optional authored sequence. IDs are stable recording metadata, separate
// from the five campaign rooms, Wind Station, Annex and the Workshop.
WATER_ROOM_TITLES :: [7]string{
    "SHALLOW SHORE", "CROSS CURRENTS", "AIR CHAMBER", "FLOATING STEP",
    "FLOOD VALVE", "BELOW THE SURFACE", "TIDAL LOCK",
}

water_title :: proc(id:int)->string {
    names:=WATER_ROOM_TITLES
    return names[clamp(id,1,WATER_COUNT)-1]
}

water_build :: proc(g:^Game,id:int) {
    assert(id>=1 && id<=WATER_COUNT)
    g.level=Level{high_ferry=-1}
    w:=&g.water.layout
    w^={}
    switch id {
    case 1:
        build(&g.level,[]Row{{0,565,300,0,0,1},{300,590,450,0,0,0},
            {750,566,530,0,0,0}})
        water_room_add(w,{300,548,450,42},36,{})
    case 2:
        build(&g.level,[]Row{{0,562,246,0,0,1},{246,620,682,0,0,0},
            {928,558,352,0,0,0}})
        water_room_add(w,{246,509,269,111},102,{78,0})
        water_room_add(w,{515,587,81,33},30,{})
        water_room_add(w,{596,508,292,112},102,{-52,0})
        // #19: an entirely dry overhead route uses a different pair of
        // collision supports. Walking off the west beach instead dives.
        water_room_slab(&g.level,{225,480,315,16})
        water_room_slab(&g.level,{605,466,186,16})
    case 3:
        build(&g.level,[]Row{{0,565,244,0,0,1},{244,638,786,0,0,0},
            {1030,612,250,0,0,0}})
        water_room_add(w,{244,486,348,152},130,{})
        water_room_add(w,{592,600,84,38},32,{})
        water_room_add(w,{676,486,318,152},130,{})
        // Low ceilings prevent a neutral swim from skipping the air chamber.
        water_room_slab(&g.level,{300,408,292,122})
        water_room_slab(&g.level,{676,408,303,122})
    case 4:
        water_room_rise(g,4)
        water_room_add(w,{413,458,292,194},154,{},true)
    case 5:
        build(&g.level,[]Row{{0,571,173,0,0,1},{173,557,99,0,0,1},
            {272,639,579,0,0,0},{851,494,429,0,0,0}})
        water_room_add(w,{272,423,579,216},88,{})
        water_room_valve(w,{186,504,58,68},0,210)
    case 6:
        water_room_rise(g,6)
        water_room_add(w,{417,458,305,198},172,{},true)
    case 7:
        water_room_rise(g,7)
        water_room_add(w,{417,454,297,206},111,{68,0},true)
        water_room_valve(w,{196,481,61,68},0,186)
    }
    spawn(g)
}

water_room_rise :: proc(g:^Game,id:int) {
    if id==4 {
        build(&g.level,[]Row{{0,537,396,0,0,1},{396,652,309,0,0,0},
            {705,404,575,0,0,0}})
    } else if id==6 {
        build(&g.level,[]Row{{0,540,396,0,0,1},{396,656,326,0,0,0},
            {722,394,558,0,0,0}})
    } else {
        build(&g.level,[]Row{{0,544,397,0,0,1},{397,660,317,0,0,0},
            {714,382,566,0,0,0}})
    }
}

water_room_slab :: proc(l:^Level,b:Rect) {
    assert(l.count<MAX_TILES)
    l.tiles[l.count]=Tile{box=b,base=b.x}
    l.count+=1
}

water_room_add :: proc(w:^Water_Layout, b:Rect, depth:f32, current:Vec, floating:bool=false) {
    w.basins[w.basin_count]=Water_Basin{box=b,depth=depth,current=current,float_echo=floating}
    w.basin_count+=1
}

water_room_valve :: proc(w:^Water_Layout,b:Rect,basin:int,depth:f32) {
    w.valves[w.valve_count]=Water_Valve{box=b,basin=basin,depth=depth}
    w.valve_count+=1
}
