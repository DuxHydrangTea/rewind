package main

import "core:fmt"

// Actual keyboard-action controls, real water/air/echo events and portal.
// No placement, snapshot injection, debug unlock or forced-clear path.
verify_water_rooms :: proc() {
    g:=new(Game)
    defer free(g)
    for id in 1..=WATER_COUNT {
        launch_water(g,id)
        assert(g.water_id==id && water_check(&g.level,&g.water.layout))
        water_walkthrough(g,id)
        assert(g.finished_run && g.mode==.Review)
        fmt.println("PASS Tide #",id+6,":",water_title(id),"real input clear")
    }
    launch_water(g,2)
    water_test_overhead(g)
    water_test_goal(g)
    assert(g.finished_run && g.mode==.Review)
    fmt.println("PASS Tide #19: a second, dry overhead route clears Cross Currents")
    water_test_low_valve(g)
    water_test_no_pocket(g)
}

water_walkthrough :: proc(g:^Game,id:int) {
    assert(g.water_id==id && g.mode==.Play)
    switch id {
    case 1:
        water_test_walk(g,493)
        factor,_,deep:=water_motion(g,g.hero.body)
        assert(factor<1 && !deep && g.water.air==WATER_AIR_TICKS)
        water_test_walk(g,698)
        water_test_leap(g,805,2)
        assert(!water_head_under(g,g.hero.body))
    case 2:
        water_test_currents(g)
    case 3:
        water_test_pocket(g)
    case 4:
        water_test_imprint(g,521)
        water_test_ride(g,373,13,754)
    case 5:
        water_test_walk(g,124)
        water_test_leap(g,214,1)
        assert(g.level.checkpoint==1)
        water_test_valve(g,214)
        water_test_walk(g,916,true)
        water_test_settle(g,3)
    case 6:
        water_test_drown(g,531)
        water_test_ride(g,377,14,767)
    case 7:
        water_test_valve(g,226)
        water_test_imprint(g,524)
        water_test_ride(g,377,16,771)
        assert(g.water.open[0] && water_test_has(g,.Valve) && water_test_has(g,.Float))
    }
    water_test_goal(g)
}

water_test_currents :: proc(g:^Game) {
    water_test_walk(g,367)
    assert(water_head_basin(g,g.hero.body)==0)
    x:=g.hero.body.x
    for _ in 0..<18 { step(g,{}) }
    assert(g.hero.body.x>x+8)
    water_test_walk(g,563)
    assert(g.water.air==WATER_AIR_TICKS)
    water_test_walk(g,700)
    assert(water_head_basin(g,g.hero.body)==2)
    x=g.hero.body.x
    for _ in 0..<18 { step(g,{}) }
    assert(g.hero.body.x<x-6)
    water_test_walk(g,887)
    water_test_leap(g,977,2)
    assert(g.count==0 && g.water.air==WATER_AIR_TICKS)
}

water_test_overhead :: proc(g:^Game) {
    water_test_walk(g,178)
    water_test_dry_leap(g,379,3)
    water_test_walk(g,511)
    water_test_dry_leap(g,684,4)
    water_test_walk(g,778)
    water_test_dry_leap(g,972,2)
    assert(g.water.air==WATER_AIR_TICKS && g.count==0)
}

water_test_pocket :: proc(g:^Game) {
    water_test_walk(g,510)
    assert(water_head_basin(g,g.hero.body)==0 && g.water.air<156)
    water_test_walk(g,636)
    assert(!water_head_under(g,g.hero.body) && g.water.air==WATER_AIR_TICKS)
    water_test_walk(g,954)
    assert(water_head_basin(g,g.hero.body)==2 && g.water.air<156)
    water_test_walk(g,991)
    water_test_leap(g,1060,2)
    assert(g.count==0 && g.water.air==WATER_AIR_TICKS)
}

water_test_valve :: proc(g:^Game,x:f32) {
    water_test_walk(g,x)
    assert(water_valve_near(g,g.hero.body)==0)
    before:=water_surface(g,0)
    step(g,{action=true})
    assert(g.water.open[0] && water_test_has(g,.Valve))
    for _ in 0..<190 {
        if g.water.depth[0]==g.water.target[0] { break }
        step(g,{})
    }
    assert(water_surface(g,0)<=before-60)
}

water_test_low_valve :: proc(g:^Game) {
    launch_water(g,5)
    water_test_walk(g,124)
    water_test_leap(g,214,1)
    // Counterfactual only: skip E but use identical swim controls.
    far:=g.hero.body.x
    for _ in 0..<790 {
        if g.mode!=.Play { break }
        step(g,{axis=1,held=true})
        far=max(far,g.hero.body.x)
        assert(g.hero.ground!=3 && !g.finished_run)
    }
    assert(far>797 && !g.water.open[0] && !g.finished_run)
    fmt.println("PASS Tide #11: closed valve cannot reach the elevated shore with the same swim")
}

