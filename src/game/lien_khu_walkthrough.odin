package game

import "core:fmt"

verify_lien_khu_rooms :: proc() {
    l:=new(Pack_Layout)
    s:=new(Pack_Session)
    g:=new(Game)
    proof:=new(Editor_Proof)
    defer free(proof)
    defer free(l)
    defer free(s)
    defer free(g)
    lien_khu_pack(l)
    envelope,ok:=pack_encode(l)
    defer delete(envelope)
    assert(ok && pack_decode(envelope,l))
    assert(pack_session_open(s,l,true,false) && s.district)
    assert(pack_launch_room(g,s,0,false))
    for i in 0..<LIEN_KHU_ROOMS {
        assert(s.index==i && g.pack==s)
        board:=&s.layout.rooms[i].board
        assert(board.mix)
        proof.len=0
        assert(lien_khu_walkthrough(g,i,trace=proof) && s.cleared[i] && s.portal)
        assert(proof.len==g.ticks && editor_replay(board,proof.tape[:proof.len],editor_checksum(board)))
        fmt.println("PASS Liên Khu #",i+7,":",pack_room_name(&s.layout.rooms[i]),"real portal / ticks",g.ticks)
        pack_advance(g)
    }
    assert(pack_complete(s) && g.mode==.Won)
    assert(pack_launch_room(g,s,5,true))
    assert(lien_khu_walkthrough(g,5,true))
    fmt.println("PASS Liên Khu #12 dry branch: dry rail and underwater route are both real clears")
    assert(pack_launch_room(g,s,6,true))
    assert(lien_khu_walkthrough(g,6,true))
    fmt.println("PASS Liên Khu #13 rescue: wrong switch, safe lower dock, real E correction, alternate second cable")
    lien_khu_negatives(g,s)
}

lien_khu_walkthrough :: proc(g:^Game,i:int,alternate:=false,trace:^Editor_Proof=nil)->bool {
    assert(g.mode==.Play && g.pack!=nil && g.pack.index==i)
    p:=Sample_Walk{g,trace}
    switch i {
    case 0:
        lien_wind_grip(&p,0,455)
        lien_ride(&p,0,false,173)
        sample_walk_to(&p,988)
        sample_settle(&p,sample_tile(g,15,8))
    case 1:
        lien_board(&p,0)
        lien_ride(&p,0,false,147)
        lien_pool(&p,947,sample_tile(g,15,8))
        assert(g.count==0)
    case 2:
        lien_belt_echo(&p)
        lien_shutter(&p,0,true)
        assert(g.count==1 && !g.rhythm.braked[0] && sample_device_marker(g,.First_Carry))
    case 3:
        lien_board(&p,0)
        lien_ride(&p,0,false,117)
        sample_walk_to(&p,463)
        sample_settle(&p,sample_tile(g,7,9))
        lien_valve(&p)
        sample_walk_to(&p,926,true)
        sample_settle(&p,sample_tile(g,14,7))
        assert(g.water.open[0] && sample_water_marker(g,.Valve))
        lien_echo_brake(&p)
    case 4:
        lien_phase_arrival(&p,true)
        sample_walk_to(&p,605)
        sample_leap(&p,798,sample_tile(g,13,8))
    case 5:
        if alternate {
            lien_board(&p,0)
            lien_ride(&p,0,false,189,dry=true)
            sample_walk_to(&p,1079)
            sample_settle(&p,sample_tile(g,16,8))
            assert(g.water.air==WATER_AIR_TICKS && !water_head_under(g,g.hero.body))
        } else {
            lien_pool(&p,997,sample_tile(g,15,8))
            assert(!cable_rider(g) && g.cable.event_seq==0)
        }
    case 6:
        lien_finale(&p,alternate)
    case:
        return false
    }
    sample_goal(&p)
    return g.finished_run && g.mode==.Review && g.pack.portal && g.pack.last.reached
}

lien_wind_grip :: proc(p:^Sample_Walk,n:int,launch:f32) {
    g:=p.g
    r:=g.cable.layout.rails[n]
    sample_walk_to(p,launch)
    assert(g.hero.ground>=0 && g.hero.body.y-r.start.y>130)
    for t in 0..<155 {
        if cable_attach_index(g)==n && g.hero.ground==GROUND_AIR { break }
        sample_input(p,{axis=sample_axis(g,r.start.x-PW/2) if t>=18 else 0,jump=t==0,held=true})
    }
    assert(g.hero.ground==GROUND_AIR && cable_attach_index(g)==n)
    sample_input(p,{action=true,held=true})
    assert(cable_rider(g) && g.cable.trip.rail==n)
}
lien_board :: proc(p:^Sample_Walk,n:int) {
    g:=p.g
    r:=g.cable.layout.rails[n]
    sample_walk_to(p,r.start.x-PW/2)
    assert(cable_attach_index(g)==n)
    sample_input(p,{action=true})
    assert(cable_rider(g) && g.cable.trip.rail==n)
}
lien_ride :: proc(p:^Sample_Walk,n:int,alt:bool,release:int,jump:=false,dry:=false) {
    g:=p.g
    assert(cable_rider(g) && g.cable.trip.rail==n && g.cable.trip.alternate==alt)
    for _ in 0..<CABLE_MAX_TICKS {
        if !cable_rider(g) || g.cable.trip.progress>=release { break }
        if dry { assert(!water_head_under(g,g.hero.body) && g.water.air==WATER_AIR_TICKS) }
        sample_input(p,{})
    }
    if !cable_rider(g) || g.cable.trip.progress<release {
        fmt.println("Liên Khu rail blocked before release",g.cable.trip,g.hero.body,"t",g.ticks)
        assert(false)
    }
    sample_input(p,{action=!jump,jump=jump,held=jump})
    e,ok:=cable_event(g,g.cable.event_seq)
    assert(!cable_rider(g) && ok && e.kind==.Release && e.index==n)
}

