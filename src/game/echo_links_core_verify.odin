package game

import "core:fmt"

// Uses the existing valve and rhythm fixtures, but puts a reachable, ready
// optical console between them before going through the real fixed step.
echo_links_fixture :: proc(g:^Game) {
    mixed_fixture(g)
    l:Trace_Layout
    l.zone_count,l.button_count,l.sensor_count,l.gate_count=1,1,1,1
    l.zones[0]={{145,370,72,110},0}
    l.buttons[0]={{190,487,24,45},0}
    l.sensors[0]={{285,487,24,45},0}
    l.gates[0]={{430,450,20,110},0,8,false}
    trace_init(g,l)
    g.hero.body.x=202-PW/2
    g.trace.tracks[0].state,g.trace.tracks[0].count=.Ready,2
    g.trace.tracks[0].samples[0]={{282,495},1}
    g.trace.tracks[0].samples[1]={{288,495},1}
}

verify_echo_links_core :: proc() {
    g:Game
    echo_links_fixture(&g)
    choice:=mixed_pick(&g)
    step(&g,{action=true})
    assert(g.trace.tracks[0].state==.Playing, "nearest Ready optical console must win this E")
    assert(g.trace.open[0] && !g.water.open[0] && !g.rhythm.flipped[1])
    assert(g.mixed.count==1 && g.mixed.last.kind==choice.kind)
    fmt.println("PASS R17 E activates only the displayed Ready optical console")
}

// Public fixture generation exports only a new manifest; this room has no
// special runtime. It can be opened through the ordinary --pack FILE entry.
echo_overlap_layout :: proc(l:^Pack_Layout) {
    l^={}
    l.count=1
    assert(pack_name_set(&l.name,&l.name_len,"Thử buông và phát"))
    r:=&l.rooms[0]
    assert(pack_name_set(&r.name,&r.name_len,"Release then play"))
    r.meta=editor_default_metadata()
    r.board=sample_board(1,8,18,8)
    b:=&r.board
    b.mix=true
    sample_row(b,9,0,19,.Solid)
    sample_row(b,8,7,7,.Thorns)
    assert(editor_trace_zone_put(b,0,lien_cell(7,8),lien_cell(7,8),160))
    b.trace_channels[0].button=lien_node(5,8)
    b.trace_channels[0].sensor=lien_node(6,8)
    b.trace_channels[0].gate=lien_node(12,8)
    lien_rail(b,0,4,8,6,8,240)
    report:=editor_check(b)
    if report.problem!="" { fmt.println(report.problem) }
    assert(pack_seal(l))
}

