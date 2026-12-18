package game

import "core:math"

FERRY_FIRST :: 801
FERRY_COUNT :: 4
FERRY_MAX_SPEED :: f32(152)
FERRY_ACCEL :: f32(800)

Ferry_Play_Mode :: enum {Solo,Duo}
Ferry_Pad :: struct {
    tile:int,
    left,right:f32,
    dock:u8,
}
Ferry_Layout :: struct {
    tile,count:int,
    docks:[3]f32, // exact left edge of the platform at each indexed stop
    start,pad_count:int,
    pads:[6]Ferry_Pad,
    exit_gate:Rect, // visibly locks only the teaching room
}
Ferry_State :: struct {
    layout:Ferry_Layout,
    current,target:int, // zero current while between docks
    speed:f32,
    accepted,arrivals,last_call_tick:int,
    blocked:bool,
    gate_tile,ride_start_serial:int,
    boarding,ride_approved:bool,
}

// Room 801 is the deliberate cooperation lesson. The gate is a real
// ordinary solid, not a portal predicate or a time-gated success cue.
ferry_install_exit :: proc(g:^Game,id:int) {
    g.ferry.gate_tile=-1
    if id!=FERRY_FIRST { return }
    l:=&g.level
    assert(l.count<len(l.tiles))
    x:=l.portal.x-66
    gate:=Rect{x,0,28,l.tiles[1].box.y}
    g.ferry.layout.exit_gate=gate
    g.ferry.gate_tile=l.count
    l.tiles[l.count]={box=gate,base=x}
    l.count+=1
}

ferry_runner_supported :: proc(g:^Game) -> bool {
    t:=g.ferry.layout.tile
    p:=g.hero
    deck:=g.level.tiles[t].box
    return p.ground==t && p.body.x<deck.x+deck.width && p.body.x+p.body.width>deck.x &&
        abs(p.body.y+p.body.height-deck.y)<=0.55
}

ferry_release_exit :: proc(g:^Game) {
    s:=&g.ferry
    assert(s.gate_tile==g.level.count-1)
    g.level.count-=1
    g.level.tiles[g.level.count]={}
    s.gate_tile=-1
    s.boarding,s.ride_approved=false,true
}

ferry_layout_ok :: proc(g:^Game) -> bool {
    a:=&g.ferry.layout
    l:=&g.level
    if l.count<2 || l.count>len(l.tiles) || a.tile<0 || a.tile>=l.count || a.count<2 || a.count>len(a.docks) ||
       a.start<1 || a.start>a.count || a.pad_count<1 || a.pad_count>len(a.pads) { return false }
    t:=l.tiles[a.tile]
    if t.flag || t.spikes!=0 || t.box.width<PW || t.box.height<=0 || math.is_nan(t.base) ||
       t.base!=a.docks[0] || t.travel!=a.docks[a.count-1]-a.docks[0] || t.box.x!=a.docks[a.start-1] { return false }
    for x,i in a.docks[:a.count] {
        if math.is_nan(x) || x<0 || x+t.box.width>l.width || (i>0 && x-a.docks[i-1]<24) { return false }
    }
    // The car itself may never cut through static terrain. Rider clearance
    // is checked live, so a safe overhanging ledge can still be authored.
    sweep:=Rect{a.docks[0],t.box.y,a.docks[a.count-1]+t.box.width-a.docks[0],t.box.height}
    for tile,i in l.tiles[:l.count] {
        if i!=a.tile && (tile.travel!=0 || overlap(sweep,tile.box)) { return false }
    }
    for p,i in a.pads[:a.pad_count] {
        if p.tile<0 || p.tile>=l.count || p.tile==a.tile || int(p.dock)<1 || int(p.dock)>a.count ||
           math.is_nan(p.left) || math.is_nan(p.right) || p.right-p.left<18 { return false }
        b:=l.tiles[p.tile]
        if p.left<b.box.x || p.right>b.box.x+b.box.width-b.spikes { return false }
        for q in a.pads[:i] {
            if p.tile==q.tile && max(p.left,q.left)<min(p.right,q.right) { return false }
        }
    }
    return true
}

