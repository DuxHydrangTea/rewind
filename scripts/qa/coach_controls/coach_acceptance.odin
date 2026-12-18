package game

import "core:fmt"
import "core:testing"

qa_coach_enable :: proc(g:^Game) {
    mode:=g.mode
    g.mode=.Pause
    trip_toggle(g)
    g.mode=mode
}

// Same observe -> actual native sim -> classify order as the interactive loop.
// A test never calls kill or writes the avatar into a target pose.
qa_coach_tick :: proc(g:^Game,c:Controls={}) {
    was:=g.mode
    before:=trip_before(g,c.axis==0,true,c.jump)
    step(g,c)
    trip_after(g,before)
    if was==.Rewinding && g.mode!=.Rewinding { trip_rewind_ready(g) }
}

qa_coach_ferry_gap :: proc(g:^Game,t:^testing.T,jump_first:=false) -> bool {
    bank_end:=g.level.tiles[0].box.x+g.level.tiles[0].box.width
    jumped:=false
    for _ in 0..<220 {
        if g.mode!=.Play { break }
        jump:=jump_first && !jumped && g.hero.ground==0 && g.hero.body.x+PW>=bank_end-8
        qa_coach_tick(g,{axis=1,jump=jump,held=jump_first})
        if jump {
            jumped=g.hero.vy< -450 && g.hero.ground==GROUND_AIR
            if !testing.expect(t,jumped,"the commanded early jump must really launch before the lip") { return false }
        }
    }
    return testing.expect(t,g.mode==.Rewinding && g.death_kind==.Void && g.ferry.current==2 &&
        g.ferry.accepted==0 && jump_first==jumped,"actual void fall with the ferry parked out of reach")
}

qa_coach_wait_rewind :: proc(g:^Game,t:^testing.T) -> bool {
    tick:=g.ticks
    for _ in 0..<200 {
        if g.mode!=.Rewinding { break }
        if !testing.expect(t,!trip_view(g).active,"never show advice on a native rewind frame") { return false }
        qa_coach_tick(g)
    }
    return testing.expect(t,g.mode==.Play && g.ticks==tick)
}

@(test)
coach_acceptance_requires_opt_in_and_two_real_matching_failures :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    trip_reset()
    defer trip_reset()
    if !testing.expect(t,launch_ferry(g,801,.Solo,false) && !trip_view(g).enabled) { return }
    for i in 1..=2 {
        if !qa_coach_ferry_gap(g,t) || !qa_coach_wait_rewind(g,t) { return }
        testing.expect(t,g.lives==LIVES-i && g.serial==i && g.count==i && !trip_view(g).active,
            "disabled feature must not publish or count actual failures")
    }
    if !testing.expect(t,launch_ferry(g,801,.Solo,false)) { return }
    qa_coach_enable(g)
    testing.expect(t,trip_view(g).enabled && !trip_view(g).active)
    if !qa_coach_ferry_gap(g,t) || !qa_coach_wait_rewind(g,t) { return }
    testing.expect(t,!trip_view(g).active,"one real opted-in fail plus earlier disabled fails is still one")
    if !qa_coach_ferry_gap(g,t) || !qa_coach_wait_rewind(g,t) { return }
    v:=trip_view(g)
    testing.expect(t,v.active && v.kind==.No_Jump && v.can_practice && v.drill==.Turn &&
        g.lives==3 && g.count==2,
        "two same-spot real falls without launch produce an explicit official Turn offer")
    fmt.printf("Coach: disabled two falls silent; enabled 1 silent, 2 real void falls advised; lives=%d echoes=%d\n",
               g.lives,g.count)
}

@(test)
coach_acceptance_does_not_blame_a_real_jump_or_mix_controller_roles :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    trip_reset()
    defer trip_reset()
    if !testing.expect(t,launch_ferry(g,801,.Solo,false)) { return }
    qa_coach_enable(g)
    if !qa_coach_ferry_gap(g,t,true) || !qa_coach_wait_rewind(g,t) { return }
    if !qa_coach_ferry_gap(g,t,false) || !qa_coach_wait_rewind(g,t) { return }
    testing.expect(t,!trip_view(g).active,"a real airborne impulse cannot count as a missing jump")
    if !testing.expect(t,launch_ferry(g,801,.Duo,false)) { return }
    if !qa_coach_ferry_gap(g,t,false) || !qa_coach_wait_rewind(g,t) { return }
    testing.expect(t,!trip_view(g).active,"Solo evidence cannot qualify the Duo room despite equal geometry")
    if !qa_coach_ferry_gap(g,t,false) || !qa_coach_wait_rewind(g,t) { return }
    testing.expect(t,trip_view(g).active && trip_view(g).kind==.No_Jump)
}

qa_coach_observe :: proc(g:^Game,o:^Trip_Observer,c:Controls={}) -> Trip_Evidence {
    sample:=trip_sample(g,c.axis==0,c.jump)
    step(g,c)
    return trip_decide(o,sample,g)
}