lien_pool :: proc(p:^Sample_Walk,beyond:f32,bank:int) {
    g:=p.g
    serial:=g.serial
    deep:=false
    for _ in 0..<285 {
        if water_head_under(g,g.hero.body) { deep=true; break }
        assert(g.mode==.Play && g.serial==serial)
        sample_input(p,{axis=1})
    }
    assert(deep && g.water.layout.basins[0].current.x>0 && g.water.air<WATER_AIR_TICKS)
    before:=g.hero.body.x
    for _ in 0..<5 { sample_input(p,{}) }
    assert(g.hero.body.x>before+2)
    sample_walk_to(p,beyond,true)
    sample_settle(p,bank)
    assert(!water_head_under(g,g.hero.body) && g.water.air==WATER_AIR_TICKS && g.serial==serial)
}

lien_belt_echo :: proc(p:^Sample_Walk) {
    g:=p.g
    sample_walk_to(p,504)
    assert(device_belt_rider(g,g.hero)< -1)
    sample_input(p,{action=true})
    assert(g.rewinds==1 && g.count==1 && g.death_kind==.Belt)
    e:=g.bodies[0].box
    belt:=g.level.tiles[g.devices.layout.belts[0].tile].box
    dest:=belt.x+belt.width-PW
    for _ in 0..<650 {
        if abs(g.bodies[0].box.x-dest)<0.04 { break }
        sample_input(p,{axis=sample_axis(g,773)})
    }
    assert(abs(g.bodies[0].box.x-dest)<0.04 && g.bodies[0].box.x>e.x+180)
    sample_walk_to(p,774)
    sample_leap(p,dest+4,ECHO_BASE)
    assert(g.bodies[0].number==1)
    sample_leap(p,915,sample_tile(g,14,7))
}

lien_shutter :: proc(p:^Sample_Walk,n:int,close_first:bool) {
    g:=p.g
    gate:=g.rhythm.layout.shutters[n].box
    sample_walk_to(p,gate.x-PW-14)
    if close_first {
        for _ in 0..<1200 {
            if g.rhythm.shutter_live[n] { break }
            sample_input(p,{})
        }
        assert(g.rhythm.shutter_live[n])
    }
    blocked:=0
    for _ in 0..<1400 {
        if g.hero.body.x>gate.x+gate.width+7 { break }
        before:=g.hero.body.x
        sample_input(p,{axis=1})
        if abs(before-g.hero.body.x)<0.01 && g.rhythm.shutter_live[n] { blocked+=1 }
    }
    assert(g.hero.body.x>gate.x+gate.width+7 && (blocked>0)==close_first)
}

lien_valve :: proc(p:^Sample_Walk) {
    g:=p.g
    before:=water_surface(g,0)
    assert(water_valve_near(g,g.hero.body)==0)
    sample_input(p,{action=true})
    for _ in 0..<360 {
        if g.water.depth[0]==g.water.target[0] { break }
        sample_input(p,{})
    }
    assert(g.water.open[0] && water_surface(g,0)<before-100)
}

lien_echo_brake :: proc(p:^Sample_Walk) {
    g:=p.g
    for _ in 0..<620 { sample_input(p,{}) }
    sample_walk_to(p,974)
    assert(rhythm_brake_near(g,g.hero.body)==0)
    for _ in 0..<640 {
        phase:=rhythm_phase(g,0)
        if phase>=181 && phase<=330 && !g.rhythm.shutter_live[0] { break }
        sample_input(p,{})
    }
    assert(!g.rhythm.shutter_live[0])
    sample_input(p,{action=true})
    assert(g.count==1 && g.rewinds==1 && g.death_kind==.Rhythm)
    sample_input(p,{})
    frozen:=g.rhythm.clock[0]
    assert(g.rhythm.braked[0] && !g.rhythm.shutter_live[0])
    sample_walk_to(p,g.bodies[0].box.x-45)
    sample_leap(p,1035,sample_tile(g,16,7))
    lien_shutter(p,0,false)
    assert(g.rhythm.braked[0] && g.rhythm.clock[0]==frozen && g.bodies[0].number==1)
}

