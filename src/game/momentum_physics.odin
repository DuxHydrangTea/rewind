package game

import "core:math"

MOMENTUM_FIRST :: 701
MOMENTUM_COUNT :: 5
MOMENTUM_STRIPS :: 12

Momentum_Material :: enum {Grip,Slick,Rough}
Momentum_Strip :: struct {
    tile:int,
    left,right:f32,
    material:Momentum_Material,
}
Momentum_Layout :: struct {
    count:int,
    strips:[MOMENTUM_STRIPS]Momentum_Strip,
}

MOMENTUM_SLICK_ACCEL :: f32(680)
MOMENTUM_SLICK_COAST :: f32(110)
MOMENTUM_SLICK_REVERSE :: f32(820)
MOMENTUM_ROUGH_MAX :: f32(200)
MOMENTUM_ROUGH_BRAKE :: f32(2400)
MOMENTUM_AIR_STEER :: f32(420)

momentum_layout_ok :: proc(g:^Game) -> bool {
    m:=&g.momentum
    if m.count<1 || m.count>len(m.strips) || g.level.count<1 || g.level.count>MAX_TILES { return false }
    for s,i in m.strips[:m.count] {
        if s.tile<0 || s.tile>=g.level.count || (s.material!=.Slick && s.material!=.Rough) ||
           math.is_nan(s.left) || math.is_nan(s.right) || s.right-s.left<1 { return false }
        t:=g.level.tiles[s.tile]
        if t.travel!=0 || s.left<t.box.x || s.right>t.box.x+t.box.width { return false }
        for p in m.strips[:i] {
            if p.tile==s.tile && max(p.left,s.left)<min(p.right,s.right) { return false }
        }
    }
    return true
}

momentum_material :: proc(g:^Game) -> Momentum_Material {
    return momentum_material_for(g,g.hero)
}

momentum_material_for :: proc(g:^Game,p:Player) -> Momentum_Material {
    if g.momentum_id==0 || p.ground<0 || p.ground>=g.level.count { return .Grip }
    t:=g.level.tiles[p.ground].box
    if p.body.x>=t.x+t.width || p.body.x+p.body.width<=t.x ||
       abs(p.body.y+p.body.height-t.y)>0.55 { return .Grip }
    // Honor the actual remaining foot contact at a ledge. Interior seams
    // use feet center; a toe still on Slick never creates a ghost Grip step.
    x:=clamp(p.body.x+p.body.width*0.5,t.x,t.x+t.width-0.001)
    for s in g.momentum.strips[:g.momentum.count] {
        if s.tile==p.ground && x>=s.left && x<s.right { return s.material }
    }
    return .Grip
}

momentum_approach :: proc(v,target,amount:f32) -> f32 {
    if v<target { return min(target,v+amount) }
    return max(target,v-amount)
}

// Once per native simulation step, before ground is cleared by jump.
// Grip is the established movement model; only a tagged support grants carry.
momentum_horizontal :: proc(g:^Game,axis:f32) -> f32 {
    p:=&g.hero
    want:=clamp(axis,-1,1)
    if p.ground>=0 {
        m:=momentum_material(g)
        p.inertia=m!=.Grip
        switch m {
        case .Grip: p.vx=want*SPEED
        case .Slick:
            a:=MOMENTUM_SLICK_ACCEL
            if want==0 { a=MOMENTUM_SLICK_COAST }
            else if want*p.vx<0 { a=MOMENTUM_SLICK_REVERSE }
            p.vx=momentum_approach(p.vx,want*SPEED,a*STEP)
        case .Rough:
            p.vx=momentum_approach(p.vx,want*MOMENTUM_ROUGH_MAX,MOMENTUM_ROUGH_BRAKE*STEP)
        }
    } else if !p.inertia { p.vx=want*SPEED }
    else if want!=0 { p.vx=momentum_approach(p.vx,want*SPEED,MOMENTUM_AIR_STEER*STEP) }
    p.vx=clamp(p.vx,-SPEED,SPEED)
    return p.vx*STEP
}

momentum_restore_clear :: proc(g:^Game,p:Player) -> bool {
    if g.momentum_id==0 || p.vx==0 { return true }
    b:=p.body
    dx:=p.vx*STEP
    b.x=clamp(b.x+dx,0,g.level.width-PW)
    test:=p
    test.body=b
    boxes:=room_solids(g)
    for box in boxes { if x_candidate(&test,box) { solve_x(&test,box,dx) } }
    b=test.body
    if hazard_kind(g,b)!=.None { return false }
    if p.ground>=0 { return true }
    b.y+=clamp(p.vy+GRAVITY*STEP,-FALL_LIMIT,FALL_LIMIT)*STEP
    return hazard_kind(g,b)==.None
}
