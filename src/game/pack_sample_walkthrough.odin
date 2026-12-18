package game

import "core:fmt"

Sample_Walk :: struct {
    g:^Game,
    trace:^Editor_Proof,
}

// Simulate the same controls as play. Play-only input words can optionally
// be replayed by the native Workshop verifier; cosmetic rewind ticks are
// advanced separately rather than encoded as player input.
sample_pack_walkthrough :: proc(g:^Game,i:int,alternate:=false,trace:^Editor_Proof=nil) {
    assert(g.mode==.Play && i>=0 && i<SAMPLE_PACK_ROOMS)
    p:=Sample_Walk{g,trace}
    switch i {
    case 0: sample_walk_echo(&p)
    case 1: sample_walk_ferry(&p)
    case 2: sample_walk_wind(&p,alternate)
    case 3: sample_walk_valve(&p)
    case 4: sample_walk_foundry(&p)
    }
    sample_goal(&p)
}

sample_input :: proc(p:^Sample_Walk,c:Controls) {
    g:=p.g
    assert(g.mode==.Play)
    if p.trace!=nil {
        n:=p.trace.len
        assert(n<ED_PROOF_CAP)
        p.trace.tape[n]=editor_encode(c)
        p.trace.len=n+1
    }
    step(g,c)
    if g.mode==.Rewinding {
        for _ in 0..<260 {
            if g.mode!=.Rewinding { break }
            step(g,{})
        }
        assert(g.mode!=.Rewinding)
    }
}

sample_walk_echo :: proc(p:^Sample_Walk) {
    g:=p.g
    for _ in 0..<240 {
        sample_input(p,{axis=1,held=true})
        if g.count>0 { break }
    }
    assert(g.count==1 && g.rewinds==1 && g.death_kind==.Thorns && g.mode==.Play)
    ledge:=sample_tile(g,17,7)
    echo:=g.bodies[0].box
    sample_walk_to(p,echo.x-70)
    sample_leap(p,echo.x+4,ECHO_BASE)
    sample_leap(p,562,ledge)
}

sample_walk_ferry :: proc(p:^Sample_Walk) {
    g:=p.g
    f:=sample_tile(g,5,9)
    assert(g.level.tiles[f].travel>0)
    sample_walk_to(p,227)
    for _ in 0..<560 {
        if g.level.tiles[f].box.x<=357 { break }
        sample_input(p,{})
    }
    sample_ferry_land(p,f)
    begin:=g.level.tiles[f].box.x
    for _ in 0..<560 {
        fbox:=g.level.tiles[f].box
        if fbox.x>=430 && abs(fbox.x-begin)>22 && g.hero.body.x>=fbox.x+15 { break }
        sample_input(p,{axis=sample_axis(g,fbox.x+27)})
    }
    assert(g.hero.ground==f && abs(g.level.tiles[f].box.x-begin)>22)
    sample_leap(p,678,sample_tile(g,10,9))
}

sample_ferry_land :: proc(p:^Sample_Walk,id:int) {
    g:=p.g
    for n in 0..<180 {
        r:=g.level.tiles[id].box
        sample_input(p,{axis=sample_axis(g,r.x+14),jump=n==0,held=true})
        if g.hero.ground==id { return }
        if n>1 && g.hero.ground>=0 { break }
    }
    sample_fail(p,"moving ferry",0,id)
}

sample_walk_wind :: proc(p:^Sample_Walk,alternate:bool) {
    g:=p.g
    low:=sample_tile(g,17,9)
    high:=sample_tile(g,9,6)
    if alternate {
        sample_walk_to(p,710)
        sample_leap(p,845,low)
        sample_walk_to(p,837)
        sample_leap(p,986,low)
        assert(g.count==0)
        return
    }
    sample_walk_to(p,372)
    for n in 0..<17 { sample_input(p,{jump=n==0,held=true}) }
    sample_finish_leap(p,546,high,false)
    sample_walk_to(p,701)
    sample_leap(p,995,low)
    assert(g.count==0)
}

sample_walk_valve :: proc(p:^Sample_Walk) {
    g:=p.g
    sample_open_valve(p)
    sample_walk_to(p,945,true)
    sample_settle(p,sample_tile(g,15,7))
    assert(g.count==0 && g.water.open[0] && sample_water_marker(g,.Valve))
}

