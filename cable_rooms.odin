package main

CABLE_ROOM_NAMES :: [7]string{
    "FIRST BOARD","THE RELEASE","SWITCHYARD","HOLD THE LEVER",
    "BRIDGE OR CABLE","SECOND LANDING","LAST CONNECTION",
}

cable_title :: proc(id:int)->string {
    names:=CABLE_ROOM_NAMES
    return names[clamp(id,1,len(names))-1]
}

// Optional authored rooms; never alter the five Campaign layouts.
// Rails use player top-centres rather than the rendered wire height.
cable_room_load :: proc(g:^Game,id:int)->bool {
    if id<1 || id>len(CABLE_ROOM_NAMES) { return false }
    g.level=Level{high_ferry=-1}
    d:Cable_Layout
    switch id {
    case 1:
        build(&g.level,[]Row{{0,580,282,0,0,1},{624,580,656,0,0,0}})
        cable_room_rail(&d,{151,532},{795,512},290)
    case 2:
        build(&g.level,[]Row{{0,580,284,0,0,1},{744,467,536,0,0,0}})
        // The endpoint is slightly below the upper lip: a jump release
        // near its end rises just enough to land instead of hitting the face.
        cable_room_rail(&d,{210,532},{707,422},233)
    case 3:
        build(&g.level,[]Row{{0,580,290,0,0,1},{607,580,673,0,0,0}})
        cable_room_shelf(&g.level,{706,508,212,19})
        cable_room_rail(&d,{235,532},{700,529},220,0,{748,429})
        cable_room_switch(&d,{128,529,33,50},0)
    case 4:
        build(&g.level,[]Row{{0,580,297,0,0,1},{590,585,232,0,0,0},
            {688,431,162,0,0,0},{906,437,374,0,0,0}})
        g.level.tiles[2].box.height=20
        // The low pocket is solid but too far below the upper exit route.
        // An echo forces the alternate approach; its weight survives rewind.
        cable_room_rail(&d,{251,532},{722,528},221,0,{735,350})
        cable_room_selector(&d,{126,580,48,8},0)
        cable_room_rail(&d,{775,537},{221,516},215) // safe return from the lower pocket
    case 5:
        build(&g.level,[]Row{{0,580,263,0,0,1},{324,583,601,0,0,0},
            {925,519,355,0,0,0}})
        g.level.tiles[1].box.height=22
        cable_room_rail(&d,{168,532},{959,425},144)
    case 6:
        build(&g.level,[]Row{{0,580,235,0,0,1},{452,595,293,120,0,0},
            {745,447,535,0,0,0}})
        // The late drop is above the marked thorns. On the return trip,
        // detach early over dry stone, then use the exact missed landing.
        cable_room_rail(&d,{186,532},{664,505},184)
    case 7:
        build(&g.level,[]Row{{0,580,285,0,0,1},{510,582,307,0,0,0},
            {568,451,222,0,0,0},{1010,448,270,0,0,0}})
        g.level.tiles[2].box.height=20
        cable_room_rail(&d,{201,532},{594,530},212,0,{625,369})
        // A missed/late upper connection does not strand the player.
        // The lower dock has its own accessible switch and return rail.
        cable_room_rail(&d,{715,534},{790,531},165,0,{1053,363})
        cable_room_rail(&d,{726,403},{1064,370},156)
        cable_room_switch(&d,{135,527,34,51},0)
        cable_room_switch(&d,{617,529,33,51},0)
    }
    spawn(g)
    cable_init(g,d)
    return true
}

cable_room_rail :: proc(d:^Cable_Layout,start,primary:Vec,ticks:int,group:=-1,alt:=Vec{}) {
    assert(d.rail_count<len(d.rails))
    d.rails[d.rail_count]=Cable_Rail{start=start,primary=primary,alternate=alt,ticks=ticks,group=group}
    d.rail_count+=1
    d.group_count=max(d.group_count,group+1)
}

cable_room_switch :: proc(d:^Cable_Layout,box:Rect,group:int) {
    assert(d.switch_count<len(d.switches))
    d.switches[d.switch_count]=Cable_Link{box=box,group=group}
    d.switch_count+=1
}

cable_room_selector :: proc(d:^Cable_Layout,box:Rect,group:int) {
    assert(d.selector_count<len(d.selectors))
    d.selectors[d.selector_count]=Cable_Link{box=box,group=group}
    d.selector_count+=1
}

cable_room_shelf :: proc(l:^Level,box:Rect) {
    assert(l.count<MAX_TILES)
    l.tiles[l.count]=Tile{box=box,base=box.x}
    l.count+=1
}
