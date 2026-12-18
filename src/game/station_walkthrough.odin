package game

import "core:fmt"

// Runs the actual station player inputs and normal death-to-echo pipeline.
// No player state is assigned by this walkthrough. Recorder tests can attach
// a temporary recorder to g after launch_wind and call wind_walkthrough.
verify_wind_rooms :: proc() {
    g:=new(Game)
    defer free(g)
    for id in 1..=WIND_COUNT {
        launch_wind(g,id)
        assert(g.wind_id==id && device_check(&g.level,&g.devices.layout))
        wind_walkthrough(g,id)
        assert(g.finished_run && g.mode==.Review)
        fmt.println("PASS Ga Gio #",id+5,":",wind_title(id),"through real player controls")
    }
    launch_wind(g,7)
    wind_final_entry(g,true)
    wind_final_exit(g)
    assert(g.finished_run)
    fmt.println("PASS Ga Gio recovery: spent final crumble recovery echo, then checkpoint and echo belt exit")
    wind_verify_boundaries(g)
}

wind_verify_boundaries :: proc(g:^Game) {
    // Counterfactual experiment only: leave the real room geometry intact
    // and turn off wind. The same approach cannot reach the high ledge.
    launch_wind(g,2)
    g.devices.layout.wind_count=0
    wind_test_walk(g,330)
    y:=g.hero.body.y
    high:=y
    for i in 0..<100 {
        if g.mode!=.Play { break }
        step(g,{axis=1,jump=i==0,held=true})
        high=min(high,g.hero.body.y)
        assert(g.hero.ground!=1 && !g.finished_run)
    }
    assert(y-high>=107 && y-high<=110)
    fmt.println("PASS Ga Gio #7 counterfactual: without the updraft the original jump is too low")

    // A player who spends the first crumble accidentally can still use
    // the actual void imprint to finish instead of restarting the room.
    launch_wind(g,3)
    wind_test_walk(g,277)
    wind_test_leap(g,449,1)
    wind_test_collapse_death(g)
    assert(!device_tile_live(g,1) && g.count==1)
    wind_test_walk(g,277)
    wind_test_leap(g,g.bodies[0].box.x+20,ECHO_BASE)
    wind_test_leap(g,682,2)
    wind_test_goal(g)
    assert(g.finished_run)
    fmt.println("PASS Ga Gio #8 recovery: missed crumble remains solvable via original void echo")
}

wind_walkthrough :: proc(g:^Game,id:int) {
    assert(g.wind_id==id && g.mode==.Play)
    switch id {
    case 1:
        wind_test_walk(g,356)
        wind_test_leap(g,604,1)
    case 2:
        wind_test_walk(g,330)
        wind_test_leap(g,632,1)
    case 3:
        wind_test_walk(g,277)
        wind_test_leap(g,449,1)
        wind_test_leap(g,673,2)
        assert(device_crumble_used(g,0) && !device_tile_live(g,1))
    case 4:
        wind_test_walk(g,282)
        wind_test_leap(g,451,1)
        wind_test_collapse_death(g)
        assert(!device_tile_live(g,1) && g.count==1 && g.rewinds==1)
        wind_test_walk(g,282)
        wind_test_leap(g,g.bodies[0].box.x+8,ECHO_BASE)
        wind_test_leap(g,677,3)
    case 5:
        wind_test_walk(g,368)
        x:=g.hero.body.x
        for _ in 0..<90 { step(g,{}) }
        assert(g.hero.ground==1 && g.hero.body.x>x+78)
        wind_test_walk(g,695)
        wind_test_leap(g,790,2)
    case 6:
        wind_test_walk(g,379)
        wind_test_mark_belt(g,1)
        wind_test_recovery(g)
        wind_test_ride_echo(g,0,1,533,704,2)
    case 7:
        wind_final_entry(g,false)
        wind_final_exit(g)
    }
    wind_test_goal(g)
}

wind_final_entry :: proc(g:^Game,failed:bool) {
    wind_test_walk(g,287)
    wind_test_leap(g,565,1)
    if failed {
        wind_test_collapse_death(g)
        assert(!device_tile_live(g,1) && g.count==1)
        wind_test_walk(g,287)
        wind_test_leap(g,g.bodies[0].box.x+5,ECHO_BASE)
    }
    wind_test_leap(g,774,3)
    assert(g.level.checkpoint==3)
    assert(device_crumble_used(g,0) && !device_tile_live(g,1))
}

