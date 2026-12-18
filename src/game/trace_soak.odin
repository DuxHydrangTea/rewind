package game

import "core:fmt"
import "core:slice"
import "core:time"

Trace_Soak :: struct {digest:u64,events,steps:int}

trace_soak_trial :: proc(sample_ms:[]f64) -> (out:Trace_Soak) {
    g:Game
    g.mode,g.practice,g.lives=.Play,true,5
    g.level.high_ferry=-1
    build(&g.level,[]Row{
        {0,560,280,30,0,1},{280,560,280,30,0,0},{560,560,280,30,0,0},
        {840,560,280,30,0,0},{1120,560,160,32,0,0},
    })
    spawn(&g)
    l:=Trace_Layout{zone_count=4,button_count=4,sensor_count=4,gate_count=4}
    for i in 0..<4 {
        x:=f32(i*280)
        l.zones[i],l.buttons[i]={{x+215,475,63,86},i},{{x+33,510,24,50},i}
        l.sensors[i]={{x+102,508,28,50},i}
        l.gates[i]={{x+139,370,21,70},i,20+i*7,false}
    }
    trace_init(&g,l)
    live_records,marked,unmarked:=0,0,0
    for _ in 0..<28 {
        for j in 0..<4 {
            x:=f32(j*280)
            g.hero=Player{body={36+x,512,PW,PH},face=1,ground=j}
            for _ in 0..<56 { step(&g,{axis=1}); out.steps+=1 }
            // Compact stress isolates the native hazard edge. The authored
            // chapter separately proves all seven unassisted portal routes.
            g.hero.body.x=x+220
            step(&g,{axis=1}); out.steps+=1
            assert(g.mode==.Rewinding && g.death_kind==.Thorns &&
                   g.trace.tracks[j].state==.Ready && g.trace.tracks[j].count<=TRACE_POSES)
            marked+=1
            finish_rewind(&g)
            assert(g.mode==.Play)
            // Retain all solids/serials, but park old fixtures overhead
            // so repeated native hazard drives do not hit prior footsteps.
            for &e in g.bodies[:g.count] { e.box.y=270 }
        }
        for j in 0..<4 {
            g.hero=Player{body={36+f32(j*280),512,PW,PH},face=1,ground=j}
            step(&g,{action=true}); out.steps+=1
            assert(g.trace.tracks[j].state==.Playing)
        }
        simultaneous:=0
        for t in g.trace.tracks { simultaneous+=int(t.state==.Playing) }
        live_records=max(live_records,simultaneous)
        for _ in 0..<85 {
            start:=time.tick_now()
            step(&g,{})
            if out.steps<len(sample_ms) { sample_ms[out.steps]=time.duration_milliseconds(time.tick_since(start)) }
            out.steps+=1
        }
        // Unmarked spike still creates the normal solid echo only.
        seq:=g.trace.event_seq
        g.hero=Player{body={1220,512,PW,PH},face=1,ground=4}
        step(&g,{axis=1}); out.steps+=1
        assert(g.mode==.Rewinding && g.trace.event_seq==seq)
        unmarked+=1
        finish_rewind(&g)
        assert(g.lives==5 && g.count<=MAX_BODIES && g.serial==marked+unmarked)
        for k in 0..<4 { assert(g.trace.tracks[k].state==.Spent && !g.trace.open[k] && !g.trace.held[k]) }
    }
    out.digest,out.events=g.trace.digest,g.trace.event_seq
    assert(live_records==4 && marked==112 && unmarked==28 && out.events>TRACE_EVENTS && g.count==MAX_BODIES)
    _,old:=trace_event(&g,out.events-TRACE_EVENTS)
    first,first_ok:=trace_event(&g,out.events-TRACE_EVENTS+1)
    last,last_ok:=trace_event(&g,out.events)
    assert(!old && first_ok && last_ok && first.tick<=last.tick)
    for n in g.trace.sensor_hits { assert(n==28) }
    return
}

verify_trace_soak :: proc() {
    samples:=[9000]f64{}
    a:=trace_soak_trial(samples[:])
    b:=trace_soak_trial(nil)
    assert(a==b && a.steps>=8500)
    // Gather only measured active steps while four tracks advance.
    n:=0
    for v in samples {
        if v>0 { samples[n]=v; n+=1 }
    }
    assert(n>=2300)
    slice.sort(samples[:n])
    p95:=samples[n*95/100]
    assert(p95<2.0)
    fmt.printf("PASS R16 deterministic soak: %d x2 steps, 112 marked + 28 unmarked deaths each, 4 active tracks, 64-event window, %d events / %016x; real step p95 %.4f ms (%d samples)\n",
        a.steps,a.events,a.digest,p95,n)
}
