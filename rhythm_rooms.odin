package main

// Đài Nhịp has its own authored sequence and deterministic phase origin.
// Stable room IDs are recorded separately from campaign, packs and stations.
RHYTHM_ROOM_NAMES :: [7]string{
    "WAIT FOR GREEN","OFFSET STEPS","THE ECHO BRAKE","HALF A BEAT",
    "TWO WAYS THROUGH","THE SECOND PASS","CLOCKWORK RELAY",
}

rhythm_title :: proc(id:int)->string {
    names:=RHYTHM_ROOM_NAMES
    return names[clamp(id,1,RHYTHM_COUNT)-1]
}

rhythm_build :: proc(g:^Game,id:int) {
    assert(id>=1 && id<=RHYTHM_COUNT)
    g.level=Level{high_ferry=-1}
    d:=&g.rhythm.layout
    d^={}
    switch id {
    case 1:
        build(&g.level,[]Row{{0,580,W,0,0,1}})
        rhythm_room_group(d,228)
        rhythm_room_shutter(d,{438,344,32,236},0,0,180)
    case 2:
        build(&g.level,[]Row{{0,580,265,0,0,1},{835,580,445,0,0,0}})
        rhythm_room_group(d,294)
        rhythm_room_group(d,294,147)
        rhythm_room_floor(d,{390,534,97,18},0,0,198)
        rhythm_room_floor(d,{613,548,104,18},1,0,198)
    case 3:
        build(&g.level,[]Row{{0,580,W,0,0,1}})
        rhythm_room_group(d,246)
        rhythm_room_group(d,234,80)
        // A centered echo may hold this shutter closed. It is low
        // enough to hop rather than trapping the player behind the brake.
        rhythm_room_shutter(d,{595,508,32,72},0,0,168)
        rhythm_room_shutter(d,{805,366,30,214},1,0,178)
        // A wide placement area is forgiving. An edge placement can later
        // be shifted out of contact, showing a visible brake release.
        rhythm_room_brake(d,{250,580,40,8},0)
    case 4:
        build(&g.level,[]Row{{0,580,305,0,0,1},{680,580,600,0,0,0}})
        rhythm_room_group(d,280)
        rhythm_room_floor(d,{446,529,96,18},0,0,120)
        rhythm_room_switch(d,{238,522,44,56},0)
    case 5:
        build(&g.level,[]Row{{0,580,W,0,0,1}})
        rhythm_room_group(d,360)
        rhythm_room_shutter(d,{462,466,44,114},0,0,314)
        // The low floor stays safe while the gate is shut. Both suspended
        // shelves are independently reachable, and bypass its top instead.
        rhythm_room_slab(&g.level,{234,510,126,18})
        rhythm_room_slab(&g.level,{390,424,226,18})
    case 6:
        build(&g.level,[]Row{{0,580,312,0,0,1},{409,596,129,129,0,0},
            {665,449,615,0,0,0}})
        rhythm_room_group(d,420)
        rhythm_room_floor(d,{428,532,93,18},0,20,58)
    case 7:
        build(&g.level,[]Row{{0,580,426,0,0,1},{773,580,507,0,0,0}})
        // Independent gate gives a safe waiting point after the imprint.
        // The brake holds group 1, preserving the post-gate landing window.
        rhythm_room_group(d,330)
        rhythm_room_group(d,360)
        rhythm_room_shutter(d,{374,353,27,227},0,0,282)
        rhythm_room_floor(d,{548,536,112,18},1,60,198)
        rhythm_room_brake(d,{238,580,88,8},1)
        // This dry-bank rescue switch remains reachable even if the wide
        // plate freezes the floor in its absent phase. Its active interval
        // exceeds half a period, so flipping any absent phase turns it on.
        rhythm_room_switch(d,{394,523,29,56},1)
    }
    spawn(g)
}

rhythm_room_group :: proc(d:^Rhythm_Layout,period:int,offset:=0) {
    d.groups[d.group_count]=Rhythm_Group{period=period,offset=offset}
    d.group_count+=1
}

rhythm_room_shutter :: proc(d:^Rhythm_Layout,b:Rect,group,from,n:int) {
    d.shutters[d.shutter_count]=Rhythm_Block{box=b,group=group,from=from,ticks=n}
    d.shutter_count+=1
}

rhythm_room_floor :: proc(d:^Rhythm_Layout,b:Rect,group,from,n:int) {
    d.platforms[d.platform_count]=Rhythm_Block{box=b,group=group,from=from,ticks=n}
    d.platform_count+=1
}

rhythm_room_brake :: proc(d:^Rhythm_Layout,b:Rect,group:int) {
    d.brakes[d.brake_count]=Rhythm_Link{box=b,group=group}
    d.brake_count+=1
}

rhythm_room_switch :: proc(d:^Rhythm_Layout,b:Rect,group:int) {
    d.switches[d.switch_count]=Rhythm_Link{box=b,group=group}
    d.switch_count+=1
}

rhythm_room_slab :: proc(l:^Level,b:Rect) {
    assert(l.count<MAX_TILES)
    l.tiles[l.count]=Tile{box=b,base=b.x}
    l.count+=1
}
