package game

import "core:fmt"

// The same pair of reachable real consoles from either side: old native
// priority always consumes E on rhythm, independent of which is nearer.
mixed_fixture :: proc(g:^Game) {
    rhythm_core_fixture(g)
    g.rhythm.layout.brake_count=0
    g.rhythm.layout.switches[0].box={210,487,20,45}
    g.water.layout.basin_count,g.water.layout.valve_count=1,1
    g.water.layout.basins[0]={{300,480,90,80},0,{120,0},false}
    g.water.layout.valves[0]={{174,487,20,45},0,80}
    assert(water_check(&g.level,&g.water.layout))
    water_init(g)
    g.mixed.enabled=true
}

verify_mixed_core :: proc() {
    g:Game
    mixed_fixture(&g)
    g.hero.body.x=166
    assert(water_valve_near(&g,g.hero.body)==0 && rhythm_switch_near(&g,g.hero.body)==0)
    previews:=mixed_pick(&g)
    assert(previews.kind==.Water_Valve && previews.index==0 &&
           previews.mask==((u16(1)<<uint(Mixed_Kind.Water_Valve))|(u16(1)<<uint(Mixed_Kind.Rhythm_Switch))))
    step(&g,{action=true})
    w,valid:=water_event(&g,1)
    assert(g.water.open[0] && !g.rhythm.flipped[1] && g.mixed.count==1 && g.mixed.last==Mixed_Event{.Water_Valve,0,1})
    assert(valid && w.kind==.Valve && w.index==0 && w.tick==1)

    mixed_fixture(&g)
    g.hero.body.x=202
    step(&g,{action=true})
    assert(!g.water.open[0] && g.rhythm.flipped[1] && g.water.event_seq==0)
    assert(g.mixed.count==1 && g.mixed.last==Mixed_Event{.Rhythm_Switch,0,1})
    saw:=false
    for i in 1..=g.rhythm.event_seq {
        e,ok:=rhythm_event(&g,i)
        if ok && e.kind==.Switch { assert(e.index==0 && e.tick==1); saw=true }
    }
    assert(saw)
    mixed_fixture(&g)
    g.hero.body.x=202-PW/2
    // An exact geometric tie always resolves by the stable enum order.
    pick:=mixed_pick(&g)
    assert(pick.kind==.Rhythm_Switch && pick.index==0)
    step(&g,{action=true})
    assert(!g.water.open[0] && g.rhythm.flipped[1] && g.mixed.last.kind==pick.kind)
    mixed_fixture(&g)
    g.hero.body.x=166
    g.mixed.enabled=false
    assert(mixed_pick(&g).kind==.None)
    step(&g,{action=true})
    assert(!g.water.open[0] && g.rhythm.flipped[1] && g.mixed.count==0)
    verify_mixed_cable_water()
    fmt.println("PASS Liên Khu actual multi-E both sides")
}

// Actual control opens and releases a moving cable into genuinely deep
// water. The release tick keeps the prior center exactly; on the next
// tick, paired worlds differ only by the authored water current.
verify_mixed_cable_water :: proc() {
    g:Game
    cable_safety_board(&g,false)
    g.mixed.enabled=true
    g.cable.layout.switch_count=0
    g.water.layout.basin_count=1
    g.water.layout.basins[0]={{165,430,470,155},155,{144,0},false}
    assert(water_check(&g.level,&g.water.layout))
    water_init(&g)
    for _ in 0..<19 { step(&g,{axis=1}) }
    assert(mixed_pick(&g).kind==.Cable_Attach)
    step(&g,{action=true})
    assert(cable_rider(&g) && g.mixed.last.kind==.Cable_Attach)
    for _ in 0..<34 { step(&g,{}) }
    assert(cable_rider(&g) && water_head_under(&g,g.hero.body) && mixed_pick(&g).kind==.Cable_Release)
    at:=g.hero.body
    step(&g,{jump=true,held=true})
    assert(!cable_rider(&g) && g.hero.body==at && g.hero.vy== -180 && abs(g.cable.x_drift)<=SPEED*0.50)
    still:=g
    still.water.layout.basins[0].current={}
    step(&still,{})
    step(&g,{})
    assert(g.hero.body.y<at.y && still.hero.body.x>at.x && abs(g.hero.body.x-still.hero.body.x-144*STEP)<0.01)
    fmt.println("PASS Liên Khu native cable-to-water: exact release pose, clamp, current on next step")
}
