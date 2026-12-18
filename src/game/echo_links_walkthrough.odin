package game

import "core:fmt"

verify_echo_links_rooms :: proc() {
    l:=new(Pack_Layout)
    g:=new(Game)
    s:=new(Pack_Session)
    proof:=new(Editor_Proof)
    defer free(l)
    defer free(g)
    defer free(s)
    defer free(proof)
    echo_links_pack(l)
    envelope,ok:=pack_encode(l)
    defer delete(envelope)
    assert(ok && string(envelope[:4])=="RPK2" && pack_decode(envelope,l))
    assert(pack_session_open(s,l,true,false) && pack_launch_room(g,s,0,false))
    for i in 0..<ECHO_LINKS_ROOMS {
        assert(s.index==i && g.pack==s && s.layout.rooms[i].board.mix)
        board:=&s.layout.rooms[i].board
        proof.len=0
        assert(echo_links_walkthrough(g,i,trace=proof))
        assert(s.cleared[i] && s.portal && g.finished_run && proof.len==g.ticks)
        assert(editor_replay(board,proof.tape[:proof.len],editor_checksum(board)))
        fmt.println("PASS Vệt & Máy #",i+7,":",pack_room_name(&s.layout.rooms[i]),"real portal/workshop replay",g.ticks,"ticks")
        pack_advance(g)
    }
    assert(pack_complete(s) && g.mode==.Won)
    proof.len=0
    assert(pack_launch_room(g,s,5,true) && echo_links_walkthrough(g,5,true,proof))
    board:=&s.layout.rooms[5].board
    assert(editor_replay(board,proof.tape[:proof.len],editor_checksum(board)))
    fmt.println("PASS Vệt & Máy #12 separate dry cable route:",g.ticks,"active ticks / Workshop V9 proof")
    echo_links_negatives(g,s)
}

echo_links_walkthrough :: proc(g:^Game,i:int,alternate:=false,trace:^Editor_Proof=nil)->bool {
    assert(g.mode==.Play && g.pack!=nil && g.pack.index==i)
    p:=Sample_Walk{g,trace}
    switch i {
    case 0:
        echo_death(&p,1,0,.Thorns)
        echo_play(&p,0)
        echo_open(&p,0)
        echo_jump_body(&p,0,512,sample_tile(g,8,9))
        echo_through(&p,0)
        lien_board(&p,0)
        lien_ride(&p,0,false,134)
        sample_walk_to(&p,1115)
        sample_settle(&p,sample_tile(g,17,9))
    case 1:
        echo_flume(&p)
    case 2:
        echo_sync(&p,false)
    case 3:
        echo_updraft(&p)
        assert(trace_room_track_touches(g,0,0))
        echo_play(&p,0)
        echo_open(&p,0)
        sample_walk_to(&p,447)
        sample_leap(&p,636,sample_tile(g,10,9))
        assert(g.serial==1)
        echo_through(&p,0)
    case 4:
        echo_footing(&p)
    case 5:
        echo_death(&p,1,0,.Thorns)
        echo_play(&p,0)
        echo_open(&p,0)
        echo_jump_body(&p,0,347,sample_tile(g,5,9))
        echo_through(&p,0)
        if alternate {
            lien_board(&p,0)
            lien_ride(&p,0,false,192,dry=true)
            sample_walk_to(&p,1115)
            sample_settle(&p,sample_tile(g,17,10))
        } else {
            lien_pool(&p,1055,sample_tile(g,16,10))
            assert(g.cable.event_seq==0)
        }
    case 6:
        echo_frequency(&p)
    case:
        return false
    }
    sample_goal(&p)
    return g.finished_run && g.mode==.Review && g.pack.portal && g.pack.last.reached
}

