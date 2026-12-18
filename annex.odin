package main

// Optional, deterministic teaching rooms. No save or campaign data is touched.
annex_count :: 3
Annex_State :: struct {
    solids:[4]Rect,
    lore, rail_flash, reclaim_time, imprint_flash:f32,
    rail_from, rail_to:Vec,
    reclaim_serial:int,
    bouncing, inverted, relay, bridge_return:bool,
    mirror_serial:int,
}

ANNEX_NAMES :: [annex_count]string{"COUNTERWEIGHT","CONDUCTIVE RAIL","THE RETURN SIGNAL"}
ANNEX_START :: Vec{118,528}
ANNEX_RELAY :: Rect{1018,222,67,75}
ANNEX_CEILING :: Rect{907,208,222,20}
ANNEX_BOUNCE :: Rect{734,573,66,8}
ANNEX_FIELD :: Rect{915,222,222,359}
ANNEX_MIRROR :: Vec{551,518}
ANNEX_EMITTER :: Vec{420,542}
ANNEX_RECEIVER :: Vec{894,217}

annex_load :: proc(g:^Game,index:int) {
    if index<1 || index>annex_count { return }
    g.annex_id=index
    g.annex={}
    g.level={}
    g.level.high_ferry=-1
    g.practice=true
    g.count,g.serial,g.history_at,g.history_count=0,0,0,0
    g.ticks,g.rewinds,g.beacon_returns=0,0,0
    g.finished_run=false
    g.fading,g.fade,g.scroll,g.beacon_notice={},0,0,0
    g.lives=life_limit(g.difficulty)
    switch index {
    case 1:
        build(&g.level, []Row{{0,580,655,0,0,1},{655,428,625,0,0,0}})
        g.annex.solids[0]={487,575,130,14}
    case 2:
        build(&g.level, []Row{{0,570,680,0,0,1},{680,428,600,0,0,0}})
    case 3:
        build(&g.level, []Row{{0,580,435,0,0,1},{700,580,580,0,0,0}})
        g.level.portal={1052,260}
        g.annex.solids[2]=ANNEX_CEILING
        g.annex.solids[3]={850,423,41,157}
    }
    annex_refresh(g)
    spawn(g)
}

annex_stamp :: proc(g:^Game)->Rect {
    if g.annex_id==2 { return {223,515,147,56} }
    return {216,525,159,56}
}

annex_archive :: proc(g:^Game)->Rect {
    if g.annex_id==2 { return {164,511,43,65} }
    return {140,510,43,72}
}

annex_lever :: proc(g:^Game)->Rect {
    if g.annex_id==2 { return {447,519,55,55} }
    if g.annex_id==3 { return {395,522,40,59} }
    return {}
}

annex_anchor :: proc(g:^Game)->Vec {
    if g.annex_id==2 { return {643,477} }
    return ANNEX_MIRROR
}

annex_weight :: proc(g:^Game)->int {
    n:=0
    plate:=annex_stamp(g)
    for e in g.bodies[:g.count] {
        feet:=Rect{e.box.x,e.box.y+PH-2,PW,4}
        if overlap(plate,feet) { n+=1 }
    }
    return min(n,2)
}

annex_contact :: proc(i:int)->Rect {
    return {649+f32(i)*21,503,5,13}
}

annex_bridge_echo :: proc(g:^Game)->int {
    if g.annex_id!=3 { return -1 }
    for e,i in g.bodies[:g.count] {
        if e.number==g.annex.mirror_serial && abs(e.box.x-ANNEX_MIRROR.x)<0.5 &&
           abs(e.box.y-ANNEX_MIRROR.y)<0.5 { return i }
    }
    return -1
}

annex_ray_to_receiver :: proc(g:^Game)->bool {
    i:=annex_bridge_echo(g)
    if i<0 { return false }
    e:=g.bodies[i].box
    mirror:=Vec{e.x+e.width*0.5,e.y+e.height*0.5}
    if abs(mirror.y-ANNEX_EMITTER.y)>2 || mirror.x<=ANNEX_EMITTER.x { return false }
    dy:=ANNEX_RECEIVER.y-mirror.y
    return dy<0 && abs(mirror.x-dy-ANNEX_RECEIVER.x)<2
}

annex_power :: proc(g:^Game)->bool {
    if g.annex_id==3 { return annex_ray_to_receiver(g) }
    if g.annex_id!=2 { return false }
    for e in g.bodies[:g.count] {
        if overlap(e.box,annex_contact(0)) && overlap(e.box,annex_contact(1)) { return true }
    }
    return false
}

annex_refresh :: proc(g:^Game) {
    if g.annex_id==2 {
        g.annex.solids[1]={}
        if !annex_power(g) { g.annex.solids[1]={1003,219,24,209} }
    }
}

