package game

import "core:fmt"

verify_trace_rooms :: proc() {
    g:=new(Game)
    defer free(g)
    fast:=0
    for id in 1..=TRACE_ROOMS {
        g.difficulty=.Hard // optional physics remains unchanged at all levels
        launch_trace(g,id,false)
        assert(g.trace_id==id && trace_layout_ok(&g.level,&g.trace.layout))
        assert(trace_walkthrough(g,id))
        if id==6 { fast=g.ticks }
        fmt.println("PASS Dấu Vọng #",id+6,":",trace_title(id),"real portal / active ticks",g.ticks)
    }
    launch_trace(g,6,false)
    assert(trace_walkthrough(g,6,true) && g.ticks>fast+40)
    fmt.println("PASS Dấu Vọng #12: lower assisted",fast,"ticks / raised no-death stairs",g.ticks)
    launch_trace(g,7,false)
    assert(trace_walkthrough(g,7,true) && g.count==1)
    fmt.println("PASS Dấu Vọng #13 alternative: one correct take also reaches the portal")
    trace_verify_negatives(g)
}

trace_walkthrough :: proc(g:^Game,id:int,alternate:=false)->bool {
    assert(g.mode==.Play && g.trace_id==id)
    switch id {
    case 1:
        trace_room_separate(g)
    case 2:
        trace_room_record_leap(g)
    case 3:
        trace_timed_approach(g)
        assert(g.trace.open[0] && g.trace.until[0]-g.ticks>24)
        trace_through(g,0)
    case 4:
        trace_room_channels(g)
    case 5:
        trace_room_both(g)
    case 6:
        if alternate { trace_slow_stairs(g) }
        else {
            trace_test_die(g,-1,0)
            trace_test_activate(g,0)
            trace_wait_open(g,0)
            trace_through(g,0)
            assert(g.count==1 && g.trace.latched[0])
        }
    case 7:
        trace_room_retake(g,alternate)
    case: return false
    }
    for _ in 0..<900 {
        if g.mode==.Review { return g.finished_run }
        assert(g.mode==.Play)
        n:=g.serial
        trace_test_step(g,{axis=1,held=true})
        assert(g.serial==n)
    }
    trace_room_fail(g,"portal",g.level.portal.x,-2)
    return false
}

trace_room_separate :: proc(g:^Game) {
    trace_test_die(g,1,0)
    assert(!g.trace.open[0] && g.count==1)
    e:=g.bodies[0]
    trace_test_activate(g,0)
    crossed:=false
    for _ in 0..<260 {
        p,ok:=trace_pose(g,0)
        if ok && overlap(g.hero.body,trace_box(p)) {
            x:=g.hero.body.x
            trace_test_step(g,{axis=1})
            assert(g.hero.body.x-x>2.3 && g.bodies[0]==e)
            crossed=true
            break
        }
        trace_test_step(g,{})
    }
    assert(crossed) // same player box, no collision and no retained-body move
    trace_wait_open(g,0)
    trace_test_walk(g,e.box.x-PW-1)
    for _ in 0..<12 { trace_test_step(g,{axis=1}) }
    assert(abs(g.hero.body.x+PW-e.box.x)<0.02 && g.bodies[0]==e)
    trace_test_leap(g,552,1)
    trace_through(g,0)
}

trace_room_record_leap :: proc(g:^Game) {
    trace_test_walk(g,192)
    trace_test_leap(g,352,0)
    trace_test_walk(g,323) // the native history must include a true change of direction
    trace_test_die(g,1,0)
    t:=&g.trace.tracks[0]
    reversals:=0
    for i in 1..<t.count {
        if trace_box(t.samples[i]).x<trace_box(t.samples[i-1]).x-1 { reversals+=1 }
    }
    assert(reversals>=7 && trace_room_track_touches(g,0,0) && !g.trace.open[0])
    trace_test_activate(g,0)
    trace_wait_open(g,0)
    trace_test_walk(g,g.bodies[0].box.x-45)
    trace_test_leap(g,650,1)
    trace_through(g,0)
}

trace_timed_approach :: proc(g:^Game) {
    trace_test_die(g,1,0)
    trace_test_activate(g,0)
    trace_test_walk(g,g.bodies[0].box.x-45)
    trace_test_leap(g,555,1)
    trace_test_walk(g,g.trace.layout.gates[0].box.x-PW-12)
}

