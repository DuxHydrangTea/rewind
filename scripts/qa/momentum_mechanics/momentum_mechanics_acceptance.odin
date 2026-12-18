package game

import "core:fmt"
import "core:testing"

// These fixtures use the real step/Level/rewind code in an isolated copy.
// The long flat lab is deliberately not presented as an authored-room clear.
qa_movement_world :: proc(g:^Game,rows:[]Row,m:Momentum_Material) {
    load_room(g,0)
    build(&g.level,rows)
    g.momentum_id=MOMENTUM_FIRST
    g.momentum={}
    g.momentum.count=1
    t:=g.level.tiles[0].box
    g.momentum.strips[0]={tile=0,left=t.x,right=t.x+t.width,material=m}
    spawn(g)
}

qa_flat_momentum :: proc(g:^Game,m:Momentum_Material) {
    qa_movement_world(g,[]Row{{0,580,2200,0,0,1}},m)
}

qa_movement_finish_rewind :: proc(g:^Game, t:^testing.T) {
    tick:=g.ticks
    for _ in 0..<220 {
        if g.mode!=.Rewinding { break }
        step(g,{})
    }
    testing.expect(t,g.mode==.Play && g.ticks==tick,"rewind display advances, never active world ticks")
}

@(test)
momentum_accepts_three_exact_stopping_curves :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    cases:=[3]struct {
        material:Momentum_Material,
        accel,peak,brake,distance:f32,
        stop:int,
    }{
        {.Grip,0,288,0,0,1},
        {.Rough,2400,200,2400,7.5,10},
        {.Slick,680,288,110,375.81875,315},
    }
    for q in cases {
        qa_flat_momentum(g,q.material)
        testing.expect(t,momentum_material(g)==q.material)
        ramp_error:f32
        for n in 1..=80 {
            step(g,{axis=1})
            expected:=q.peak if q.accel==0 else min(q.peak,f32(n)*q.accel/120)
            ramp_error=max(ramp_error,abs(g.hero.vx-expected))
        }
        testing.expect(t,ramp_error<0.02,"independent per-tick forward ramp matches the stated 120 Hz acceleration")
        begin:=g.hero.body.x
        initial:=g.ticks
        displacement,velocity,last:=f32(0),q.peak,g.hero.body.x
        speed_error,position_error:f32
        runout_ticks:=0
        monotone:=true
        for n in 1..=q.stop+12 {
            step(g,{})
            velocity=0 if q.brake==0 else max(0,velocity-q.brake/120)
            displacement+=velocity/120
            speed_error=max(speed_error,abs(velocity-g.hero.vx))
            position_error=max(position_error,abs(g.hero.body.x-begin-displacement))
            monotone=monotone && g.hero.body.x>=last
            last=g.hero.body.x
            if runout_ticks==0 && g.hero.vx==0 { runout_ticks=n }
        }
        fmt.printf("Traction %v: stop=%d ticks; distance=%.5f px; max velocity error=%.5f; max position error=%.5f\n",
            q.material,runout_ticks,g.hero.body.x-begin,speed_error,position_error)
        testing.expect(t,g.mode==.Play && g.hero.ground==0 && g.serial==0 && monotone)
        testing.expect(t,g.ticks-initial==q.stop+12 && runout_ticks==q.stop)
        testing.expect(t,speed_error<0.02 && position_error<0.06 && abs(g.hero.body.x-begin-q.distance)<0.06)
    }
}

