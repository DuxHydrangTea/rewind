package game

import "core:fmt"

// Genuine fixed-step player inputs. The proof never writes a hero pose,
// device clock, retained echo, or completion flag.
verify_rhythm_rooms :: proc() {
    g:=new(Game)
    defer free(g)
    low_ticks:=0
    for id in 1..=RHYTHM_COUNT {
        launch_rhythm(g,id)
        assert(g.rhythm_id==id && rhythm_check(&g.level,&g.rhythm.layout))
        rhythm_walkthrough(g,id)
        assert(g.mode==.Review && g.finished_run)
        if id==5 { low_ticks=g.ticks }
        fmt.println("PASS Rhythm #",id+6,":",rhythm_title(id),"actual input clear")
    }
    launch_rhythm(g,5)
    rhythm_walkthrough(g,5,true)
    assert(g.mode==.Review && g.finished_run && g.ticks<low_ticks)
    fmt.println("PASS Rhythm #11: lower wait/raised shortcut ticks",low_ticks,g.ticks)
    launch_rhythm(g,4)
    rhythm_test_walk(g,251)
    rhythm_test_miss(g,466)
    assert(g.death_kind==.Void && g.count==1 && !g.rhythm.flipped[0])
    fmt.println("PASS Rhythm #10 negative: same jump without the phase switch misses the landing")
    // From the identical gate-side takeoff, without the braked clock the
    // midair deck slips out before the landing window at the next gap.
    launch_rhythm(g,7)
    rhythm_test_walk(g,325)
    for g.ticks<250 { rhythm_test_step(g,{}) }
    assert(rhythm_test_gate(g,0)>0)
    rhythm_test_walk(g,411)
    rhythm_test_miss(g,579)
    assert(!g.rhythm.braked[1] && g.death_kind==.Void && g.count==1)
    fmt.println("PASS Rhythm #13 negative: gate still opens but unbraked floor misses the same leap")
    rhythm_verify_mistimed_imprints(g)
}

rhythm_verify_mistimed_imprints :: proc(g:^Game) {
    launch_rhythm(g,3)
    // Centered imprint cannot be nudged off either edge within MAX_PUSH.
    rhythm_test_walk(g,252)
    rhythm_test_step(g,{action=true})
    rhythm_test_step(g,{})
    assert(g.rhythm.braked[0] && g.rhythm.shutter_live[0] && g.count==1)
    echo:=g.bodies[0]
    rhythm_test_walk(g,echo.box.x-43)
    rhythm_test_leap(g,343,0)
    rhythm_test_walk(g,531)
    rhythm_test_leap(g,659,0)
    assert(g.rhythm.braked[0] && g.rhythm.shutter_live[0] && g.bodies[0]==echo)
    rhythm_test_gate(g,1)
    rhythm_test_goal(g)
    assert(g.finished_run)
    fmt.println("PASS Rhythm #9 recovery: real centered brake stays locked while player hops low shutter")

    launch_rhythm(g,7)
    rhythm_test_walk(g,272)
    for g.rhythm.clock[1]<282 { rhythm_test_step(g,{}) }
    rhythm_test_step(g,{action=true})
    rhythm_test_step(g,{})
    assert(g.rhythm.braked[1] && !g.rhythm.platform_live[0] && g.count==1)
    freeze:=g.rhythm.clock[1]
    rhythm_test_walk(g,g.bodies[0].box.x-42)
    rhythm_test_leap(g,325,0)
    rhythm_test_gate(g,0)
    rhythm_test_walk(g,411)
    assert(rhythm_switch_near(g,g.hero.body)>=0)
    rhythm_test_step(g,{action=true})
    assert(g.rhythm.flipped[1] && g.rhythm.platform_live[0] && g.rhythm.clock[1]==freeze)
    rhythm_test_leap(g,579,rhythm_floor_id(0))
    rhythm_test_walk(g,602)
    rhythm_test_leap(g,809,1)
    rhythm_test_goal(g)
    assert(g.finished_run && g.count==1)
    fmt.println("PASS Rhythm #13 recovery: real late imprint holds floor absent; reachable switch fixes it without reset")
}