echo_death :: proc(p:^Sample_Walk,axis:f32,ch:int,reason:Death_Kind) {
    g:=p.g
    n,echoes:=g.serial,g.count
    for _ in 0..<380 {
        if g.serial!=n { break }
        sample_input(p,{axis=axis})
    }
    if g.serial!=n+1 || g.count!=echoes+1 || g.death_kind!=reason || g.trace.tracks[ch].state!=.Ready {
        fmt.println("Vệt & Máy marked death",g.pack.index+1,"pose",g.hero.body,"kind",g.death_kind,
           "count",g.count,"t",g.ticks,"track",g.trace.tracks[ch].state)
        assert(false)
    }
    assert(g.rewinds==g.serial && !g.finished_run)
}

echo_console_x :: proc(g:^Game,ch:int) -> f32 {
    for b in g.trace.layout.buttons[:g.trace.layout.button_count] {
        if b.channel==ch { return b.box.x }
    }
    assert(false)
    return 0
}

echo_play :: proc(p:^Sample_Walk,ch:int) {
    g:=p.g
    sample_walk_to(p,echo_console_x(g,ch))
    near:=trace_button_near(g,g.hero.body,true)
    assert(near>=0 && g.trace.layout.buttons[near].channel==ch && g.trace.tracks[ch].state==.Ready)
    sample_input(p,{action=true})
    assert(g.trace.tracks[ch].state==.Playing)
}

echo_open :: proc(p:^Sample_Walk,n:int) {
    g:=p.g
    for _ in 0..<TRACE_POSES+1 {
        if g.trace.open[n] { return }
        sample_input(p,{})
    }
    fmt.println("Vệt & Máy optical sensor missed",g.pack.index+1,"t",g.ticks,"hits",g.trace.sensor_hits)
    assert(false)
}

echo_through :: proc(p:^Sample_Walk,n:int) {
    g:=p.g
    gate:=g.trace.layout.gates[n].box
    assert(g.trace.open[n])
    sample_walk_to(p,gate.x+gate.width+5)
    assert(g.serial==g.count && g.hero.body.x>=gate.x+gate.width)
}

echo_jump_body :: proc(p:^Sample_Walk,n:int,x:f32,tile:int) {
    e:=p.g.bodies[n].box
    sample_walk_to(p,e.x-73)
    sample_leap(p,x,tile)
}

echo_flume :: proc(p:^Sample_Walk) {
    g:=p.g
    valve:=g.water.layout.valves[0].box
    sample_walk_to(p,valve.x)
    before:=water_surface(g,0)
    assert(water_valve_near(g,g.hero.body)==0)
    sample_input(p,{action=true})
    for _ in 0..<145 {
        if g.water.depth[0]==g.water.target[0] { break }
        sample_input(p,{})
    }
    assert(g.water.open[0] && water_surface(g,0)==before-96 && sample_water_marker(g,.Valve))
    n:=g.serial
    for _ in 0..<155 {
        if water_head_under(g,g.hero.body) { break }
        sample_input(p,{axis=1})
    }
    assert(water_head_under(g,g.hero.body) && g.water.air<WATER_AIR_TICKS && g.serial==n)
    x:=g.hero.body.x
    for _ in 0..<12 { sample_input(p,{}) }
    assert(g.hero.body.x>x+10 && water_head_under(g,g.hero.body) && g.serial==n)
    echo_death(p,1,0,.Thorns)
    if !trace_room_track_touches(g,0,0) {
        t:=&g.trace.tracks[0]
        fmt.println("Flume no sensor",g.trace.layout.sensors[0].box,t.samples[0].pos,t.samples[t.count-1].pos)
    }
    assert(trace_room_track_touches(g,0,0) && !g.trace.open[0] && g.water.open[0])
    echo_play(p,0)
    echo_open(p,0)
    sample_walk_to(p,216)
    for t in 0..<350 {
        if g.hero.body.x>=748 { break }
        sample_input(p,{axis=1,jump=t==0,held=true})
    }
    sample_settle(p,sample_tile(g,11,9))
    assert(g.serial==1 && g.water.air==WATER_AIR_TICKS)
    echo_through(p,0)
}