@(test)
momentum_accepts_same_height_seams_and_real_reversal :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    qa_flat_momentum(g,.Rough)
    g.momentum.count=3
    g.momentum.strips[0]={tile=0,left=0,right=260,material=.Rough}
    g.momentum.strips[1]={tile=0,left=260,right=830,material=.Slick}
    g.momentum.strips[2]={tile=0,left=830,right=2200,material=.Grip}
    seen:[3]bool
    seam_ticks:=0
    for seam_ticks<530 {
        seam_ticks+=1
        at:=g.hero.body.x+PW/2
        expected:Momentum_Material=.Rough if at<260 else .Slick if at<830 else .Grip
        testing.expect(t,g.hero.ground==0 && momentum_material(g)==expected)
        seen[int(expected)]=true
        if expected==.Grip { break }
        step(g,{axis=1})
    }
    testing.expect(t,seen==[3]bool{true,true,true},"real crossing, three materials on the same support")
    qa_flat_momentum(g,.Slick)
    for _ in 0..<80 { step(g,{axis=1}) }
    x:=g.hero.body.x
    step(g,{axis=-1})
    testing.expect(t,abs(g.hero.vx-(288-f32(820)/120))<0.02 && g.hero.body.x>x)
    travel,reverse_tick:=g.hero.body.x-x,0
    for n in 2..=65 {
        step(g,{axis=-1})
        if g.hero.vx<0 {
            reverse_tick=n
            break
        }
        travel=max(travel,g.hero.body.x-x)
    }
    fmt.printf("Slick reversal: continued %.3f px after opposite input; changes direction on tick %d\n",travel,reverse_tick)
    testing.expect(t,reverse_tick>=42 && reverse_tick<=44 && travel>45 && !g.finished_run,
        "opposite input does not instantaneously reverse actual movement")
}

@(test)
momentum_accepts_real_jump_edge_and_wall :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    qa_flat_momentum(g,.Slick)
    for _ in 0..<80 { step(g,{axis=1}) }
    x,y:=g.hero.body.x,g.hero.body.y
    step(g,{jump=true,held=true})
    // The no-axis launch tick itself takes one grounded coast increment.
    carry:=288-f32(110)/120
    testing.expect(t,g.hero.ground==GROUND_AIR && g.hero.inertia && abs(g.hero.vx-carry)<0.02)
    testing.expect(t,g.hero.body.y<y && abs(g.hero.body.x-x-carry/120)<0.02)
    for _ in 0..<8 { step(g,{held=true}) }
    testing.expect(t,abs(g.hero.vx-carry)<0.02 && abs(g.hero.body.x-x-9*carry/120)<0.03)
    step(g,{axis=-1,held=true})
    testing.expect(t,abs(g.hero.vx-(carry-f32(420)/120))<0.02 && g.hero.body.x>x+23)
    qa_flat_momentum(g,.Grip)
    for _ in 0..<80 { step(g,{axis=1}) }
    x=g.hero.body.x
    step(g,{jump=true,held=true})
    testing.expect(t,g.hero.ground==GROUND_AIR && !g.hero.inertia && g.hero.body.x==x,
        "a no-input ordinary Grip jump does not inherit horizontal motion")

    qa_movement_world(g,[]Row{{0,540,460,0,0,1},{0,680,1800,0,0,0}},.Slick)
    crossed:=false
    for _ in 0..<240 {
        step(g,{axis=1})
        if g.hero.ground==GROUND_AIR {
            crossed=true
            break
        }
    }
    testing.expect(t,crossed && g.mode==.Play && g.hero.body.x>=460-0.02 &&
        g.hero.inertia && abs(g.hero.vx-288)<0.02,"actual walk-off retains slick horizontal motion")
    x=g.hero.body.x
    for _ in 0..<8 { step(g,{}) }
    testing.expect(t,g.hero.ground==GROUND_AIR && abs(g.hero.body.x-x-8*f32(2.4))<0.03)

    qa_movement_world(g,[]Row{{0,580,2200,0,0,1},{460,430,40,0,0,0}},.Slick)
    g.level.width=2200
    g.level.portal={2058,526}
    for _ in 0..<230 {
        step(g,{axis=1})
        if abs(g.hero.body.x+PW-460)<0.02 { break }
    }
    testing.expect(t,g.mode==.Play && abs(g.hero.body.x+PW-460)<0.02 && g.hero.vx==0)
    x=g.hero.body.x
    for _ in 0..<22 { step(g,{axis=1}) }
    for _ in 0..<5 { step(g,{}) }
    testing.expect(t,g.hero.body.x==x && g.hero.vx==0 && !overlap(g.hero.body,g.level.tiles[1].box),
        "a real wall kills inward speed, no penetration or latent release")
    step(g,{axis=-1})
    testing.expect(t,g.hero.vx<0 && g.hero.body.x<x)
}