trace_room_channels :: proc(g:^Game) {
    trace_test_walk(g,581)
    trace_test_die(g,-1,0)
    assert(g.trace.tracks[0].state==.Ready && !g.trace.open[0] && !g.trace.open[1])
    trace_test_die(g,1,1)
    assert(g.count==2 && g.bodies[0].number==1 && g.bodies[1].number==2)
    assert(g.trace.tracks[0].state==.Ready && g.trace.tracks[1].state==.Ready)
    assert(overlap(g.bodies[1].box,g.trace.layout.sensors[1].box)) // corpse is not a trigger
    assert(trace_room_track_touches(g,0,1) && trace_room_track_touches(g,1,0))
    assert(!g.trace.open[0] && !g.trace.open[1])
    trace_test_activate(g,0)
    trace_wait_open(g,0)
    trace_wait_spent(g,0)
    assert(g.trace.latched[0] && !g.trace.open[1] && g.trace.tracks[1].state==.Ready)
    assert(g.trace.sensor_hits[0]==1 && g.trace.sensor_hits[1]==0)
    trace_test_activate(g,1)
    trace_wait_open(g,1)
    assert(g.trace.sensor_hits[0]==1 && g.trace.sensor_hits[1]==1 && g.trace.latched[1])
    trace_test_walk(g,g.bodies[1].box.x-45)
    trace_test_leap(g,741,2)
    trace_through(g,0)
    trace_through(g,1)
}

trace_room_both :: proc(g:^Game) {
    trace_test_die(g,1,0)
    original:=g.bodies[0]
    trace_test_walk(g,original.box.x-85)
    trace_test_leap(g,original.box.x+7,ECHO_BASE)
    assert(g.hero.ground==ECHO_BASE && g.bodies[0]==original && g.trace.tracks[0].state==.Ready)
    // This separate E starts a replay while the physical old body still
    // supports the player. It is not a switch pressed by standing on it.
    trace_test_step(g,{action=true})
    assert(g.hero.ground==ECHO_BASE && g.trace.tracks[0].state==.Playing && !g.trace.open[0])
    trace_wait_open(g,0)
    assert(g.hero.ground==ECHO_BASE && g.bodies[0]==original)
    trace_test_leap(g,641,1)
    trace_through(g,0)
}

trace_slow_stairs :: proc(g:^Game) {
    trace_test_walk(g,387)
    trace_test_leap(g,474,1)
    trace_test_walk(g,461)
    trace_test_leap(g,324,2)
    trace_test_walk(g,327)
    trace_test_leap(g,486,3)
    trace_test_walk(g,474)
    for n in 0..<210 {
        if g.hero.ground==0 && g.hero.body.x>=635 { break }
        trace_test_step(g,{axis=trace_test_axis(g,669),jump=n==0,held=true})
    }
    assert(g.hero.ground==0 && g.hero.body.x>=635 && g.count==0 && !g.trace.open[0])
}

trace_room_retake :: proc(g:^Game,direct:bool) {
    if !direct {
        trace_test_die(g,1,0) // wrong flat take, never reaches high sensor
        assert(!trace_room_track_touches(g,0,0))
        trace_test_activate(g,0)
        trace_wait_spent(g,0)
        assert(!g.trace.open[0] && g.count==1 && g.rewinds==1)
    }
    trace_test_walk(g,188)
    trace_test_leap(g,343,0)
    if direct { trace_test_die(g,1,0) }
    else {
        trace_test_walk(g,371)
        for n in 0..<164 {
            if g.serial==2 { break }
            trace_test_step(g,{axis=trace_test_axis(g,512),jump=n==0,held=true})
        }
        assert(g.count==2 && g.serial==2 && g.rewinds==2 && g.death_kind==.Thorns)
    }
    assert(trace_room_track_touches(g,0,0) && g.serial<life_limit(.Hard))
    trace_test_activate(g,0)
    trace_wait_open(g,0)
    trace_test_walk(g,g.bodies[0].box.x-64)
    trace_test_leap(g,g.bodies[0].box.x+4,ECHO_BASE)
    if !direct {
        trace_test_leap(g,g.bodies[1].box.x+5,ECHO_BASE+1)
    } else {
        trace_test_walk(g,g.bodies[0].box.x+15)
    }
    trace_test_leap(g,672,1)
    trace_through(g,0)
}

