package game

import chapters "../chapters"

trace_title :: proc(id:int)->string { return chapters.Trace_Title(id) }

// Optional station boards. These are ordinary solid/slab/hazard entries;
// the trace engine alone owns sensors, collision gates and recorded motion.
trace_room_load :: proc(g:^Game,id:int)->bool {
    if id<1 || id>TRACE_ROOMS { return false }
    g.level=Level{high_ferry=-1}
    d:Trace_Layout
    switch id {
    case 1:
        build(&g.level,[]Row{{0,580,490,64,0,1},{490,510,790,0,0,0}})
        trace_room_channel(&d,0,{376,519,103,64},{180,527,42,48},
            {251,508,26,64},{735,265,31,245})
    case 2:
        build(&g.level,[]Row{{0,580,600,80,0,1},{600,540,680,0,0,0}})
        trace_room_channel(&d,0,{468,515,126,71},{145,527,43,48},
            {285,411,38,58},{834,268,34,272})
    case 3:
        build(&g.level,[]Row{{0,580,515,70,0,1},{515,523,765,0,0,0}})
        trace_room_channel(&d,0,{394,518,102,67},{207,527,43,48},
            {345,509,20,68},{704,278,31,245},160)
    case 4:
        // Start between two real hazards. Each take crosses both sensors
        // in the middle; only its matching channel can open that gate.
        build(&g.level,[]Row{{225,580,480,74,0,1},{55,580,165,90,0,0},
            {705,520,575,0,0,0}})
        trace_room_channel(&d,0,{165,522,76,64},{313,524,34,49},
            {501,515,23,65},{870,276,28,244})
        trace_room_channel(&d,1,{580,519,89,66},{453,524,36,49},
            {592,517,22,62},{1010,270,31,250})
    case 5:
        build(&g.level,[]Row{{0,580,580,64,0,1},{580,440,700,0,0,0}})
        trace_room_channel(&d,0,{463,517,85,67},{474,475,38,44},
            {301,518,23,56},{816,210,30,230})
    case 6:
        build(&g.level,[]Row{{192,580,1088,0,0,1}})
        // A closeable lower door and a genuinely different zigzag stair.
        // The shallow bottom shelf leaves room to walk underneath.
        trace_room_slab(&g.level,{445,514,76,16})
        trace_room_slab(&g.level,{273,445,111,16})
        trace_room_slab(&g.level,{461,371,74,17})
        l:=&g.level
        l.tiles[l.count]={{0,580,192,200},0,0,83,false}
        l.count+=1
        trace_room_channel(&d,0,{104,516,93,70},{257,524,38,50},
            {218,515,18,58},{548,310,42,270})
    case 7:
        build(&g.level,[]Row{{0,580,625,170,0,1},{625,514,655,0,0,0}})
        trace_room_channel(&d,0,{401,501,197,85},{177,524,43,50},
            {301,397,41,72},{857,251,31,263})
    }
    spawn(g)
    trace_init(g,d)
    return true
}

trace_room_channel :: proc(d:^Trace_Layout,ch:int,zone,button,sensor,gate:Rect,ticks:=0) {
    assert(ch>=0 && ch<TRACE_CHANNELS)
    d.zones[d.zone_count]={zone,ch}
    d.buttons[d.button_count]={button,ch}
    d.sensors[d.sensor_count]={sensor,ch}
    d.gates[d.gate_count]={gate,ch,ticks,ticks==0}
    d.zone_count+=1
    d.button_count+=1
    d.sensor_count+=1
    d.gate_count+=1
}

trace_room_slab :: proc(l:^Level,b:Rect) {
    assert(l.count<MAX_TILES)
    l.tiles[l.count]=Tile{box=b,base=b.x}
    l.count+=1
}