@(test)
momentum_accepts_two_ordinary_deaths_and_grippy_echo :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    // Unmodified first Campaign geometry under the real opt-in traction
    // mode, with a single full-width Slick strip until the thorn ledge.
    // All movement/deaths/support here come from actual step inputs.
    load_room(g,0)
    g.momentum_id=MOMENTUM_FIRST
    g.momentum.count=1
    floor:=g.level.tiles[0].box
    g.momentum.strips[0]={tile=0,left=floor.x,right=floor.x+floor.width,material=.Slick}
    lives:=g.lives
    for _ in 0..<220 {
        if g.mode!=.Play { break }
        step(g,{axis=1})
    }
    testing.expect(t,g.mode==.Rewinding && g.serial==1 && g.count==1 &&
        g.rewinds==1 && g.lives==lives-1 && g.death_kind==.Thorns)
    if g.mode!=.Rewinding || g.count!=1 { return }
    corpse:=g.bodies[0]
    testing.expect(t,corpse.box==g.hero.body && corpse.ferry==-1)
    testing.expect(t,rewind_actor(g,0).body==corpse.box &&
        rewind_actor(g,1).body.x<corpse.box.x-60)
    qa_movement_finish_rewind(g,t)
    for _ in 0..<210 {
        if g.hero.body.x>=corpse.box.x-138 { break }
        step(g,{axis=1})
    }
    landed:=false
    for n in 0..<97 {
        step(g,{axis=1 if n<20 else -1,jump=n==0,held=true})
        if g.hero.ground==ECHO_BASE {
            landed=true
            break
        }
        if g.mode!=.Play || g.serial!=1 { break }
    }
    if !landed { fmt.println("Echo landing fixture:",g.hero.body,"ground",g.hero.ground,"velocity",g.hero.vx,"echo",corpse.box) }
    testing.expect(t,landed && momentum_material(g)==.Grip)
    if !landed { return }
    x:=g.hero.body.x
    for _ in 0..<25 { step(g,{}) }
    testing.expect(t,g.hero.ground==ECHO_BASE && g.hero.body.x==x && g.hero.vx==0 && g.bodies[0]==corpse,
        "solid echo is usable Grip terrain, not a sliding corpse or a stale ground pose")
    for _ in 0..<145 {
        if g.mode!=.Play { break }
        step(g,{axis=1})
    }
    testing.expect(t,g.mode==.Rewinding && g.serial==2 && g.count==2 &&
        g.rewinds==2 && g.lives==lives-2 && g.death_kind==.Thorns)
    if g.mode!=.Rewinding || g.count!=2 { return }
    fresh:=g.bodies[1]
    testing.expect(t,corpse==g.bodies[0] && fresh.box==g.hero.body && fresh.number==2 && fresh.box.x>corpse.box.x+12)
    qa_movement_finish_rewind(g,t)
    testing.expect(t,g.count==2 && g.bodies[0]==corpse && g.bodies[1]==fresh,
        "both actual deaths leave exact solid bodies even after the second animated return")
}

@(test)
momentum_accepts_old_visual_path_but_never_stale_checkpoint_carry :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    load_room(g,2)
    g.momentum_id=MOMENTUM_FIRST
    g.momentum.count=1
    ferry:=g.level.tiles[1].box
    g.momentum.strips[0]={tile=1,left=ferry.x,right=ferry.x+ferry.width,material=.Slick}
    // Focused impossible-history fixture, separate from the real-input
    // two-death test: every past pose was on the ferry before it departed.
    g.hero.ground=1
    g.hero.body.y=ferry.y-PH
    g.hero.vx,g.hero.inertia=288,true
    for n in 0..<95 {
        g.ticks=n
        g.hero.body.x=321+f32(n)*0.5
        add_past(g)
    }
    g.ticks,g.time=95,1.92
    move_ferry(g)
    now:=g.level.tiles[1].box
    g.hero.body.x=368.5
    kill(g,.Thorns)
    testing.expect(t,g.mode==.Rewinding && g.preview_ago==-1)
    testing.expect(t,rewind_actor(g,0).body.x==368.5 && rewind_actor(g,1).body.x==321)
    testing.expect(t,abs(rewind_actor(g,0.5).body.x-344.75)<0.001)
    testing.expect(t,g.preview.vx==0 && !g.preview.inertia && rewind_transfer(g)>0)
    qa_movement_finish_rewind(g,t)
    x:=g.hero.body.x
    testing.expect(t,g.hero.vx==0 && !g.hero.inertia && past_clear(g,g.hero) && g.level.tiles[1].box==now)
    for _ in 0..<20 { step(g,{}) }
    testing.expect(t,g.hero.body.x==x && g.hero.vx==0 && g.mode==.Play,
        "beacon fallback cannot leak momentum recorded on a lost support")
}