trace_verify_negatives :: proc(g:^Game) {
    launch_trace(g,2,false)
    trace_test_die(g,1,0)
    assert(!trace_room_track_touches(g,0,0) && !g.trace.open[0])
    trace_test_activate(g,0)
    trace_wait_spent(g,0)
    assert(!g.trace.open[0] && !g.finished_run)
    launch_trace(g,3,false)
    trace_timed_approach(g)
    assert(g.trace.open[0])
    expires:=g.trace.until[0]
    for _ in 0..<390 {
        if g.ticks>=expires { break }
        trace_test_step(g,{})
    }
    assert(g.ticks==expires && !g.trace.open[0])
    gate:=g.trace.layout.gates[0].box
    for _ in 0..<34 { trace_test_step(g,{axis=1}) }
    assert(abs(g.hero.body.x+PW-gate.x)<0.02 && g.count==1 && !g.finished_run)
    launch_trace(g,5,false)
    // Maximum ordinary held jump still cannot reach the lip without the
    // actual retained body. This is not a hidden clear condition.
    trace_test_walk(g,399)
    best:=g.hero.body.y+PH
    for n in 0..<62 {
        trace_test_step(g,{axis=trace_test_axis(g,486),jump=n==0,held=true})
        best=min(best,g.hero.body.y+PH)
        if g.serial>0 { break }
    }
    assert(best>g.level.tiles[1].box.y && !g.finished_run)
    fmt.println("PASS Dấu Vọng negative controls: flat take misses high sensor; expired window actually blocks; no solid footstep cannot reach tall lip")
}

trace_room_track_touches :: proc(g:^Game,ch,n:int)->bool {
    t:=&g.trace.tracks[ch]
    for p in t.samples[:t.count] {
        if overlap(trace_box(p),g.trace.layout.sensors[n].box) { return true }
    }
    return false
}

trace_room_fail :: proc(g:^Game,what:string,x:f32,n:int) {
    fmt.println("TRACE ROOM",g.trace_id,what,"position",g.hero.body,"ground",g.hero.ground,
        "mode",g.mode,"ticks",g.ticks,"deaths",g.serial,"target",x,n,"open",g.trace.open,"until",g.trace.until)
    assert(false)
}
trace_test_axis :: proc(g:^Game,x:f32)->f32 {
    if abs(g.hero.body.x-x)<1.7 { return 0 }
    return 1 if g.hero.body.x<x else -1
}
trace_test_step :: proc(g:^Game,c:Controls) {
    assert(g.mode==.Play)
    step(g,c)
    if g.mode!=.Rewinding { return }
    n:=g.count
    assert(n>0 && g.rewind_count>5)
    e:=g.bodies[n-1]
    for _ in 0..<225 {
        if g.mode!=.Rewinding { break }
        step(g,{})
    }
    assert(g.mode==.Play && g.count==n && g.bodies[n-1]==e)
}
trace_test_walk :: proc(g:^Game,x:f32) {
    lives:=g.serial
    for _ in 0..<635 {
        a:=trace_test_axis(g,x)
        if a==0 { return }
        if g.mode!=.Play || g.serial!=lives { break }
        trace_test_step(g,{axis=a})
    }
    trace_room_fail(g,"walk",x,-2)
}
trace_test_leap :: proc(g:^Game,x:f32,n:int) {
    assert(g.hero.ground>=0)
    n0:=g.serial
    for t in 0..<220 {
        trace_test_step(g,{axis=trace_test_axis(g,x),jump=t==0,held=true})
        if g.serial!=n0 || g.mode!=.Play { break }
        if t>0 && g.hero.ground>=0 {
            if g.hero.ground==n { return }
            break
        }
    }
    trace_room_fail(g,"leap",x,n)
}
trace_test_die :: proc(g:^Game,axis:f32,ch:int) {
    n:=g.serial
    for _ in 0..<840 {
        if g.serial>n { break }
        trace_test_step(g,{axis=axis,held=true})
    }
    assert(g.serial==n+1 && g.count==n+1 && g.rewinds==n+1 && g.death_kind==.Thorns)
    assert(g.trace.tracks[ch].state==.Ready && g.trace.tracks[ch].count>10)
}
trace_test_activate :: proc(g:^Game,i:int) {
    b:=g.trace.layout.buttons[i]
    trace_test_walk(g,b.box.x+b.box.width/2-PW/2)
    trace_test_step(g,{action=true})
    assert(g.trace.tracks[b.channel].state==.Playing)
}
trace_wait_open :: proc(g:^Game,i:int) {
    for _ in 0..<280 {
        if g.trace.open[i] { return }
        trace_test_step(g,{})
    }
    trace_room_fail(g,"no trace pulse",g.trace.layout.gates[i].box.x,i)
}
trace_wait_spent :: proc(g:^Game,i:int) {
    for _ in 0..<280 {
        if g.trace.tracks[i].state==.Spent { return }
        trace_test_step(g,{})
    }
    trace_room_fail(g,"not spent",0,i)
}
trace_through :: proc(g:^Game,i:int) {
    b:=g.trace.layout.gates[i].box
    before:=g.serial
    for _ in 0..<350 {
        if g.hero.body.x>b.x+b.width+5 { return }
        if g.mode!=.Play || !g.trace.open[i] || g.serial!=before { break }
        trace_test_step(g,{axis=1,held=true})
    }
    trace_room_fail(g,"cross gate",b.x,i)
}