annex_solids :: proc(g:^Game)->[]Rect {
    if g.annex_id==0 { return nil }
    return g.annex.solids[:]
}

annex_can_exit :: proc(g:^Game)->bool {
    if g.annex_id!=3 { return true }
    return g.annex.relay && g.annex.bridge_return
}

annex_move_lift :: proc(g:^Game) {
    lift:=&g.annex.solids[0]
    weight:=annex_weight(g)
    target:=575-f32(weight)*66
    if weight==2 { target=441 }
    delta:=clamp(target-lift.y,-200*STEP,200*STEP)
    lift.y+=delta
    if g.hero.ground==ANNEX_BASE { g.hero.body.y+=delta }
}

annex_magnet :: proc(g:^Game) {
    if g.annex_id==1 || annex_power(g) { return }
    a:=&g.annex
    pad:=annex_stamp(g)
    dst:=annex_anchor(g)
    for j:=g.count-1; j>=0; j-=1 {
        e:=&g.bodies[j]
        if !overlap(e.box,pad) { continue }
        target:=Rect{dst.x,dst.y,PW,PH}
        if overlap(target,g.hero.body) { return }
        for b,k in g.bodies[:g.count] {
            if k!=j && overlap(b.box,target) { return }
        }
        a.rail_from={e.box.x+PW*0.5,e.box.y+PH*0.5}
        a.rail_to={dst.x+PW*0.5,dst.y+PH*0.5}
        a.rail_flash=1.10
        e.box,e.anchor,e.ferry=target,dst.x,-1
        if g.annex_id==3 { a.mirror_serial=e.number }
        if g.hero.ground==ECHO_BASE+j { g.hero.ground=GROUND_AIR }
        annex_refresh(g)
        return
    }
}

annex_nearest :: proc(g:^Game)->int {
    j:=-1
    best:=f32(104*104)
    for e,i in g.bodies[:g.count] {
        dx,dy:=e.box.x-g.hero.body.x,e.box.y-g.hero.body.y
        if dx*dx+dy*dy<best { j,best=i,dx*dx+dy*dy }
    }
    return j
}

annex_reset_reclaim :: proc(g:^Game) {
    g.annex.reclaim_serial,g.annex.reclaim_time=0,0
}

annex_reclaim :: proc(g:^Game) {
    if g.annex_id!=2 { return }
    i:=annex_nearest(g)
    if i<0 { annex_reset_reclaim(g); return }
    e:=g.bodies[i]
    a:=&g.annex
    if a.reclaim_time<=0 || a.reclaim_serial!=e.number {
        a.reclaim_serial,a.reclaim_time=e.number,3.0
        return
    }
    g.fading,g.fade=e,0.48
    for j in i+1..<g.count { g.bodies[j-1]=g.bodies[j] }
    g.count-=1
    if g.hero.ground==ECHO_BASE+i { g.hero.ground=GROUND_AIR }
    else if g.hero.ground>ECHO_BASE+i && g.hero.ground<AUX_BASE { g.hero.ground-=1 }
    annex_reset_reclaim(g)
    annex_refresh(g)
}

annex_tick :: proc(g:^Game,cmd:Controls) {
    if g.annex_id==0 { return }
    a:=&g.annex
    a.lore=max(0,a.lore-STEP)
    a.rail_flash=max(0,a.rail_flash-STEP)
    a.imprint_flash=max(0,a.imprint_flash-STEP)
    a.reclaim_time=max(0,a.reclaim_time-STEP)
    if a.reclaim_time>0 {
        i:=annex_nearest(g)
        if i<0 || g.bodies[i].number!=a.reclaim_serial { annex_reset_reclaim(g) }
    }
    if g.annex_id==1 { annex_move_lift(g) }
    if !cmd.action { return }
    if cmd.push { annex_reclaim(g); return }
    b:=g.hero.body
    if overlap(b,annex_archive(g)) { a.lore=6; return }
    if overlap(b,annex_lever(g)) { annex_magnet(g); return }
    if overlap(b,annex_stamp(g)) && g.hero.ground>=0 { kill(g,.Annex) }
}

annex_echo :: proc(g:^Game) {
    if g.annex_id==0 || g.count<=0 { return }
    if overlap(g.bodies[g.count-1].box,annex_stamp(g)) { g.annex.imprint_flash=0.60 }
    // Once installed, the unique bridge/mirror cannot be the echo that fades
    // when a long practice session fills the ledger. Keep the new death too.
    serial:=g.annex.mirror_serial
    if g.annex_id==3 && serial>0 && g.count==MAX_BODIES &&
       g.fading.number==serial && annex_bridge_echo(g)<0 {
        old:=g.bodies[0]
        g.bodies[0]=g.fading
        g.fading=old
    }
    annex_refresh(g)
}