qa_momentum_saved_history :: proc(g:^Game,unsafe:bool) -> (oldest,substitute:Player) {
    qa_movement_world(g,[]Row{{0,560,750,100,0,1}},.Slick)
    thorns:=spike_rect(g.level.tiles[0])
    oldest=g.hero
    oldest.body.x=thorns.x-PW-1 if unsafe else 280
    oldest.vx,oldest.inertia=288,true
    substitute=oldest
    substitute.body.x-=5
    g.hero=oldest
    g.ticks=1
    add_past(g)
    g.hero=substitute
    for n in 2..=600 {
        g.ticks=n
        add_past(g)
    }
    g.ticks=601
    // The two archived points are real-looking but deliberately distinct
    // from the fatal pose. This is a focused selected-state/safety fixture.
    g.hero.body.x=thorns.x+9
    kill(g,.Thorns)
    return
}

@(test)
momentum_accepts_exact_velocity_and_safe_older_replacement :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    exact,_:=qa_momentum_saved_history(g,false)
    testing.expect(t,g.mode==.Rewinding && g.preview_exact && g.preview.vx==288 &&
        g.preview.body==exact.body && g.preview.inertia)
    qa_movement_finish_rewind(g,t)
    testing.expect(t,g.hero.vx==288 && g.hero.inertia && g.hero.body==exact.body)
    step(g,{})
    testing.expect(t,abs(g.hero.body.x-exact.body.x-(288-f32(110)/120)/120)<0.03 &&
        g.serial==1,"safe exact sample resumes its earned speed")

    unsafe,alternative:=qa_momentum_saved_history(g,true)
    testing.expect(t,past_clear(g,unsafe) && !momentum_restore_clear(g,unsafe),
        "only next horizontal step hits a thorn; the stored box itself is clear")
    testing.expect(t,g.mode==.Rewinding && !g.preview_exact && g.preview_ago>=0 &&
        g.preview.body==alternative.body && g.preview.vx==0 && !g.preview.inertia,
        "a different safe archived pose must drop stale momentum")
    end_pose:=rewind_actor(g,1)
    testing.expect(t,end_pose.body==unsafe.body && end_pose.vx==288 && rewind_transfer(g)>0,
        "the unsafe recorded last pose is still shown, not rewritten into the restore pose")
    qa_movement_finish_rewind(g,t)
    x:=g.hero.body.x
    for _ in 0..<12 { step(g,{}) }
    testing.expect(t,x==alternative.body.x && g.hero.body.x==x && g.hero.vx==0 && g.serial==1)
}

@(test)
momentum_accepts_matched_starting_speed_comparison :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    for mat in ([3]Momentum_Material{.Grip,.Rough,.Slick}) {
        qa_flat_momentum(g,mat)
        axis:=f32(1) if mat==.Rough else f32(200)/288
        for _ in 0..<80 { step(g,{axis=axis}) }
        initial:=g.hero.vx
        testing.expect(t,abs(initial-200)<0.001)
        x:=g.hero.body.x
        n:=0
        for _ in 0..<232 {
            n+=1
            step(g,{})
            if g.hero.vx==0 { break }
        }
        observed:=g.hero.body.x-x
        count:=219 if mat==.Slick else 10 if mat==.Rough else 1
        distance:=f32(180.985417) if mat==.Slick else 7.5 if mat==.Rough else 0
        testing.expect(t,g.hero.vx==0 && abs(observed-distance)<0.04 && n==count)
        fmt.printf("Matched initial %.3f px/s %v: %d ticks / %.5f px, stopping threshold vx==0\n",initial,mat,n,observed)
    }
}