echo_sync :: proc(p:^Sample_Walk,miss:bool) {
    g:=p.g
    echo_death(p,1,0,.Thorns)
    sample_walk_to(p,echo_console_x(g,0))
    t:=&g.trace.tracks[0]
    sensor:=g.trace.layout.sensors[0].box
    first:=-1
    for f,i in t.samples[:t.count] {
        if overlap(trace_box(f),sensor) { first=i; break }
    }
    assert(first>=0)
    period:=g.rhythm.layout.groups[0].period
    // Use the same recording in both cases. Only when the player presses E
    // changes; no clock, timer, gate or player position is written.
    desired:=124 if miss else 304
    for _ in 0..<period {
        if (rhythm_phase(g,0)+first)%period==desired { break }
        sample_input(p,{})
    }
    assert((rhythm_phase(g,0)+first)%period==desired)
    echo_play(p,0)
    echo_open(p,0)
    before:=g.trace.until[0]-g.ticks
    echo_jump_body(p,0,452,sample_tile(g,7,9))
    echo_through(p,0)
    r:=g.rhythm.layout.shutters[1].box
    sample_walk_to(p,r.x-PW-1)
    blocked:=0
    for _ in 0..<70 {
        if g.hero.body.x>r.x+r.width+4 { break }
        x:=g.hero.body.x
        sample_input(p,{axis=1})
        if g.rhythm.shutter_live[1] && abs(g.hero.body.x-x)<0.01 { blocked+=1 }
        if miss && blocked>=12 { break }
    }
    if miss {
        assert(blocked>=12 && !g.finished_run && g.hero.body.x<r.x)
    } else {
        optical_left:=g.trace.until[0]-g.ticks
        rhythm_left:=period-rhythm_phase(g,0)
        assert(g.trace.open[0] && !g.rhythm.shutter_live[1] && optical_left>=16 && rhythm_left>=16)
        fmt.println("Vệt & Máy #9 alignment: optical window",before,"ticks; remaining shared window",min(optical_left,rhythm_left),"active ticks")
        assert(blocked==0 && g.hero.body.x>r.x+r.width)
    }
}

echo_updraft :: proc(p:^Sample_Walk) {
    g:=p.g
    sample_walk_to(p,241)
    low:=g.hero.body.y
    peak:=low
    for t in 0..<170 {
        sample_input(p,{axis=sample_axis(g,536) if t>=45 else 0,jump=t==0,held=true})
        peak=min(peak,g.hero.body.y)
        if g.count>0 { break }
    }
    if g.count==0 { echo_death(p,1,0,.Thorns) }
    assert(g.count==1 && g.death_kind==.Thorns && g.trace.tracks[0].state==.Ready)
    fmt.println("Vệt & Máy updraft: grounded",low,"peak",peak,"sensor y",g.trace.layout.sensors[0].box.y)
}

echo_stairs :: proc(p:^Sample_Walk) {
    g:=p.g
    sample_walk_to(p,190)
    sample_leap(p,272,sample_tile(g,4,8))
    sample_leap(p,347,sample_tile(g,5,7))
}

echo_foot_grip :: proc(p:^Sample_Walk,should_grip:bool) {
    g:=p.g
    r:=g.cable.layout.rails[0]
    for t in 0..<155 {
        if cable_attach_index(g)==0 && g.hero.ground==GROUND_AIR { break }
        sample_input(p,{axis=1,jump=t==0,held=true})
        if g.count>int(should_grip) { break }
    }
    if should_grip {
        assert(cable_attach_index(g)==0 && g.hero.ground==GROUND_AIR)
        sample_input(p,{action=true,held=true})
        assert(cable_rider(g) && g.hero.body.y<=r.start.y+26)
    } else {
        assert(cable_attach_index(g)<0 && !cable_rider(g) && !g.finished_run)
    }
}