// Wait in a different safe far-belt position for slightly over five simulated
// seconds so the subsequent deliberate imprint rewinds to the *far* shore.
wind_final_exit :: proc(g:^Game) {
    wind_test_walk(g,817)
    for _ in 0..<650 { step(g,{axis=wind_test_axis(g,817)}) }
    wind_test_walk(g,775)
    past:=g.count
    wind_test_mark_belt(g,3)
    wind_test_recovery(g)
    assert(g.hero.body.x>706-PW && g.level.checkpoint==3 && g.count==past+1)
    // An echo waits rather than pushing into the briefly rewound actor.
    // Hop back over it so the cargo can reach the stop unimpeded.
    if g.hero.body.x>=g.bodies[past].box.x { wind_test_leap(g,727,3) }
    wind_test_ride_echo(g,past,3,852,1022,4)
    wind_test_goal(g)
}

wind_test_axis :: proc(g:^Game,x:f32)->f32 {
    if abs(g.hero.body.x-x)<1.7 { return 0 }
    return 1 if g.hero.body.x<x else -1
}

wind_test_walk :: proc(g:^Game,x:f32) {
    for _ in 0..<850 {
        if g.mode!=.Play { break }
        a:=wind_test_axis(g,x)
        if a==0 { return }
        step(g,{axis=a,held=true})
    }
    wind_test_state(g,"walk",x,-2)
    assert(false)
}

// End only at a real grounded contact, not at an airborne checkpoint.
wind_test_leap :: proc(g:^Game,x:f32,support:int) {
    assert(g.mode==.Play && g.hero.ground>=0)
    for i in 0..<450 {
        step(g,{axis=wind_test_axis(g,x),jump=i==0,held=true})
        if g.mode!=.Play { break }
        if i>0 && g.hero.ground>=0 {
            if g.hero.ground==support { return }
            break
        }
    }
    wind_test_state(g,"leap",x,support)
    assert(false)
}

wind_test_state :: proc(g:^Game,part:string,x:f32,support:int) {
    fmt.println("Ga Gio",g.wind_id,part,"target",x,support,"current",g.hero.body,
        "support",g.hero.ground,"mode",g.mode,"bodies",g.count,"tick",g.ticks)
}

wind_test_recovery :: proc(g:^Game) {
    for _ in 0..<230 {
        if g.mode==.Play { return }
        step(g,{})
    }
    wind_test_state(g,"rewind",0,-2)
    assert(false)
}

wind_test_collapse_death :: proc(g:^Game) {
    original:=g.serial
    for _ in 0..<230 {
        if g.serial>original {
            wind_test_recovery(g)
            return
        }
        step(g,{})
    }
    wind_test_state(g,"collapse",0,-2)
    assert(false)
}

wind_test_mark_belt :: proc(g:^Game,tile:int) {
    assert(g.hero.ground==tile && device_belt_rider(g,g.hero)< -1)
    old:=g.count
    step(g,{action=true})
    assert(g.count==old+1 && g.bodies[old].ferry< -1)
}

wind_test_ride_echo :: proc(g:^Game,echo,belt:int,launch_x,exit_x:f32,exit_tile:int) {
    original:=g.bodies[echo].box.x
    floor:=g.level.tiles[belt].box
    dest:=floor.x+floor.width-PW
    for _ in 0..<680 {
        if abs(g.bodies[echo].box.x-dest)<0.02 { break }
        step(g,{axis=wind_test_axis(g,launch_x),held=true})
    }
    if abs(g.bodies[echo].box.x-dest)>=0.02 {
        fmt.println("Cargo did not reach stop:",g.wind_id,"echo",g.bodies[echo].box,"target",dest,"player",g.hero.body)
    }
    assert(g.bodies[echo].box.x>original+70 && abs(g.bodies[echo].box.x-dest)<0.02)
    wind_test_walk(g,launch_x)
    wind_test_leap(g,g.bodies[echo].box.x-8,ECHO_BASE+echo)
    wind_test_leap(g,exit_x,exit_tile)
}

wind_test_goal :: proc(g:^Game) {
    for _ in 0..<480 {
        if g.finished_run { return }
        if g.mode!=.Play { break }
        step(g,{axis=1,held=true})
    }
    wind_test_state(g,"exit",g.level.portal.x,-2)
    assert(false)
}