@(test)
coach_acceptance_departed_deck_requires_old_native_support :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    cases:=[2]bool{true,false}
    for held_at_deck in cases {
        if !testing.expect(t,launch_ferry(g,803,.Duo,false)) { return }
        if !held_at_deck && !testing.expect(t,ferry_route_wait(g,620)) { return }
        if !testing.expect(t,ferry_route_board(g)) { return }
        if held_at_deck && !testing.expect(t,ferry_route_wait(g,205)) { return }
        if !testing.expect(t,ferry_route_call(g,2) && ferry_route_jump(g,868,1) &&
                           ferry_route_walk(g,924)) { return }
        o:Trip_Observer
        e:Trip_Evidence
        for i in 0..<155 {
            if g.mode!=.Play { break }
            e=qa_coach_observe(g,&o,{axis=1,dock=1 if i==0 else 0})
        }
        if !testing.expect(t,g.mode==.Rewinding && g.death_kind==.Thorns && g.rewind_ago>=0 &&
                           g.ferry.current==0 && g.ferry.target==1) { return }
        past:=past_frame(g,g.rewind_ago)
        deck:=ferry_route_deck(g)
        if held_at_deck {
            testing.expect(t,g.ticks-past.tick==600 && past.player.ground==g.ferry.layout.tile &&
                past.player.body.x+PW<deck.x && !past_clear(g,past.player) &&
                e.kind==.Departed_Ferry && e.pose==past.player.body && e.current_deck==deck &&
                e.former_deck.x==past.player.body.x && e.former_deck.y==past.player.body.y+PH,
                "the old rendered passenger really has no support at today's ferry pose")
            fmt.printf("Coach departed ferry: old actual x %.3f -> current deck left %.3f\n",
                       past.player.body.x,deck.x)
        } else {
            testing.expect(t,past.player.ground!=g.ferry.layout.tile && e.kind!=.Departed_Ferry,
                "same thorns and moving ferry are not departed-ferry evidence if old support was on land")
        }
    }
}

@(test)
coach_acceptance_slick_distance_is_same_support_neutral_motion :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    cases:=[2]bool{true,false}
    for neutral in cases {
        if !testing.expect(t,launch_momentum(g,702,false)) { return }
        o:Trip_Observer
        e:Trip_Evidence
        for _ in 0..<300 {
            if g.hero.body.x+PW*0.5>=408 { break }
            e=qa_coach_observe(g,&o,{axis=1})
            if !testing.expect(t,e.kind==.None && g.mode==.Play) { return }
        }
        if !testing.expect(t,momentum_material(g)==.Slick && g.hero.vx>200 &&
                           g.hero.body.x+PW*0.5>=408 && g.hero.ground==0) { return }
        distance:f32
        for _ in 0..<180 {
            if g.mode!=.Play { break }
            old_x,old_ground:=g.hero.body.x,g.hero.ground
            e=qa_coach_observe(g,&o,{axis=0 if neutral else 1})
            if old_ground==0 && g.hero.ground==0 { distance+=g.hero.body.x-old_x }
        }
        if !testing.expect(t,g.mode==.Rewinding && g.death_kind==.Void && distance>40) { return }
        if neutral {
            testing.expect(t,e.kind==.Slick_Coast && abs(e.distance-distance)<=0.51 &&
                e.support==g.level.tiles[0].box && e.pose.x>408,
                "only the independently measured pre-edge same-support neutral travel is stated")
            fmt.printf("Coach Slick 702: actual neutral supported %.3f px, evidence %.0f px\n",distance,e.distance)
        } else {
            testing.expect(t,e.kind!=.Slick_Coast,"continuous right input must not be called neutral coasting")
        }
    }
}

qa_coach_beam_approach :: proc(g:^Game) -> bool {
    load_room(g,4)
    for _ in 0..<3800 {
        if g.mode==.Over || g.mode==.Review { return false }
        if g.mode==.Play && g.hero.ground==3 && g.hero.body.x>=1440 {
            return g.hero.body.x<1443 && g.hero.body.x+PW<1490
        }
        c:=navigator(g)
        // Narrow the final approach, but keep all actual jumps/landings.
        if g.hero.ground==3 { c={axis=1} }
        step(g,c)
    }
    return false
}

@(test)
coach_acceptance_requires_real_live_laser_contact :: proc(t:^testing.T) {
    g:=new(Game)
    defer free(g)
    cases:=[2]bool{true,false}
    for live in cases {
        g^={}
        if !testing.expect(t,qa_coach_beam_approach(g),"the actual fifth campaign room reaches the beam approach") { return }
        for _ in 0..<480 {
            active:=beam_rect(g).width>0
            if live && active {
                // Select the start of an actual on window; don't freeze or patch the clock.
                if g.time>=2.35 && g.time - 2.35*f32(int(g.time/2.35))<0.52 { break }
            } else if !live && !active && !beam_warning(g) { break }
            step(g,{})
        }
        if !testing.expect(t,g.mode==.Play && (beam_rect(g).width>0)==live &&
                           g.hero.ground==3 && hazard_kind(g,g.hero.body)==.None) { return }
        old_serial:=g.serial
        o:Trip_Observer
        e:Trip_Evidence
        footprint_contact:=false
        for i in 0..<18 {
            if g.mode!=.Play { break }
            e=qa_coach_observe(g,&o,{axis=1,jump=i==0,held=true})
            footprint_contact=footprint_contact || overlap(g.hero.body,beam_footprint(g))
        }
        if live {
            testing.expect(t,g.serial==old_serial+1 && g.death_kind==.Laser && g.mode==.Rewinding &&
                e.kind==.Beam_Shutter && e.laser &&
                e.pose==g.bodies[g.count-1].box && overlap(e.pose,e.support),
                "actual active beam collision, not proximity or shutter restore evidence")
            fmt.printf("Coach Stage 5 beam: contact %v, footprint %v, native %v\n",e.pose,e.support,g.death_kind)
        } else {
            testing.expect(t,g.serial==old_serial && g.mode==.Play && e.kind==.None && footprint_contact,
                "the same physical crossing through an inactive footprint cannot emit a laser claim")
        }
    }
}