echo_footing :: proc(p:^Sample_Walk) {
    g:=p.g
    echo_stairs(p)
    sample_walk_to(p,421)
    assert(device_belt_rider(g,g.hero)<-1)
    sample_input(p,{action=true})
    assert(g.count==1 && g.death_kind==.Belt && g.trace.tracks[0].state==.Ready)
    echo_play(p,0)
    echo_open(p,0)
    echo_stairs(p)
    e:=g.bodies[0]
    sample_walk_to(p,e.box.x-56)
    sample_leap(p,e.box.x+4,ECHO_BASE)
    assert(g.bodies[0].number==1 && g.hero.ground==ECHO_BASE && g.trace.latched[0] && sample_device_marker(g,.First_Carry))
    echo_foot_grip(p,true)
    lien_ride(p,0,false,193)
    sample_walk_to(p,1116)
    sample_settle(p,sample_tile(g,17,7))
}

echo_frequency :: proc(p:^Sample_Walk) {
    g:=p.g
    sample_walk_to(p,523)
    echo_death(p,-1,0,.Thorns)
    assert(trace_room_track_touches(g,0,1) && !g.trace.open[0] && !g.trace.open[1])
    echo_play(p,0)
    echo_open(p,0)
    for _ in 0..<TRACE_POSES { if g.trace.tracks[0].state==.Spent { break }; sample_input(p,{}) }
    assert(g.trace.tracks[0].state==.Spent && g.trace.sensor_hits[0]==1 && g.trace.sensor_hits[1]==0 && !g.trace.open[1])
    // The first, real playback visibly crossed B but did not energize it.
    // The B console, death marker, and retry path all remain reachable.
    echo_death(p,1,1,.Thorns)
    assert(g.count==2 && g.bodies[0].number==1 && g.bodies[1].number==2)
    echo_play(p,1)
    echo_open(p,1)
    assert(g.trace.latched[0] && g.trace.latched[1] && g.trace.sensor_hits[0]==1 && g.trace.sensor_hits[1]==1)
    echo_jump_body(p,1,678,sample_tile(g,10,9))
    echo_through(p,0)
    echo_through(p,1)
    lien_board(p,0)
    lien_ride(p,0,false,128)
    sample_walk_to(p,1172)
    sample_settle(p,sample_tile(g,18,9))
}

echo_links_negatives :: proc(g:^Game,s:^Pack_Session) {
    assert(pack_launch_room(g,s,0,true))
    p:=Sample_Walk{g,nil}
    echo_death(&p,1,0,.Thorns)
    echo_jump_body(&p,0,512,sample_tile(g,8,9))
    gate:=g.trace.layout.gates[0].box
    for _ in 0..<120 { sample_input(&p,{axis=1}) }
    assert(abs(g.hero.body.x+PW-gate.x)<0.02 && !g.trace.open[0] && !g.finished_run && cable_attach_index(g)<0)
    fmt.println("PASS Vệt & Máy #7 counterfactual: no playback, gate physically prevents reaching cable")

    assert(pack_launch_room(g,s,2,true))
    echo_sync(&p,true)
    fmt.println("PASS Vệt & Máy #9 counterfactual: same valid light recording, wrong Rhythm phase physically delays crossing")

    no_wind:=s.layout.rooms[3].board
    for &c,i in no_wind.cells {
        if c==.Wind { c=.Empty; no_wind.device_tune[i]=0 }
    }
    assert(pack_launch_room(g,s,3,true) && editor_room_load(g,&no_wind))
    echo_updraft(&p)
    assert(!trace_room_track_touches(g,0,0))
    echo_play(&p,0)
    for _ in 0..<TRACE_POSES+1 { sample_input(&p,{}) }
    assert(g.trace.tracks[0].state==.Spent && !g.trace.open[0] && g.trace.sensor_hits[0]==0)
    fmt.println("PASS Vệt & Máy #10 counterfactual: same real jump and death, no wind ⇒ no high sensor or clear")

    assert(pack_launch_room(g,s,4,true))
    echo_stairs(&p)
    sample_walk_to(&p,474)
    echo_foot_grip(&p,false)
    fmt.println("PASS Vệt & Máy #11 counterfactual: firing jump at the same marked edge without solid echo cannot reach cable")
}
