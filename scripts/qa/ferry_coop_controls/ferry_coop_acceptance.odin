package game

import "core:fmt"
import "core:testing"
import rl "vendor:raylib"

qa_dock_box :: proc(g:^Game) -> Rect { return g.level.tiles[g.ferry.layout.tile].box }

qa_rewind_does_not_dispatch :: proc(g:^Game,t:^testing.T,denied:u8) {
    dock,box,clock,tick:=g.ferry,qa_dock_box(g),g.time,g.ticks
    row:=g.bodies[g.count-1]
    testing.expect(t,g.mode==.Rewinding && g.rewind_count>8 && rewind_actor(g,0).body==row.box)
    visible_old:=rewind_actor(g,1).body
    testing.expect(t,abs(visible_old.x-row.box.x)>60 || abs(visible_old.y-row.box.y)>25)
    unchanged:=true
    frames:=0
    for _ in 0..<180 {
        if g.mode!=.Rewinding { break }
        // Even a manufactured continuous command is dead while rewinding;
        // the separate native-window test exercises physical release edges.
        step(g,{dock=denied,action=true})
        frames+=1
        unchanged=unchanged && g.ferry==dock && qa_dock_box(g)==box &&
            g.time==clock && g.ticks==tick && g.bodies[g.count-1]==row
    }
    testing.expect(t,frames>=20 && unchanged && g.mode==.Play,
        "neither real collider, target, speed, time nor retained lethal echo moves during the displayed rewind")
    fmt.printf("Dispatch real death %d: %d rewind ticks, ferry x=%.3f target=%d speed=%.2f unchanged\n",
        g.serial,frames,box.x,dock.target,dock.speed)
}

@(test)
coop_actual_four_room_routes_in_both_controller_modes :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    layouts:[4]Level
    circuits:[4]Ferry_Layout
    completed:=0
    for mode in Ferry_Play_Mode {
        for id in FERRY_FIRST..<FERRY_FIRST+FERRY_COUNT {
            testing.expect(t,launch_ferry(g,id,mode,false))
            pos:=id-FERRY_FIRST
            if mode==.Solo {
                layouts[pos],circuits[pos]=g.level,g.ferry.layout
            } else {
                testing.expect(t,layouts[pos]==g.level && circuits[pos]==g.ferry.layout,
                    "the same authored physical layout and dock circuits apply in both modes")
            }
            ok:=ferry_walkthrough(g,id)
            testing.expect(t,ok && g.finished_run && g.ferry.accepted>0 &&
                g.mode==.Review && g.lives==LIVES-g.serial)
            if ok { completed+=1 }
            fmt.printf("Dispatch room %d %v normal route: %d active ticks / %d accepted calls / %d deaths\n",
                id,mode,g.ticks,g.ferry.accepted,g.serial)
            if id==FERRY_FIRST+FERRY_COUNT-1 {
                via,portal:=g.ferry.current,g.level.portal
                testing.expect(t,via==2 && launch_ferry(g,id,mode,false))
                other:=ferry_walkthrough(g,id,true)
                testing.expect(t,other && g.finished_run && g.ferry.current==3 && g.level.portal==portal)
                if other { completed+=1 }
                fmt.printf("Dispatch room %d %v distinct direct route: %d ticks, departed from dock %d\n",
                    id,mode,g.ticks,g.ferry.current)
            }
        }
    }
    testing.expect(t,completed==2*(FERRY_COUNT+1))
}

@(test)
coop_parked_neutral_runner_cannot_clear_first_portal :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    testing.expect(t,launch_ferry(g,FERRY_FIRST,.Duo,false))
    dock,box:=g.ferry,qa_dock_box(g)
    // More than 30 seconds of real active time: no background oscillator.
    for _ in 0..<3960 { step(g,{}) }
    testing.expect(t,g.ferry==dock && qa_dock_box(g)==box && g.ferry.current==2)
    testing.expect(t,ferry_route_walk(g,223))
    step(g,{jump=true,held=true,axis=1,action=true})
    for _ in 0..<215 {
        if g.mode!=.Play { break }
        step(g,{axis=1,held=true,action=true})
    }
    testing.expect(t,g.mode==.Rewinding && g.serial==1 && g.death_kind==.Void &&
        !g.finished_run && g.ferry==dock && qa_dock_box(g)==box,
        "runner jump and E are insufficient while operator stays neutral")
    if g.mode==.Rewinding { qa_rewind_does_not_dispatch(g,t,1) }
    testing.expect(t,g.lives==LIVES-1 && g.ferry==dock)
    step(g,{dock=1})
    testing.expect(t,g.ferry.accepted==dock.accepted+1 && g.ferry.target==1)
}