lien_phase_arrival :: proc(p:^Sample_Walk,correct:bool) {
    g:=p.g
    grip:=g.cable.layout.rails[0].start.x-PW/2
    sample_walk_to(p,grip)
    offset:=430 if correct else 130
    for _ in 0..<600 {
        if rhythm_phase(g,0)==offset { break }
        sample_input(p,{})
    }
    assert(rhythm_phase(g,0)==offset)
    lien_board(p,0)
    lien_ride(p,0,false,146)
    if correct {
        sample_walk_to(p,582)
        sample_settle(p,RHYTHM_BASE+MAX_RHYTHM_SHUTTERS)
        assert(g.rhythm.platform_live[0] && g.count==0)
    } else {
        for _ in 0..<150 {
            if g.count>0 { break }
            sample_input(p,{axis=sample_axis(g,585),held=true})
        }
        assert(g.count==1 && !g.finished_run && g.death_kind==.Void)
    }
}

lien_flip :: proc(p:^Sample_Walk,i:int,on:bool) {
    g:=p.g
    link:=g.cable.layout.switches[i]
    sample_walk_to(p,link.box.x+link.box.width*0.5-PW/2)
    sample_input(p,{action=true})
    e,ok:=cable_event(g,g.cable.event_seq)
    assert(cable_branch(g,link.group)==on && ok && e.kind==.Switch && e.index==i)
}

lien_finale :: proc(p:^Sample_Walk,wrong:bool) {
    g:=p.g
    lien_flip(p,0,true)
    if wrong {
        sample_input(p,{})
        lien_flip(p,0,false)
    }
    lien_wind_grip(p,0,261)
    lien_ride(p,0,!wrong,147)
    if wrong {
        sample_walk_to(p,734)
        sample_settle(p,sample_tile(g,11,9))
        lien_flip(p,1,true)
        lien_board(p,1)
        lien_ride(p,1,true,160)
        sample_walk_to(p,1062)
        sample_settle(p,sample_tile(g,16,7))
    } else {
        sample_walk_to(p,725)
        sample_settle(p,RHYTHM_BASE+MAX_RHYTHM_SHUTTERS)
        sample_walk_to(p,747)
        sample_leap(p,924,sample_tile(g,14,7))
    }
    assert(g.count==0)
}

lien_khu_negatives :: proc(g:^Game,s:^Pack_Session) {
    // Same shape and actual normal held jump, only remove wind from a
    // disposable authored COPY. It cannot get within E's height margin.
    still:=s.layout.rooms[0].board
    for cell,i in still.cells {
        if cell==.Wind { still.cells[i],still.device_tune[i]=.Empty,0 }
    }
    g^=Game{practice=true}
    load_room(g,0)
    assert(editor_room_load(g,&still) && g.devices.layout.wind_count==0)
    p:=Sample_Walk{g,nil}
    sample_walk_to(&p,455)
    rail:=g.cable.layout.rails[0]
    min_y:=g.hero.body.y
    for t in 0..<145 {
        sample_input(&p,{axis=sample_axis(g,rail.start.x-PW/2) if t>=18 else 0,jump=t==0,held=true,action=t>20})
        min_y=min(min_y,g.hero.body.y)
    }
    assert(min_y>rail.start.y+26 && g.cable.event_seq==0 && g.serial==0 && !g.finished_run)

    assert(pack_launch_room(g,s,1,true))
    sample_walk_to(&p,242)
    crossed_wet:=false
    for t in 0..<180 {
        if g.serial>0 { break }
        sample_input(&p,{axis=1,held=true,jump=t==0})
        crossed_wet=crossed_wet || water_foot_basin(g,g.hero.body)>=0
    }
    assert(g.death_kind==.Void && g.serial==1 && g.cable.event_seq==0 && !crossed_wet && !g.finished_run)

    assert(pack_launch_room(g,s,4,true))
    lien_phase_arrival(&p,false)
    assert(pack_launch_room(g,s,2,true))
    // Same room, same wall: the belt alone supplies no extra jump height.
    sample_walk_to(&p,802)
    high:=g.hero.body.y+PH
    for t in 0..<99 {
        sample_input(&p,{axis=1,held=true,jump=t==0})
        high=min(high,g.hero.body.y+PH)
    }
    assert(high>g.level.tiles[sample_tile(g,14,7)].box.y && !g.finished_run && g.count==0)
    assert(pack_launch_room(g,s,3,true))
    lien_board(&p,0)
    lien_ride(&p,0,false,117)
    sample_walk_to(&p,471)
    for _ in 0..<390 {
        if g.serial>0 { break }
        sample_input(&p,{axis=1,held=true})
    }
    assert(!g.finished_run && !g.water.open[0] && !g.rhythm.braked[0])
    assert(g.hero.body.x<885 || g.serial>0)
    fmt.println("PASS Liên Khu negatives: no wind cannot reach grip, no cable cannot reach stream, absent phase misses, no echo cannot climb, low water cannot reach brake")
}