annex_inversion_for :: proc(g:^Game,b:Rect)->bool {
    return g.annex_id==3 && annex_power(g) &&
       b.x+PW*0.5>=ANNEX_FIELD.x && b.x+PW*0.5<=ANNEX_FIELD.x+ANNEX_FIELD.width &&
       b.y+PH*0.5>=ANNEX_FIELD.y && b.y+PH*0.5<=ANNEX_FIELD.y+ANNEX_FIELD.height
}

annex_oneway :: proc(g:^Game)->bool { return g.annex_id==2 }

annex_land :: proc(p:^Player,box:Rect,id:int,dy,old_bottom,dir:f32,oneway:bool) {
    if !overlap(p.body,box) { return }
    if oneway && (dy<=0 || old_bottom>box.y+0.55) { return }
    if dy>0 {
        p.body.y=box.y-p.body.height
        if dir>0 { p.ground=id; if p.vy>260 { p.squash=0.23 } }
    } else if dy<0 {
        p.body.y=box.y+box.height
        if dir<0 { p.ground=id; if p.vy<(-260) { p.squash=0.23 } }
    }
    p.vy=0
}

// Compatibility probe for the engine; full Annex stepping passes the original foot.
annex_solve_echo_y :: proc(g:^Game,p:^Player,box:Rect,id:int) {
    dir:=f32(-1) if g.annex.inverted else 1
    annex_land(p,box,id,p.vy,p.body.y+p.body.height-p.vy*STEP,dir,annex_oneway(g))
}

annex_jump :: proc(g:^Game,cmd:Controls,dir:f32) {
    p:=&g.hero
    if p.ground>=0 { p.grace=COYOTE }
    else { p.grace=max(0,p.grace-STEP) }
    if cmd.jump { p.buffer=BUFFER }
    else { p.buffer=max(0,p.buffer-STEP) }
    if p.buffer>0 && p.grace>0 {
        p.grace,p.buffer,p.vy,p.squash=0,0,-dir*JUMP,-0.16
        p.ground=GROUND_AIR
    }
    if !cmd.held && !g.annex.bouncing && p.vy*dir<(-255) { p.vy=-dir*255 }
    p.vy=clamp(p.vy+dir*GRAVITY*STEP,-920,FALL_LIMIT)
}

annex_adv :: proc(g:^Game,cmd:Controls)->bool {
    if g.annex_id==0 { return false }
    p:=&g.hero
    inv:=annex_inversion_for(g,p.body)
    if inv!=g.annex.inverted {
        g.annex.inverted=inv
        p.ground,p.grace,p.buffer=GROUND_AIR,0,0
    }
    dir:=f32(-1) if inv else 1
    annex_jump(g,cmd,dir)
    old_bottom:=p.body.y+p.body.height
    dx,dy:=cmd.axis*SPEED*STEP,p.vy*STEP
    if cmd.axis!=0 { p.face=cmd.axis }
    if p.ground>=0 { p.stride+=abs(cmd.axis)*STEP*16 }
    p.squash*=0.91
    p.body.x=clamp(p.body.x+dx,0,g.level.width-PW)
    for t in g.level.tiles[:g.level.count] { solve_x(p,t.box,dx) }
    for box in annex_solids(g) { solve_x(p,box,dx) }
    if !annex_oneway(g) {
        for e in g.bodies[:g.count] { solve_x(p,e.box,dx) }
    }
    p.ground=GROUND_AIR
    p.body.y+=dy
    for t,i in g.level.tiles[:g.level.count] { annex_land(p,t.box,i,dy,old_bottom,dir,false) }
    for e,i in g.bodies[:g.count] { annex_land(p,e.box,ECHO_BASE+i,dy,old_bottom,dir,annex_oneway(g)) }
    for box,i in annex_solids(g) { annex_land(p,box,ANNEX_BASE+i,dy,old_bottom,dir,false) }
    if g.annex.bouncing && (p.vy>=0 || inv) { g.annex.bouncing=false }
    return true
}

annex_post :: proc(g:^Game) {
    if g.annex_id!=3 { return }
    p:=&g.hero
    a:=&g.annex
    foot:=Rect{p.body.x,p.body.y+PH-4,PW,6}
    if p.ground>=0 && !a.inverted && overlap(foot,ANNEX_BOUNCE) {
        p.vy,p.ground,p.grace,p.buffer=-920,GROUND_AIR,0,0
        a.bouncing=true
    }
    if !a.relay && annex_power(g) && overlap(p.body,ANNEX_RELAY) {
        a.relay=true
        g.level.portal=ANNEX_START
    }
    i:=annex_bridge_echo(g)
    if a.relay && i>=0 && p.ground==ECHO_BASE+i { a.bridge_return=true }
}

annex_title :: proc(id:int)->string {
    names:=ANNEX_NAMES
    return names[clamp(id,1,annex_count)-1]
}

annex_hazard :: proc(_: ^Game, _: Rect)->bool { return false }