@(test)
coop_actual_rider_delta_and_parked_ferry_stay_at_dock :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    testing.expect(t,launch_ferry(g,801,.Duo,false))
    if !testing.expect(t,ferry_route_board(g)) { return }
    f:=g.ferry.layout.tile
    deck:=qa_dock_box(g)
    testing.expect(t,g.hero.ground==f && g.ferry.current==1)
    testing.expect(t,abs(g.hero.body.y+PH-deck.y)<0.01)
    x,accepted:=g.hero.body.x,g.ferry.accepted
    max_error:f32
    for n in 0..<850 {
        last_x,last_deck:=g.hero.body.x,qa_dock_box(g).x
        step(g,{dock=2 if n==0 else 0})
        max_error=max(max_error,abs((g.hero.body.x-last_x)-(qa_dock_box(g).x-last_deck)))
        if g.ferry.current==2 { break }
    }
    testing.expect(t,g.mode==.Play && g.hero.ground==f && g.ferry.current==2 &&
        g.ferry.target==2 && g.ferry.accepted==accepted+1 && max_error<0.001)
    testing.expect(t,abs(g.hero.body.x-x-(g.ferry.layout.docks[1]-deck.x))<0.04)
    rest,state,at:=qa_dock_box(g),g.ferry,g.hero.body
    // Rider stays grounded for another twenty seconds, no manual brake or
    // second operator packet. Re-sending the settled target is a no-op.
    for n in 0..<2400 { step(g,{dock=2 if n==0 else 0}) }
    testing.expect(t,qa_dock_box(g)==rest && g.ferry==state && g.hero.body==at && g.hero.ground==f)
    testing.expect(t,ferry_route_jump(g,868,1) && ferry_route_portal(g) && g.finished_run)
    fmt.printf("Dispatch positive ride: %.3f px total, largest carry error %.7fpx, then indefinitely parked\n",
        rest.x-deck.x,max_error)
}

qa_thorn_fall :: proc(g:^Game,request_near:bool) {
    for j in 0..<155 {
        if g.mode!=.Play { break }
        step(g,{axis=1,dock=1 if request_near && j==0 else 0})
    }
}

@(test)
coop_two_real_thorn_deaths_preserve_moving_world_and_exact_support :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    testing.expect(t,launch_ferry(g,FERRY_FIRST+2,.Duo,false))
    if !testing.expect(t,ferry_route_wait(g,620) && ferry_route_board(g) &&
        ferry_route_call(g,2) && ferry_route_jump(g,868,1) && ferry_route_walk(g,924)) { return }
    qa_thorn_fall(g,true)
    if !testing.expect(t,g.mode==.Rewinding && g.death_kind==.Thorns && g.serial==1 && g.count==1 &&
        g.ferry.current==0 && g.ferry.target==1 && g.ferry.speed<0 && g.lives==LIVES-1) { return }
    first:=g.bodies[0]
    testing.expect(t,first.ferry==-1)
    qa_rewind_does_not_dispatch(g,t,2)
    old,at:=g.ferry,qa_dock_box(g)
    step(g,{})
    testing.expect(t,g.ferry.target==1 && g.ferry.accepted==old.accepted && qa_dock_box(g).x<at.x,
        "resume continues the world command from today's pose, not the old frame or a queued rewind command")
    if !testing.expect(t,ferry_route_board(g)) { return }
    before:=g.ferry.accepted
    if !testing.expect(t,ferry_route_call(g,2) && g.ferry.accepted==before+1 &&
        ferry_route_jump(g,868,1)) { return }
    if !testing.expect(t,ferry_route_walk(g,first.box.x-PW*0.65) &&
        ferry_route_jump(g,first.box.x+PW*0.52,ECHO_BASE)) { return }
    testing.expect(t,g.hero.ground==ECHO_BASE && g.bodies[0]==first)
    testing.expect(t,ferry_route_wait(g,18) && abs(g.hero.body.y+PH-first.box.y)<0.01)
    qa_thorn_fall(g,true)
    if !testing.expect(t,g.mode==.Rewinding && g.death_kind==.Thorns && g.serial==2 && g.count==2 &&
        g.ferry.current==0 && g.ferry.target==1 && g.ferry.speed<0 && g.lives==LIVES-2) { return }
    second:=g.bodies[1]
    testing.expect(t,g.bodies[0]==first && second.ferry==-1 && second.box.x>first.box.x+25)
    qa_rewind_does_not_dispatch(g,t,2)
    testing.expect(t,g.bodies[0]==first && g.bodies[1]==second &&
        g.count==2 && g.lives==LIVES-2 && !g.finished_run)
}

