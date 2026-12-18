package game

import "core:fmt"

trace_core_layout :: proc(g:^Game) -> (l:Trace_Layout) {
    g^=Game{mode=.Play,lives=5}
    g.level.high_ferry=-1
    build(&g.level,[]Row{{0,560,490,92,0,1},{490,560,790,0,0,0}})
    spawn(g)
    l.zone_count,l.button_count,l.sensor_count,l.gate_count=2,2,2,2
    l.zones[0],l.zones[1]={{380,480,115,84},0},{{1050,470,110,100},1}
    l.buttons[0],l.buttons[1]={{65,491,41,54},0},{{1050,491,41,54},1}
    l.sensors[0],l.sensors[1]={{242,502,22,58},0},{{242,502,22,58},1}
    l.gates[0],l.gates[1]={{620,448,22,112},0,32,false},{{737,448,22,112},1,0,true}
    return
}

verify_trace_core :: proc() {
    g:Game
    l:=trace_core_layout(&g)
    assert(trace_layout_ok(&g.level,&l))
    trace_init(&g,l)
    history:[TRACE_POSES]Rect
    n:=0
    for g.mode==.Play && n<TRACE_POSES-1 {
        history[n]=g.hero.body
        n+=1
        step(&g,{axis=1})
    }
    assert(g.mode==.Rewinding && g.lives==4 && g.count==1 && g.serial==1)
    t:=&g.trace
    assert(t.tracks[0].state==.Ready && t.tracks[1].state==.Empty && t.tracks[0].count==n+1)
    for b,i in history[:n] { assert(trace_box(t.tracks[0].samples[i])==b) }
    assert(trace_box(t.tracks[0].samples[n])==g.hero.body && t.sensor_hits=={})
    at_death:=g.ticks
    finish_rewind(&g)
    assert(g.mode==.Play && g.ticks==at_death)
    step(&g,{})
    assert(t.tracks[0].state==.Ready)
    step(&g,{action=true})
    p,active:=trace_pose(&g,0)
    assert(active && trace_box(p)==history[0] && t.tracks[0].cursor==0)
    for i in 1..<n {
        step(&g,{})
        p,active=trace_pose(&g,0)
        assert(active && trace_box(p)==history[i])
    }
    for _ in 0..<60 { step(&g,{}) }
    assert(t.tracks[0].state==.Spent && t.sensor_hits[0]==1 && t.sensor_hits[1]==0)
    assert(!t.open[0] && !t.open[1] && t.until[1]==0 && g.lives==4 && g.count==1)
    seq:=t.event_seq
    step(&g,{action=true})
    assert(t.tracks[0].state==.Spent && t.event_seq==seq)
    fmt.println("PASS R16 marked death records exact forward body poses, one intentional playback, typed sensor and finite gate")
}

trace_core_thorns :: proc(g:^Game) {
    // Actual fixed-step D input and collision, never a claimed trace event.
    for _ in 0..<200 {
        if g.mode!=.Play { break }
        step(g,{axis=1})
    }
    assert(g.mode==.Rewinding && g.death_kind==.Thorns)
}

verify_trace_lifecycle :: proc() {
    g:Game
    l:=trace_core_layout(&g)
    l.zones[0].box.x=505
    trace_init(&g,l)
    trace_core_thorns(&g)
    assert(g.count==1 && g.lives==4 && g.trace.event_seq==0 && g.trace.tracks[0].state==.Empty)

    l=trace_core_layout(&g)
    trace_init(&g,l)
    for _ in 0..<300 { step(&g,{}) }
    trace_core_thorns(&g)
    assert(g.trace.tracks[0].count==TRACE_POSES)
    finish_rewind(&g)
    step(&g,{action=true})
    s:=&g.trace
    for _ in 0..<TRACE_POSES {
        if s.open[0] { break }
        step(&g,{})
    }
    assert(s.open[0] && s.until[0]-g.ticks==32 && s.tracks[0].state==.Playing)
    tick,pose,until:=g.ticks,s.tracks[0].cursor,s.until[0]
    // A real marked death while the previous projection is playing cannot
    // overwrite it. Place fixture at the hazard edge and let step() kill.
    g.hero.body.x=430
    step(&g,{axis=1})
    assert(g.mode==.Rewinding)
    e,ok:=trace_event(&g,s.event_seq)
    assert(ok && e.kind==.Busy && e.channel==0 && s.tracks[0].cursor==pose+1)
    for _ in 0..<24 { step(&g,{}) }
    assert(g.mode==.Rewinding && g.ticks==tick+1 && s.until[0]==until && s.tracks[0].cursor==pose+1)
    finish_rewind(&g)
    assert(s.until[0]==until && s.tracks[0].cursor==pose+1)
    step(&g,{})
    assert(s.tracks[0].cursor==pose+2)
    // Expiry never physically closes around the actor or a solid echo.
    g.hero.body={621,512,PW,PH}
    for g.ticks<until { step(&g,{}) }
    assert(s.open[0] && s.held[0] && s.until[0]==until)
    assert(!past_clear(&g,g.hero))
    g.hero.body.x=700
    original_solid:=g.bodies[0].box
    g.bodies[0].box={621,512,PW,PH}
    step(&g,{})
    assert(s.open[0] && s.held[0] && s.until[0]==until)
    g.bodies[0].box=original_solid
    step(&g,{})
    assert(!s.open[0] && !s.held[0])

    l=trace_core_layout(&g)
    l.zone_ticks[0]=70
    l.zones[0].channel,l.zones[1].channel=1,0
    l.buttons[0].channel,l.buttons[1].channel=1,0
    trace_init(&g,l)
    trace_core_thorns(&g)
    assert(g.trace.tracks[1].count==70)
    finish_rewind(&g)
    step(&g,{action=true})
    for _ in 0..<340 { step(&g,{}) }
    assert(s.sensor_hits[0]==0 && s.sensor_hits[1]==1 && !s.open[0] && s.open[1] && s.latched[1])
    trace_init(&g,l)
    assert(s.event_seq==0 && !s.open[1] && s.tracks[1].state==.Empty)
    fmt.println("PASS R16 trace lifecycle: cap240 and authored70, unmarked no optical, busy preserved through death/rewind, exact finite gate closure, channel latch resets")
}

verify_trace_suite :: proc() {
    verify_trace_core()
    verify_trace_lifecycle()
    verify_trace_soak()
    verify_trace_rooms()
    verify_trace_visual()
    verify_trace_recorder()
}