rhythm_walkthrough :: proc(g:^Game,id:int,alternate:=false) {
    assert(g.mode==.Play && g.rhythm_id==id)
    switch id {
    case 1:
        assert(rhythm_test_gate(g,0)>0)
    case 2:
        assert(rhythm_phase(g,0)!=rhythm_phase(g,1))
        rhythm_test_walk(g,219)
        rhythm_test_leap(g,422,rhythm_floor_id(0))
        rhythm_test_leap(g,642,rhythm_floor_id(1))
        rhythm_test_leap(g,877,1)
        assert(g.count==0)
    case 3:
        rhythm_test_brake(g)
        rhythm_test_gate(g,0)
        rhythm_test_gate(g,1)
    case 4:
        rhythm_test_walk(g,251)
        assert(rhythm_switch_near(g,g.hero.body)>=0 && !g.rhythm.flipped[0])
        p:=rhythm_phase(g,0)
        rhythm_test_step(g,{action=true})
        assert(g.rhythm.flipped[0] && rhythm_phase(g,0)==(p+141)%280)
        rhythm_test_leap(g,467,rhythm_floor_id(0))
        rhythm_test_walk(g,479)
        rhythm_test_leap(g,717,1)
    case 5:
        if alternate { rhythm_test_high(g) }
        else { assert(rhythm_test_gate(g,0)>0 && g.hero.ground==0) }
    case 6:
        rhythm_test_walk(g,277)
        rhythm_test_miss(g,455)
        assert(g.death_kind==.Thorns && g.count==1 && g.rewinds==1)
        retained:=g.bodies[0]
        rhythm_test_walk(g,277)
        rhythm_test_leap(g,retained.box.x+8,ECHO_BASE)
        assert(g.bodies[0]==retained && !g.rhythm.platform_live[0])
        rhythm_test_walk(g,retained.box.x+27)
        rhythm_test_leap(g,706,2)
    case 7:
        rhythm_test_walk(g,272)
        rhythm_test_step(g,{action=true})
        assert(g.count==1 && g.rewinds==1 && g.death_kind==.Rhythm)
        rhythm_test_step(g,{})
        assert(g.rhythm.braked[1] && !g.rhythm.braked[0] && g.rhythm.platform_live[0])
        freeze:=g.rhythm.clock[1]
        rhythm_test_walk(g,g.bodies[0].box.x-42)
        rhythm_test_leap(g,325,0)
        assert(rhythm_test_gate(g,0)>0)
        rhythm_test_walk(g,411)
        rhythm_test_leap(g,579,rhythm_floor_id(0))
        assert(g.rhythm.clock[1]==freeze && g.rhythm.platform_live[0])
        rhythm_test_walk(g,602)
        rhythm_test_leap(g,809,1)
    }
    rhythm_test_goal(g)
}

rhythm_floor_id :: proc(i:int)->int { return RHYTHM_BASE+MAX_RHYTHM_SHUTTERS+i }

rhythm_test_axis :: proc(g:^Game,x:f32)->f32 {
    if abs(g.hero.body.x-x)<1.7 { return 0 }
    return 1 if g.hero.body.x<x else -1
}

rhythm_test_step :: proc(g:^Game,cmd:Controls) {
    assert(g.mode==.Play)
    step(g,cmd)
    if g.mode!=.Rewinding { return }
    clock:=g.rhythm.clock
    n:=g.count
    assert(n>0)
    echo:=g.bodies[n-1]
    for _ in 0..<245 {
        if g.mode!=.Rewinding { break }
        step(g,{})
    }
    assert(g.mode==.Play && g.rhythm.clock==clock && g.count==n && g.bodies[n-1]==echo)
}

