package game

import "core:fmt"

// All proofs feed only 120-Hz player inputs. No hero/echo/device state is set.
verify_cable_rooms :: proc() {
    g:=new(Game)
    defer free(g)
    fast:=0
    for id in 1..=7 {
        launch_cable(g,id,false)
        assert(cable_walkthrough(g,id))
        assert(g.mode==.Review && g.finished_run)
        if id==5 { fast=g.ticks }
        fmt.println("PASS Cable #",id+6,":",cable_title(id),"via actual input")
    }
    launch_cable(g,3,false)
    assert(cable_walkthrough(g,3,true))
    fmt.println("PASS Cable #9 alternate: E switch changed latched rail and actual upper landing")
    launch_cable(g,5,false)
    assert(cable_walkthrough(g,5,true))
    assert(g.ticks>fast+25)
    fmt.println("PASS Cable #11 distinct routes: overhead cable",fast,"ticks; stepped bridge",g.ticks,"ticks")
    launch_cable(g,7,false)
    assert(cable_walkthrough(g,7,true))
    fmt.println("PASS Cable #13 recovery: missed upper branch, walked to lower switch, reconnected without reset")
    cable_proof_negatives(g)
    release_edges:=[2]int{217,231}
    for release in release_edges {
        launch_cable(g,2,false)
        cable_proof_board(g,0,false)
        cable_proof_ride(g,0,release)
        cable_proof_release(g,true)
        cable_proof_land(g,808,1)
    }
    fmt.println("PASS Cable #8 timing tolerance: both early and late jump release safely land")
}

cable_walkthrough :: proc(g:^Game,id:int,alternate:=false)->bool {
    assert(g.mode==.Play && g.cable_id==id)
    switch id {
    case 1:
        cable_proof_board(g,0,false)
        cable_proof_ride(g,0,250)
        cable_proof_release(g,false)
        cable_proof_land(g,761,1)
    case 2:
        cable_proof_board(g,0,false)
        cable_proof_ride(g,0,221)
        before:=g.hero.body.x
        cable_proof_release(g,true)
        step(g,{held=true})
        assert(g.hero.body.x>before && g.hero.vy<0)
        cable_proof_land(g,808,1)
    case 3:
        if alternate { cable_proof_switch(g,0,true) }
        cable_proof_board(g,0,alternate)
        cable_proof_ride(g,0,215)
        cable_proof_release(g,false)
        cable_proof_land(g,750,2 if alternate else 1)
        if alternate { cable_proof_walk(g,892,2); cable_proof_land(g,948,1) }
    case 4:
        cable_proof_selector(g,0)
        echo:=g.bodies[0]
        cable_proof_walk(g,echo.box.x-40,0)
        cable_proof_hop(g,217,0)
        cable_proof_board(g,0,true)
        cable_proof_ride(g,0,213)
        cable_proof_release(g,false)
        cable_proof_land(g,786,2)
        assert(g.count==1 && g.bodies[0]==echo && g.cable.held[0] && !g.cable.manual[0])
        cable_proof_walk(g,813,2)
        cable_proof_hop(g,937,3)
    case 5:
        if alternate {
            cable_proof_walk(g,226,0)
            cable_proof_hop(g,338,1)
            cable_proof_walk(g,854,1)
            cable_proof_hop(g,957,2)
        } else {
            cable_proof_board(g,0,false)
            cable_proof_ride(g,0,135)
            cable_proof_release(g,false)
            cable_proof_land(g,965,2)
        }
    case 6:
        cable_proof_board(g,0,false)
        cable_proof_ride(g,0,170)
        cable_proof_release(g,false)
        for _ in 0..<120 {
            if g.mode==.Rewinding { break }
            step(g,{axis=1,held=true})
        }
        assert(g.mode==.Rewinding && g.death_kind==.Thorns && g.count==1 && g.rewinds==1)
        echo:=g.bodies[0]
        assert(echo.box.x>620 && echo.box.x<705)
        cable_proof_rewind(g,400)
        cable_proof_six_lower(g)
        cable_proof_walk(g,574,1)
        cable_proof_hop(g,echo.box.x+3,ECHO_BASE)
        assert(g.bodies[0]==echo && g.hero.ground==ECHO_BASE)
        cable_proof_walk(g,echo.box.x+17,ECHO_BASE)
        cable_proof_hop(g,802,2)
        assert(g.count==1 && g.bodies[0]==echo)
    case 7:
        if !alternate { cable_proof_switch(g,0,true) }
        cable_proof_board(g,0,!alternate)
        cable_proof_ride(g,0,204)
        cable_proof_release(g,false)
        if alternate {
            cable_proof_land(g,595,1)
            // Arriving late and even riding the uncorrected lower link
            // lands on the same dock, with the real switch still reachable.
            cable_proof_board(g,1,false)
            cable_proof_ride(g,1,145)
            cable_proof_release(g,false)
            cable_proof_land(g,771,1)
            cable_proof_switch(g,1,true)
            cable_proof_board(g,1,true)
            cable_proof_ride(g,1,157)
            cable_proof_release(g,true)
        } else {
            cable_proof_land(g,643,2)
            cable_proof_board(g,2,false)
            cable_proof_ride(g,2,148)
            cable_proof_release(g,true)
        }
        cable_proof_land(g,1060,3)
    }
    alive:=g.serial
    for _ in 0..<600 {
        if g.mode==.Review { return g.finished_run && g.serial==alive }
        assert(g.mode==.Play && g.serial==alive)
        step(g,{axis=1})
    }
    cable_proof_fail(g,"portal",g.level.portal.x,-1)
    return false
}