@(test)
coop_binding_conflicts_are_detected_without_changing_settings :: proc(t:^testing.T) {
    clean:=ui_default_settings()
    k,a,bad:=ferry_key_conflict(&clean)
    testing.expect(t,!bad)
    for key in ([3]rl.KeyboardKey{.ONE,.TWO,.THREE}) {
        c:=clean
        testing.expect(t,ui_bind_key(&c,.Jump,key))
        before:=c
        k,a,bad=ferry_key_conflict(&c)
        testing.expect(t,bad && k==key && a==.Jump && c==before)
    }
}

@(test)
coop_real_old_deck_pose_stays_visible_but_cannot_be_restored :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    testing.expect(t,launch_ferry(g,803,.Duo,false))
    if !testing.expect(t,ferry_route_board(g) && ferry_route_wait(g,205) &&
        ferry_route_call(g,2) && ferry_route_jump(g,868,1) && ferry_route_walk(g,924)) { return }
    qa_thorn_fall(g,true)
    if !testing.expect(t,g.mode==.Rewinding && g.death_kind==.Thorns && g.rewind_ago>=0) { return }
    nominal:=past_frame(g,g.rewind_ago)
    old_deck:=g.ferry.layout.docks[0]
    current:=qa_dock_box(g)
    testing.expect(t,g.ticks-nominal.tick==600 && nominal.player.ground==g.ferry.layout.tile &&
        nominal.player.body.x>=old_deck && nominal.player.body.x<old_deck+current.width)
    testing.expect(t,nominal.player.body.x+PW<current.x && !past_clear(g,nominal.player),
        "the actual five-second-old rider has lost today's physical ferry support")
    chosen:=g.preview
    testing.expect(t,!g.preview_exact && past_clear(g,chosen) && chosen.body!=nominal.player.body &&
        rewind_actor(g,1).body==nominal.player.body,"keep actual old silhouette while choosing an actually supported destination")
    qa_rewind_does_not_dispatch(g,t,2)
    testing.expect(t,g.hero.body==chosen.body && past_clear(g,g.hero) &&
        hazard_kind(g,g.hero.body)==.None && qa_dock_box(g)==current)
    fmt.printf("Dispatch fallback: active age %d, historical deck passenger x=%.3f, today x=%.3f, restored x=%.3f\n",
        g.ticks-nominal.tick,nominal.player.body.x,current.x,chosen.body.x)
    serial:=g.serial
    for _ in 0..<20 { step(g,{}) }
    testing.expect(t,g.mode==.Play && g.serial==serial && g.hero.ground==g.ferry.layout.tile &&
        qa_dock_box(g).x<current.x,"the actual safe substitute remains rideable after control resumes")
}

@(test)
coop_midtravel_new_target_brakes_before_reversing :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    testing.expect(t,launch_ferry(g,801,.Duo,false))
    step(g,{dock=1})
    for _ in 0..<70 { step(g,{}) }
    before:=qa_dock_box(g).x
    speed,accepted:=g.ferry.speed,g.ferry.accepted
    testing.expect(t,speed==-152 && g.ferry.current==0)
    step(g,{dock=2})
    testing.expect(t,g.ferry.target==2 && g.ferry.accepted==accepted+1 && g.ferry.current==0 &&
        qa_dock_box(g).x<before && abs(g.ferry.speed-speed-f32(800)/120)<0.002)
    furthest:=before
    largest:f32
    reversed:=false
    for _ in 0..<540 {
        x:=qa_dock_box(g).x
        step(g,{})
        next:=qa_dock_box(g).x
        if g.ferry.speed>0 { reversed=true }
        largest=max(largest,abs(next-x))
        furthest=min(furthest,next)
        if g.ferry.current==2 { break }
    }
    testing.expect(t,reversed && g.ferry.current==2 && g.ferry.target==2 && g.ferry.speed==0 &&
        qa_dock_box(g).x==686 && largest<=f32(152)/120+0.002 &&
        before-furthest>10 && before-furthest<20)
    fmt.printf("Dispatch real retarget: %.4f px momentum beyond command, largest active-tick step %.7f px\n",before-furthest,largest)
}