// Step into the shut gate, wait on its dry floor, then walk through when open.
// A count greater than zero means the real collider actually blocked a step.
rhythm_test_gate :: proc(g:^Game,id:int)->int {
    r:=g.rhythm.layout.shutters[id].box
    if g.hero.body.x<r.x-PW-13 { rhythm_test_walk(g,r.x-PW-12) }
    blocked:=0
    for _ in 0..<530 {
        if g.hero.body.x>=r.x+r.width+5 { return blocked }
        before:=g.hero.body.x
        rhythm_test_step(g,{axis=1})
        if g.rhythm.shutter_live[id] && abs(g.hero.body.x-before)<0.01 {
            assert(g.hero.body.x+PW<=r.x+0.01)
            blocked+=1
        }
    }
    rhythm_test_fail(g,"gate",r.x,id)
    return -1
}

rhythm_test_high :: proc(g:^Game) {
    rhythm_test_walk(g,193)
    rhythm_test_leap(g,279,1)
    rhythm_test_walk(g,336)
    rhythm_test_leap(g,447,2)
    rhythm_test_walk(g,517)
    assert(g.hero.ground==2 && g.rhythm.shutter_live[0])
    rhythm_test_walk(g,658)
    rhythm_test_settle(g,0)
}

rhythm_test_brake :: proc(g:^Game) {
    rhythm_test_walk(g,281)
    rhythm_test_step(g,{action=true})
    assert(g.death_kind==.Rhythm && g.count==1 && g.rewinds==1)
    rhythm_test_step(g,{})
    a,b:=g.rhythm.clock[0],g.rhythm.clock[1]
    assert(g.rhythm.braked[0] && !g.rhythm.braked[1])
    for _ in 0..<24 { rhythm_test_step(g,{}) }
    assert(g.rhythm.clock[0]==a && g.rhythm.clock[1]==(b+24)%234)
    old:=g.bodies[0].box.x
    for _ in 0..<285 {
        if !g.rhythm.braked[0] { break }
        rhythm_test_step(g,{axis=1,push=true})
    }
    assert(!g.rhythm.braked[0] && g.bodies[0].box.x>old+2)
    rhythm_test_leap(g,352,0)
}

rhythm_test_miss :: proc(g:^Game,x:f32) {
    n:=g.count
    for i in 0..<240 {
        rhythm_test_step(g,{axis=rhythm_test_axis(g,x),jump=i==0,held=true})
        if g.count>n { return }
    }
    rhythm_test_fail(g,"miss",x,-2)
}

rhythm_test_walk :: proc(g:^Game,x:f32) {
    for _ in 0..<820 {
        if g.mode!=.Play { break }
        a:=rhythm_test_axis(g,x)
        if a==0 { return }
        rhythm_test_step(g,{axis=a,held=true})
    }
    rhythm_test_fail(g,"move",x,-2)
}

rhythm_test_leap :: proc(g:^Game,x:f32,support:int) {
    assert(g.mode==.Play && g.hero.ground>=0)
    deaths:=g.serial
    for i in 0..<370 {
        rhythm_test_step(g,{axis=rhythm_test_axis(g,x),jump=i==0,held=true})
        if g.mode!=.Play || g.serial!=deaths { break }
        if i>0 && g.hero.ground>=0 {
            if g.hero.ground==support { return }
            break
        }
    }
    rhythm_test_fail(g,"leap",x,support)
}

rhythm_test_settle :: proc(g:^Game,support:int) {
    for _ in 0..<210 {
        if g.mode!=.Play { break }
        if g.hero.ground==support { return }
        rhythm_test_step(g,{})
    }
    rhythm_test_fail(g,"settle",0,support)
}

rhythm_test_goal :: proc(g:^Game) {
    for _ in 0..<560 {
        if g.finished_run { return }
        if g.mode!=.Play { break }
        rhythm_test_step(g,{axis=1,held=true})
    }
    rhythm_test_fail(g,"exit",g.level.portal.x,-2)
}

rhythm_test_fail :: proc(g:^Game,part:string,x:f32,support:int) {
    fmt.println("Rhythm",g.rhythm_id,part,"target",x,support,"current",g.hero.body,
        "support",g.hero.ground,"mode",g.mode,"echoes",g.count,"tick",g.ticks,"clock",g.rhythm.clock)
    assert(false)
}