cable_proof_six_lower :: proc(g:^Game) {
    cable_proof_board(g,0,false)
    cable_proof_ride(g,0,142)
    cable_proof_release(g,false)
    cable_proof_land(g,558,1)
}

cable_proof_negatives :: proc(g:^Game) {
    // Natural exit on the same cable, at its closest point, cannot climb the
    // ledge. Its upward release is a real mechanic, not an invisible gate.
    launch_cable(g,2,false)
    cable_proof_board(g,0,false)
    for _ in 0..<420 {
        if g.mode!=.Play { break }
        step(g,{axis=1,held=true})
    }
    assert(g.mode==.Rewinding && g.count==1 && !g.finished_run)

    // Without a live echo on the selector, the primary rail actually lands
    // on the lower island and the high portal shelf cannot be reached.
    launch_cable(g,4,false)
    cable_proof_board(g,0,false)
    cable_proof_ride(g,0,213)
    cable_proof_release(g,false)
    cable_proof_land(g,735,1)
    peak:=cable_proof_peak(g,760)
    assert(peak>g.level.tiles[2].box.y && !g.finished_run && !cable_branch(g,0))
    // The first failure is recoverable without death or a mode reset.
    cable_proof_board(g,1,false)
    cable_proof_ride(g,1,195)
    cable_proof_release(g,false)
    cable_proof_land(g,243,0)
    assert(g.count==0 && g.mode==.Play)

    // Earlier, safe dismount alone leaves no usable step. Even a full held
    // jump from the corresponding bank is lower than the exit lip.
    launch_cable(g,6,false)
    cable_proof_six_lower(g)
    cable_proof_walk(g,574,1)
    peak=cable_proof_peak(g,779)
    assert(peak>g.level.tiles[2].box.y && !g.finished_run && g.count<2)
    fmt.println("PASS Cable negatives #8/#10/#12: no upward release, no selector echo, and no retained step cannot clear the required landing")
}

cable_proof_fail :: proc(g:^Game,what:string,x:f32,ground:int) {
    fmt.println("CAB",what,"room",g.cable_id,"mode",g.mode,"ticks",g.ticks,"body",g.hero.body,
        "wanted",x,ground,"ground",g.hero.ground,"vy",g.hero.vy,"rail",g.cable.trip,"deaths",g.serial,g.death_kind)
    assert(false)
}

cable_proof_axis :: proc(g:^Game,x:f32)->f32 {
    if abs(g.hero.body.x-x)<1.7 { return 0 }
    return 1 if g.hero.body.x<x else -1
}