water_test_no_pocket :: proc(g:^Game) {
    launch_water(g,3)
    // Counterfactual only: raise the local pocket to both tunnel waterlines.
    // The otherwise identical under-roof route cannot finish on one breath.
    g.water.layout.basins[1].box={592,486,84,152}
    g.water.layout.basins[1].depth=130
    water_init(g)
    for _ in 0..<800 {
        if g.count>0 || g.mode!=.Play { break }
        step(g,{axis=1})
    }
    assert(!g.finished_run && g.death_kind==.Drown && water_test_has(g,.Drown))
    fmt.println("PASS Tide #9: remove only the air pocket, and the long tunnel outlasts one breath")
}

water_test_has :: proc(g:^Game,k:Water_Event_Kind)->bool {
    for s in 1..=g.water.event_seq {
        ev,ok:=water_event(g,s)
        if ok && ev.kind==k { return true }
    }
    return false
}

water_test_imprint :: proc(g:^Game,x:f32) {
    water_test_walk(g,x)
    for _ in 0..<110 {
        if water_foot_basin(g,g.hero.body)>=0 { break }
        step(g,{axis=water_test_axis(g,x)})
    }
    assert(water_foot_basin(g,g.hero.body)>=0)
    step(g,{action=true})
    assert(g.count==1 && g.rewinds==1)
    water_test_return(g)
}

water_test_drown :: proc(g:^Game,x:f32) {
    water_test_walk(g,x)
    // A real air-loss death while standing still at the marked bottom.
    for _ in 0..<420 {
        if g.count>0 { break }
        step(g,{})
    }
    assert(g.count==1 && g.rewinds==1 && g.death_kind==.Drown && water_test_has(g,.Drown))
    water_test_return(g)
    assert(g.hero.body.x<x-85 && !water_head_under(g,g.hero.body))
}

water_test_return :: proc(g:^Game) {
    for _ in 0..<225 {
        if g.mode==.Play { return }
        step(g,{})
    }
    water_test_fail(g,"rewind",0,-2)
}

water_test_ride :: proc(g:^Game,lip:f32,neutral:int,exit:f32) {
    old:=g.bodies[0].box.y
    target:=water_surface(g,0)-8
    for _ in 0..<360 {
        if g.bodies[0].box.y<=target+0.02 { break }
        step(g,{})
    }
    if !(g.bodies[0].box.y<old-15 && abs(g.bodies[0].box.y-target)<0.03) {
        fmt.println("Tide echo stopped",g.bodies[0].box,"initial",old,"wanted",target)
    }
    assert(g.bodies[0].box.y<old-15 && abs(g.bodies[0].box.y-target)<0.03 && water_test_has(g,.Float))
    water_test_walk(g,lip)
    for i in 0..<neutral { step(g,{jump=i==0,held=true}) }
    water_test_finish_leap(g,g.bodies[0].box.x+6,ECHO_BASE,false,false)
    water_test_walk(g,g.bodies[0].box.x+17)
    water_test_leap(g,exit,2)
}

water_test_axis :: proc(g:^Game,x:f32)->f32 {
    if abs(g.hero.body.x-x)<1.7 { return 0 }
    return 1 if g.hero.body.x<x else -1
}

water_test_walk :: proc(g:^Game,x:f32,held:bool=false) {
    for _ in 0..<1050 {
        if g.mode!=.Play { break }
        a:=water_test_axis(g,x)
        if a==0 { return }
        step(g,{axis=a,held=held})
    }
    water_test_fail(g,"move",x,-2)
}

water_test_settle :: proc(g:^Game,n:int) {
    for _ in 0..<220 {
        if g.mode!=.Play { break }
        if g.hero.ground==n { return }
        step(g,{})
    }
    water_test_fail(g,"settle",0,n)
}

water_test_dry_leap :: proc(g:^Game,x:f32,n:int) {
    water_test_finish_leap(g,x,n,true,true)
}

water_test_leap :: proc(g:^Game,x:f32,n:int) {
    water_test_finish_leap(g,x,n,true,false)
}

water_test_finish_leap :: proc(g:^Game,x:f32,n:int,press,dry:bool) {
    assert(g.mode==.Play && (!press || g.hero.ground>=0))
    for i in 0..<430 {
        step(g,{axis=water_test_axis(g,x),jump=press && i==0,held=true})
        if dry { assert(!water_head_under(g,g.hero.body) && water_foot_basin(g,g.hero.body)<0) }
        if g.mode!=.Play { break }
        if i>0 && g.hero.ground>=0 {
            if g.hero.ground==n { return }
            break
        }
    }
    water_test_fail(g,"leap",x,n)
}

water_test_goal :: proc(g:^Game) {
    for _ in 0..<500 {
        if g.finished_run { return }
        if g.mode!=.Play { break }
        step(g,{axis=1,held=true})
    }
    water_test_fail(g,"exit",g.level.portal.x,-2)
}

water_test_fail :: proc(g:^Game,part:string,x:f32,support:int) {
    fmt.println("Tide",g.water_id,part,"target",x,support,"current",g.hero.body,
        "vel",g.hero.vy,"support",g.hero.ground,"mode",g.mode,"air",g.water.air,
        "bodies",g.count,"tick",g.ticks)
    assert(false)
}