ferry_solo_target :: proc(g:^Game) -> int {
    if g.ferry_id<=0 || g.ferry_mode!=.Solo || g.mode!=.Play || g.hero.ground<0 { return 0 }
    s:=&g.ferry
    p:=g.hero
    x:=p.body.x+p.body.width/2
    if p.ground==s.layout.tile {
        b:=g.level.tiles[s.layout.tile].box
        // A command from the stopped deck leaves it from a stable stance,
        // never from a scrape at an edge or from a moving car.
        if s.current<1 || s.speed!=0 || s.blocked || x<b.x+18 || x>=b.x+b.width-18 ||
           abs(p.body.y+p.body.height-b.y)>0.55 { return 0 }
        return s.current%s.layout.count+1
    }
    for pad in s.layout.pads[:s.layout.pad_count] {
        if p.ground==pad.tile && x>=pad.left && x<pad.right &&
           abs(p.body.y+p.body.height-g.level.tiles[pad.tile].box.y)<=0.55 { return int(pad.dock) }
    }
    return 0
}

ferry_request :: proc(g:^Game,c:Controls) {
    if g.mode!=.Play || g.ferry_id<=0 { return }
    s:=&g.ferry
    choice:=0
    if g.ferry_mode==.Duo { choice=int(c.dock) }
    else if c.action { choice=ferry_solo_target(g) }
    if choice<1 || choice>s.layout.count || s.target==choice { return }
    s.target=choice
    s.accepted+=1
    s.last_call_tick=g.ticks
}

ferry_approach :: proc(v,target,amount:f32) -> f32 {
    return min(target,v+amount) if v<target else max(target,v-amount)
}

ferry_allow_shift :: proc(g:^Game,deck:Rect,dx:f32) -> bool {
    for e in g.bodies[:g.count] {
        if overlap(deck,e.box) { return false }
    }
    projected:=g.hero
    if projected.ground==g.ferry.layout.tile { projected.body.x+=dx }
    else if overlap(projected.body,deck) { solve_x(&projected,deck,-dx) }
    else { return true }
    b:=projected.body
    if b.x<0 || b.x+b.width>g.level.width { return false }
    for t,i in g.level.tiles[:g.level.count] {
        if i!=g.ferry.layout.tile && overlap(b,t.box) { return false }
    }
    for e in g.bodies[:g.count] {
        if overlap(b,e.box) { return false }
    }
    return true
}

ferry_move :: proc(g:^Game) {
    if g.ferry_id<=0 || g.mode!=.Play { return }
    s:=&g.ferry
    n:=s.layout.tile
    tile:=&g.level.tiles[n]
    dest:=s.layout.docks[s.target-1]
    d:=dest-tile.box.x
    aboard:=s.gate_tile>=0 && ferry_runner_supported(g)
    // Neither an echo nor a newly returned historic pose can complete a
    // previously started passenger passage. A new trip from A can.
    if s.gate_tile>=0 && (!aboard || s.target!=2 || s.ride_start_serial!=g.serial) { s.boarding=false }
    if d==0 && s.speed==0 {
        s.current,s.blocked=s.target,false
        return
    }
    target_speed:=min(FERRY_MAX_SPEED,math.sqrt(2*FERRY_ACCEL*abs(d)))
    if d<0 { target_speed=-target_speed }
    v:=ferry_approach(s.speed,target_speed,FERRY_ACCEL*STEP)
    next:=clamp(tile.box.x+v*STEP,s.layout.docks[0],s.layout.docks[s.layout.count-1])
    // A stopped dock is exact; no timer, cycle, position jump or rounding
    // backlog. A retarget while moving first brakes in the old direction.
    if d>0 && next>=dest || d<0 && next<=dest { next,v=dest,0 }
    if next==tile.box.x { v=0 }
    dx:=next-tile.box.x
    candidate:=tile.box
    candidate.x=next
    if dx!=0 && !ferry_allow_shift(g,candidate,dx) {
        s.speed,s.blocked=0,true
        return
    }
    if s.gate_tile>=0 && s.current==1 && s.target==2 && dx>0 && aboard {
        s.boarding,s.ride_start_serial=true,g.serial
    }
    s.speed,s.blocked=v,false
    tile.box=candidate
    if g.hero.ground==n { g.hero.body.x+=dx }
    else if dx!=0 { solve_x(&g.hero,tile.box,-dx) }
    if next==dest && v==0 {
        if s.current!=s.target { s.arrivals+=1 }
        s.current=s.target
        if s.gate_tile>=0 && s.current==2 && s.boarding && ferry_runner_supported(g) {
            ferry_release_exit(g)
        }
    } else {
        s.current=0
    }
}