sample_walk_foundry :: proc(p:^Sample_Walk) {
    g:=p.g
    sample_open_valve(p)
    sample_walk_to(p,744,true)
    flag:=sample_tile(g,11,8)
    sample_settle(p,flag)
    assert(g.level.checkpoint==flag && g.water.open[0])
    // Record a safe far-bank return before placing a belt echo.
    for _ in 0..<625 { sample_input(p,{}) }
    sample_walk_to(p,866)
    assert(device_belt_rider(g,g.hero)< -1)
    sample_input(p,{action=true})
    assert(g.rewinds==1 && g.count==1 && g.hero.body.x>640)
    slot:=device_belt_for(g,sample_tile(g,14,8))
    assert(slot>=0)
    floor:=g.level.tiles[g.devices.layout.belts[slot].tile].box
    dest:=floor.x+floor.width-PW
    origin:=g.bodies[0].box.x
    for _ in 0..<560 {
        if abs(g.bodies[0].box.x-dest)<0.03 { break }
        sample_input(p,{axis=sample_axis(g,979)})
    }
    assert(g.bodies[0].box.x>origin+130 && abs(g.bodies[0].box.x-dest)<0.03)
    sample_walk_to(p,979)
    sample_leap(p,dest-9,ECHO_BASE)
    sample_leap(p,1107,sample_tile(g,17,6))
    assert(sample_water_marker(g,.Valve) && sample_device_marker(g,.First_Carry))
}

sample_open_valve :: proc(p:^Sample_Walk) {
    g:=p.g
    sample_walk_to(p,205)
    before:=water_surface(g,0)
    assert(water_valve_near(g,g.hero.body)==0)
    sample_input(p,{action=true})
    for _ in 0..<200 {
        if g.water.depth[0]==g.water.target[0] { break }
        sample_input(p,{})
    }
    assert(g.water.open[0] && water_surface(g,0)<before-100)
}

sample_tile :: proc(g:^Game,col,row:int)->int {
    x:=f32(col*ED_WORLD_CELL+ED_WORLD_CELL/2)
    y:=f32(row*ED_WORLD_CELL)
    for tile,i in g.level.tiles[:g.level.count] {
        b:=tile.box
        if b.x<=x && x<b.x+b.width && b.y==y && b.height>0 { return i }
    }
    assert(false)
    return -1
}

sample_axis :: proc(g:^Game,x:f32)->f32 {
    if abs(g.hero.body.x-x)<1.7 { return 0 }
    return 1 if g.hero.body.x<x else -1
}

sample_walk_to :: proc(p:^Sample_Walk,x:f32,held:=false) {
    g:=p.g
    for _ in 0..<1050 {
        if g.mode!=.Play { break }
        a:=sample_axis(g,x)
        if a==0 { return }
        sample_input(p,{axis=a,held=held})
    }
    sample_fail(p,"move",x,-2)
}

sample_settle :: proc(p:^Sample_Walk,n:int) {
    g:=p.g
    for _ in 0..<250 {
        if g.mode!=.Play { break }
        if g.hero.ground==n { return }
        sample_input(p,{})
    }
    sample_fail(p,"settle",0,n)
}

sample_leap :: proc(p:^Sample_Walk,x:f32,n:int) {
    sample_finish_leap(p,x,n,true)
}

sample_finish_leap :: proc(p:^Sample_Walk,x:f32,n:int,press:bool) {
    g:=p.g
    assert(g.mode==.Play && (!press || g.hero.ground>=0))
    for t in 0..<420 {
        sample_input(p,{axis=sample_axis(g,x),jump=press && t==0,held=true})
        if g.mode!=.Play { break }
        if t>0 && g.hero.ground>=0 {
            if g.hero.ground==n { return }
            break
        }
    }
    sample_fail(p,"leap",x,n)
}

sample_goal :: proc(p:^Sample_Walk) {
    g:=p.g
    for _ in 0..<530 {
        if g.finished_run { return }
        if g.mode!=.Play { break }
        sample_input(p,{axis=1,held=true})
    }
    sample_fail(p,"exit",g.level.portal.x,-2)
}

sample_water_marker :: proc(g:^Game,k:Water_Event_Kind)->bool {
    for seq in 1..=g.water.event_seq {
        e,ok:=water_event(g,seq)
        if ok && e.kind==k { return true }
    }
    return false
}
sample_device_marker :: proc(g:^Game,k:Device_Event_Kind)->bool {
    for seq in 1..=g.devices.event_seq {
        e,ok:=device_event(g,seq)
        if ok && e.kind==k { return true }
    }
    return false
}

sample_fail :: proc(p:^Sample_Walk,part:string,x:f32,n:int) {
    g:=p.g
    fmt.println("Sample pack",part,"target",x,n,"actor",g.hero.body,"ground",g.hero.ground,
        "mode",g.mode,"air",g.water.air,"echoes",g.count,"t",g.ticks)
    assert(false)
}