cable_proof_walk :: proc(g:^Game,x:f32,ground:int) {
    serial:=g.serial
    for _ in 0..<380 {
        if g.mode!=.Play || g.serial!=serial { break }
        a:=cable_proof_axis(g,x)
        if a==0 && g.hero.ground==ground { return }
        step(g,{axis=a})
    }
    cable_proof_fail(g,"walk",x,ground)
}

cable_proof_land :: proc(g:^Game,x:f32,ground:int) {
    serial:=g.serial
    for _ in 0..<220 {
        if g.mode!=.Play || g.serial!=serial { break }
        a:=cable_proof_axis(g,x)
        if a==0 && g.hero.ground==ground { return }
        step(g,{axis=a,held=true})
    }
    cable_proof_fail(g,"land",x,ground)
}

cable_proof_hop :: proc(g:^Game,x:f32,ground:int) {
    assert(g.hero.ground>=0)
    step(g,{axis=cable_proof_axis(g,x),jump=true,held=true})
    assert(g.hero.ground==GROUND_AIR)
    cable_proof_land(g,x,ground)
}

cable_proof_switch :: proc(g:^Game,id:int,on:bool) {
    link:=g.cable.layout.switches[id]
    cable_proof_walk(g,link.box.x+link.box.width/2-PW/2,g.hero.ground)
    step(g,{action=true})
    assert(cable_branch(g,link.group)==on && !cable_rider(g) && g.mode==.Play)
}

cable_proof_selector :: proc(g:^Game,id:int) {
    link:=g.cable.layout.selectors[id]
    cable_proof_walk(g,link.box.x+link.box.width/2-PW/2,g.hero.ground)
    step(g,{action=true})
    assert(g.count==1 && g.rewinds==1 && g.mode==.Rewinding)
    cable_proof_rewind(g,45)
    step(g,{})
    assert(cable_branch(g,link.group) && g.count==1)
}

cable_proof_rewind :: proc(g:^Game,min_travel:f32) {
    assert(g.mode==.Rewinding && g.count>0 && g.history_count>0)
    n:=g.count
    e:=g.bodies[n-1]
    start:=rewind_actor(g,0).body.x
    travel:f32
    for _ in 0..<200 {
        if g.mode!=.Rewinding { break }
        x:=rewind_actor(g,rewind_progress(g)).body.x
        travel=max(travel,abs(start-x))
        step(g,{})
    }
    assert(travel>=min_travel && g.mode==.Play && g.count==n && g.bodies[n-1]==e)
}

cable_proof_board :: proc(g:^Game,id:int,alternate:bool) {
    r:=g.cable.layout.rails[id]
    cable_proof_walk(g,r.start.x-PW/2,g.hero.ground)
    step(g,{action=true})
    if !cable_rider(g) || g.cable.trip.rail!=id || g.cable.trip.alternate!=alternate {
        cable_proof_fail(g,"board",r.start.x,id)
    }
}

cable_proof_ride :: proc(g:^Game,id,progress:int) {
    before:=g.hero.body.x
    for _ in 0..<480 {
        if !cable_rider(g) || g.cable.trip.rail!=id { break }
        if g.cable.trip.progress>=progress {
            assert(abs(g.hero.body.x-before)>10)
            return
        }
        step(g,{})
    }
    cable_proof_fail(g,"ride",f32(progress),id)
}

cable_proof_release :: proc(g:^Game,jump:bool) {
    assert(cable_rider(g))
    step(g,{jump=jump,held=jump,action=!jump})
    assert(g.mode==.Play && !cable_rider(g))
}

cable_proof_peak :: proc(g:^Game,x:f32)->f32 {
    low:=g.hero.body.y+PH
    step(g,{jump=true,axis=cable_proof_axis(g,x),held=true})
    for _ in 0..<112 {
        if g.mode!=.Play { break }
        low=min(low,g.hero.body.y+PH)
        step(g,{axis=cable_proof_axis(g,x),held=true})
    }
    return low
}