verify_echo_overlap :: proc() {
    s:=new(Pack_Session)
    defer free(s)
    echo_overlap_layout(&s.layout)
    g:=new(Game)
    defer free(g)
    r:=new(Run_Recorder)
    defer free(r)
    defer run_close(r)
    g.rec=r
    assert(pack_launch_room(g,s,0,false))
    for _ in 0..<450 {
        step(g,{axis=1})
        if g.mode==.Rewinding { break }
    }
    assert(g.mode==.Rewinding && g.serial==1 && g.count==1 && g.trace.tracks[0].state==.Ready)
    finish_rewind(g)
    for _ in 0..<200 {
        if mixed_pick(g).kind==.Cable_Attach { break }
        step(g,{axis=1})
    }
    assert(mixed_pick(g).kind==.Cable_Attach)
    step(g,{action=true})
    assert(cable_rider(g))
    for _ in 0..<190 {
        if mixed_center(g.hero.body).x>=327 { break }
        step(g,{})
    }
    assert(cable_rider(g) && mixed_rect_in_reach(mixed_center(g.hero.body),g.trace.layout.buttons[0].box))
    before:=mixed_pick(g)
    assert(before.kind==.Cable_Release && before.mask==u16(1)<<uint(Mixed_Kind.Cable_Release))
    released:=g.ticks+1
    step(g,{action=true})
    assert(!cable_rider(g) && g.trace.tracks[0].state==.Ready && g.mixed.last.tick==released)
    // One input edge, then active ticks while physical key remains down;
    // the frontend harness supplies real held/key-up events for this case.
    n:=g.mixed.count
    for _ in 0..<55 {
        step(g,{})
        assert(g.mixed.count==n && g.trace.tracks[0].state==.Ready && !g.trace.open[0])
    }
    after:=mixed_pick(g)
    assert(after.kind==.Trace_Console)
    step(g,{action=true})
    assert(g.mixed.count==n+1 && g.trace.tracks[0].state==.Playing && g.mixed.last.kind==after.kind)
    for _ in 0..<TRACE_POSES {
        if g.trace.open[0] { break }
        step(g,{})
    }
    assert(g.trace.open[0] && g.trace.sensor_hits[0]==1)
    jump:=-90
    for i:=0; i<600 && g.mode==.Play; i+=1 {
        takeoff:=jump<0 && mixed_center(g.hero.body).x>=369
        if takeoff { jump=i }
        step(g,{axis=1,jump=takeoff,held=i-jump<45})
    }
    if g.mode!=.Review {
        fmt.printf("Optical overlap diagnostic: mode=%v body=%v deaths=%d gate=%v\n",g.mode,g.hero.body,g.serial,g.trace.open[0])
    }
    assert(g.mode==.Review && s.last.reached && g.serial==1 && r.tape.valid && rt_replay_verify(&r.tape))
    fmt.printf("PASS R17 real mount, exclusive release at tick %d, fresh optical edge, exact portal replay %016x\n",released,r.tape.verify)
}

verify_echo_links_boundaries :: proc() {
    g:Game
    echo_links_fixture(&g)
    g.hero.body.x=184-PW/2
    assert(mixed_pick(&g).kind==.Water_Valve)
    step(&g,{action=true})
    assert(g.water.open[0] && g.trace.tracks[0].state==.Ready && !g.rhythm.flipped[1])
    echo_links_fixture(&g)
    g.hero.body.x=220-PW/2
    assert(mixed_pick(&g).kind==.Rhythm_Switch)
    step(&g,{action=true})
    assert(!g.water.open[0] && g.trace.tracks[0].state==.Ready && g.rhythm.flipped[1])
    echo_links_fixture(&g)
    g.hero.body.x=193-PW/2
    assert(mixed_pick(&g).kind==.Water_Valve) // literal center tie preserves prior kind
    g.water.layout.valve_count,g.rhythm.layout.switch_count=0,0
    g.hero.body.y=510-PH/2
    g.hero.body.x=190-48-PW/2
    assert(mixed_pick(&g).kind==.Trace_Console)
    g.hero.body.x-=0.25
    assert(mixed_pick(&g).kind==.None)
    g.hero.body.x=202-PW/2
    g.trace.tracks[0].state=.Spent
    assert(mixed_pick(&g).kind==.None)

    // Both exact contact cases hold a previously sensor-opened gate through
    // expiry. A mere touching edge (no intersection) is not occupancy.
    for use_echo in ([2]bool{false,true}) {
        echo_links_fixture(&g)
        step(&g,{action=true})
        assert(g.trace.open[0] && g.trace.until[0]==9)
        leaf:=g.trace.layout.gates[0].box
        b:=Rect{leaf.x-0.25,leaf.y+14,PW,PH}
        if use_echo { g.count=1; g.bodies[0].box=b }
        else { g.hero.body=b }
        for g.ticks<9 { step(&g,{}) }
        assert(g.trace.open[0] && g.trace.held[0] && g.rhythm.clock[0]==9)
        if use_echo { g.bodies[0].box.x=leaf.x+leaf.width }
        else { g.hero.body.x=leaf.x+leaf.width }
        step(&g,{})
        assert(!g.trace.open[0] && !g.trace.held[0] && g.rhythm.clock[0]==10)
    }
    fmt.println("PASS R17 left/right/tie/boundary, spent console excluded, independent phase and both live/solid non-interpenetration")
}
