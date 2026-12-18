package main

// The station is a separate, authored teaching route; stock campaign room data
// and saves are not touched. The seven IDs are stable for recorded replays.
WIND_COUNT :: 7
WIND_ROOM_TITLES :: [WIND_COUNT]string{
    "WIND SIGNS", "THE UPDRAFT", "LAST SAFE STEP", "A STEP FROM THE PAST",
    "BELT LINE", "CARRY THE ECHO", "CONCOURSE TRIAL",
}

wind_title :: proc(id:int)->string {
    names:=WIND_ROOM_TITLES
    return names[clamp(id,1,WIND_COUNT)-1]
}

wind_build :: proc(g:^Game,id:int) {
    assert(id>=1 && id<=WIND_COUNT)
    g.level=Level{high_ferry=-1}
    layout:=&g.devices.layout
    layout^={}
    switch id {
    case 1:
        // Wide arrival and a conservative jump even without the help arrow.
        build(&g.level, []Row{{0,580,390,0,0,1},{554,565,726,0,0,0}})
        wind_add(layout,{283,391,353,191},.Right,false)
    case 2:
        // A 178 px rise, beyond the 109 px unassisted vertical apex.
        build(&g.level, []Row{{0,580,372,0,0,1},{595,402,685,0,0,0}})
        wind_add(layout,{305,250,385,329},.Up,true)
    case 3:
        // Landing arms the countdown. Move on before the next landing.
        build(&g.level, []Row{{0,580,300,0,0,1},{410,532,104,0,0,0},{652,580,628,0,0,0}})
        g.level.tiles[1].box.height=18
        wind_add_crumble(layout,1,54)
    case 4:
        // Catch spikes place an echo near the defunct middle step, rather
        // than a useless imprint at the bottom of the standard void.
        build(&g.level, []Row{{0,580,305,0,0,1},{421,531,106,0,0,0},
            {414,611,130,130,0,0},{637,581,643,0,0,0}})
        g.level.tiles[1].box.height=16
        wind_add_crumble(layout,1,31)
    case 5:
        // Unmarked belt: learn the push with no risk or need to imprint.
        build(&g.level, []Row{{0,580,277,0,0,1},{277,580,466,0,0,0},{743,568,537,0,0,0}})
        wind_add_belt(layout,1,110,false)
    case 6:
        // A bare jump is 135 px short in height; the relocated echo is
        // the intermediate foothold at the right edge of the belt.
        build(&g.level, []Row{{0,560,300,0,0,1},{300,560,343,0,0,0},{643,425,637,0,0,0}})
        wind_add_belt(layout,1,118,true)
    case 7:
        // Strong wind reaches the one-use step. Its catch basin keeps a
        // mistimed crossing recoverable via an echo. The far belt is a beacon
        // so a later sacrifice cannot strand the player behind the collapse.
        build(&g.level, []Row{{0,580,318,0,0,1},{544,534,79,0,0,0},
            {535,621,115,115,0,0},{706,580,262,0,0,1},{968,439,312,0,0,0}})
        g.level.tiles[1].box.height=16
        wind_add(layout,{257,330,410,281},.Right,true)
        wind_add_crumble(layout,1,50)
        wind_add_belt(layout,3,110,true)
    }
    spawn(g)
}

wind_add :: proc(l:^Device_Layout,b:Rect,d:Device_Direction,strong:bool) {
    l.winds[l.wind_count]=Device_Wind{box=b,dir=d,strong=strong}
    l.wind_count+=1
}

wind_add_belt :: proc(l:^Device_Layout,tile:int,speed:f32,carry:bool) {
    l.belts[l.belt_count]=Device_Belt{tile=tile,speed=speed,carry=carry}
    l.belt_count+=1
}

wind_add_crumble :: proc(l:^Device_Layout,tile,duration:int) {
    l.crumbles[l.crumble_count]=Device_Crumble{tile=tile,duration=duration}
    l.crumble_count+=1
}
