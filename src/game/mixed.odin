package game

// Discrete published tie order, then original layout index. Distance to a
// target's center is squared; normal per-device reach still gates eligibility.
Mixed_Kind :: enum {
    None, Rhythm_Switch, Rhythm_Brake, Water_Valve, Water_Float, Belt_Echo,
    Cable_Release, Cable_Switch, Cable_Attach, Cable_Selector, Workshop_Switch, Trace_Console,
}
Mixed_Target :: struct {kind:Mixed_Kind,index:int,distance:f32,anchor:Vec,mask:u16}
Mixed_Event :: struct {kind:Mixed_Kind,index,tick:int}
Mixed_State :: struct {enabled:bool,last:Mixed_Event,count:int,digest:u64}

mixed_center :: proc(b:Rect) -> Vec { return {b.x+b.width/2,b.y+b.height/2} }

mixed_add :: proc(best:^Mixed_Target,kind:Mixed_Kind,index:int,point,target:Vec) {
    delta:=target-point
    d:=delta.x*delta.x+delta.y*delta.y
    best.mask|=u16(1)<<uint(kind)
    if best.kind==.None || d<best.distance ||
       (d==best.distance && (kind<best.kind || (kind==best.kind && index<best.index))) {
        best.kind,best.index,best.distance,best.anchor=kind,index,d,target
    }
}

mixed_rect_in_reach :: proc(p:Vec,b:Rect) -> bool {
    dx:=p.x-clamp(p.x,b.x,b.x+b.width)
    dy:=p.y-clamp(p.y,b.y,b.y+b.height)
    return dx*dx+dy*dy<=48*48
}

// Queried from the same immutable pre-step actor pose as the visible prompt.
// The chosen index alone can fire; become-blocked mounts are rechecked at
// dispatch and never substitute a second console on that same key edge.
mixed_pick :: proc(g:^Game) -> (best:Mixed_Target) {
    if !g.mixed.enabled || g.mode!=.Play { return }
    b:=g.hero.body
    p:=mixed_center(b)
    if cable_rider(g) {
        mixed_add(&best,.Cable_Release,g.cable.trip.rail,p,p)
        return
    }
    for s,i in g.rhythm.layout.switches[:g.rhythm.layout.switch_count] {
        if mixed_rect_in_reach(p,s.box) { mixed_add(&best,.Rhythm_Switch,i,p,mixed_center(s.box)) }
    }
    if g.hero.ground>=0 {
        for l,i in g.rhythm.layout.brakes[:g.rhythm.layout.brake_count] {
            if rhythm_brake_contact(l.box,b) { mixed_add(&best,.Rhythm_Brake,i,p,mixed_center(l.box)) }
        }
    }
    for v,i in g.water.layout.valves[:g.water.layout.valve_count] {
        if mixed_rect_in_reach(p,v.box) { mixed_add(&best,.Water_Valve,i,p,mixed_center(v.box)) }
    }
    if i:=water_foot_basin(g,b); i>=0 && g.water.layout.basins[i].float_echo {
        mixed_add(&best,.Water_Float,i,p,{p.x,water_surface(g,i)})
    }
    if rider:=device_belt_rider(g,g.hero); rider!=-1 {
        i:=-rider-BELT_RIDER_OFFSET
        tile:=g.level.tiles[g.devices.layout.belts[i].tile].box
        mixed_add(&best,.Belt_Echo,i,p,{clamp(p.x,tile.x,tile.x+tile.width),tile.y})
    }
    for l,i in g.cable.layout.switches[:g.cable.layout.switch_count] {
        probe:=l.box
        probe.x-=10
        probe.width+=20
        if overlap(b,probe) { mixed_add(&best,.Cable_Switch,i,p,mixed_center(l.box)) }
    }
    if g.cable.remount<=0 {
        for r,i in g.cable.layout.rails[:g.cable.layout.rail_count] {
            if abs(p.x-r.start.x)>42 || abs(b.y-r.start.y)>26 { continue }
            if _,ok,_:=cable_sweep(g,b,cable_box(r.start)); ok {
                mixed_add(&best,.Cable_Attach,i,p,{r.start.x,r.start.y+PH/2})
            }
        }
    }
    if g.hero.ground>=0 {
        for l,i in g.cable.layout.selectors[:g.cable.layout.selector_count] {
            if cable_feet(b,l.box) { mixed_add(&best,.Cable_Selector,i,p,mixed_center(l.box)) }
        }
    }
    if custom_physics(g) && !g.mechanisms.shortcut && overlap(b,g.level.editor_switch) {
        mixed_add(&best,.Workshop_Switch,0,p,mixed_center(g.level.editor_switch))
    }
    for console,i in g.trace.layout.buttons[:g.trace.layout.button_count] {
        if g.trace.tracks[console.channel].state==.Ready && mixed_rect_in_reach(p,console.box) {
            mixed_add(&best,.Trace_Console,i,p,mixed_center(console.box))
        }
    }
    return
}

mixed_applied :: proc(g:^Game,t:Mixed_Target) {
    if !g.mixed.enabled || t.kind==.None { return }
    a:=&g.mixed
    a.last={t.kind,t.index,g.ticks}
    if a.count==0 { a.digest=14695981039346656037 }
    ordered:=[?]int{g.ticks,int(t.kind),t.index,int(t.mask)}
    for n in ordered {
        a.digest=(a.digest~u64(n))*1099511628211
    }
    a.count+=1
    pk_mixed_emit(g,.Arbitration,int(t.kind),t.index,int(t.mask))
}

// Detachment never edits the box. Water drag/current and collision use the
// normal player integrator on the following active simulation step, not a
// special teleport or displacement on the release tick.
mixed_wet_release :: proc(g:^Game) {
    if !g.mixed.enabled { return }
    b:=g.hero.body
    if water_head_basin(g,b)<0 && water_foot_basin(g,b)<0 { return }
    g.hero.vy=clamp(g.hero.vy,-180,170)
    g.cable.x_drift=clamp(g.cable.x_drift,-SPEED*0.50,SPEED*0.50)
}
