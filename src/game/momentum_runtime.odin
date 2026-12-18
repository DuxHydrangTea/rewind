package game

import rl "vendor:raylib"

Momentum_Session :: struct {
    prior:Game,
    session:uintptr,
    unlocked:int,
    cleared:[MOMENTUM_COUNT]bool,
    rec:^Run_Recorder,
    accum:f32,
    jump,action,neutral:bool,
    notice:f32,
    layout_key:u64,
}

momentum_session:Momentum_Session

momentum_owned :: proc(g:^Game) -> bool {
    return g!=nil && momentum_session.session==uintptr(g)
}

momentum_unlocked :: proc(g:^Game) -> int {
    return momentum_session.unlocked if momentum_owned(g) else 1
}

momentum_all_clear :: proc(g:^Game) -> bool {
    if !momentum_owned(g) { return false }
    for v in momentum_session.cleared { if !v { return false } }
    return true
}

launch_momentum :: proc(g:^Game,id:int,practice:=false) -> bool {
    if id<MOMENTUM_FIRST || id>=MOMENTUM_FIRST+MOMENTUM_COUNT { return false }
    g.rec=nil
    g.time,g.practice,g.unlocked=0,practice,0
    g.difficulty=.Standard
    if !momentum_room_load(g,id) { return false }
    g.momentum_id,g.momentum_practice=id,practice
    g.ghost_enabled,g.debug_hitboxes,g.lore_enabled=false,false,false
    return momentum_layout_ok(g)
}

momentum_shortcut :: proc() -> bool {
    return rl.IsKeyPressed(.F5) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)) &&
        (rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT))
}

momentum_reset_input :: proc() {
    s:=&momentum_session
    s.accum,s.jump,s.action,s.neutral=0,false,false,true
}

momentum_open :: proc(g:^Game) {
    assert(g.mode==.Menu && momentum_session.session==0)
    momentum_session={prior=g^,session=uintptr(g),unlocked=1}
    momentum_visit_restore(&momentum_session)
    g.rec=nil
    g.mode=.Momentum_Menu
    momentum_reset_input()
}

momentum_close :: proc(g:^Game) {
    if !momentum_owned(g) { return }
    s:=&momentum_session
    if s.rec!=nil { run_close(s.rec); free(s.rec) }
    g^=s.prior
    s^={}
}

momentum_begin :: proc(g:^Game,id:int,practice:bool) {
    s:=&momentum_session
    if !launch_momentum(g,id,practice) { return }
    if !practice {
        if s.rec==nil { s.rec=new(Run_Recorder) }
        // Chapter verification always re-simulates the native input stream.
        // No personal best or automated input archive is written.
        momentum_proof_attach(s.rec,g)
    }
    s.notice=0
    momentum_reset_input()
}

momentum_result_notice :: proc(g:^Game) -> f32 {
    return momentum_session.notice if momentum_owned(g) else 0
}

momentum_frame :: proc(g:^Game,selection:^int,cmd:Controls,b:UI_Buttons,dt:f32) {
    s:=&momentum_session
    if g.mode==.Momentum_Menu {
        if momentum_picker_back(b) || momentum_shortcut() { momentum_close(g); return }
        selection^=momentum_picker_move(selection^,b)
        n:=momentum_picker_click()
        if n>0 { selection^=n }
        if (n>0 || b.confirm || b.practice) && selection^<=s.unlocked {
            momentum_begin(g,MOMENTUM_FIRST+selection^-1,b.practice)
        }
        return
    }
    if g.mode==.Review {
        s.notice=max(0,s.notice-dt) if s.notice>=0 else min(0,s.notice+dt)
        if !g.momentum_practice && rl.IsKeyPressed(.F6) {
            s.notice=2.0 if momentum_proof_export(s.rec,g) !="" else -2.0
            return
        }
        if b.confirm || b.back { g.mode=.Momentum_Menu; g.rec=nil; momentum_reset_input() }
        return
    }
    if g.mode==.Pause || g.mode==.Over {
        if b.back { g.mode=.Momentum_Menu; g.rec=nil; momentum_reset_input() }
        else if b.reset || (g.mode==.Over && b.confirm) { momentum_begin(g,g.momentum_id,g.momentum_practice) }
        else if g.mode==.Pause && (b.pause || b.confirm) { g.mode=.Play; momentum_reset_input() }
        return
    }
    if g.mode==.Play && b.pause { g.mode=.Pause; momentum_reset_input(); return }
    if g.mode==.Rewinding && (b.skip || g.skip_fx) {
        before:=g.mode
        finish_rewind(g)
        sound_transition(before,g,true)
        momentum_reset_input()
        return
    }
    if s.neutral {
        if cmd.axis!=0 || cmd.held || cmd.push || cmd.action || b.confirm ||
           ui_key_held(ui_settings(),.Action,ui_active_pad()) { return }
        s.neutral=false
        return
    }
    s.jump=s.jump || (g.mode==.Play && cmd.jump)
    s.action=s.action || (g.mode==.Play && cmd.action)
    s.accum+=dt
    for s.accum>=STEP {
        input:=cmd
        input.jump,input.action=s.jump,s.action
        s.accum-=STEP
        s.jump,s.action=false,false
        before:=g.mode
        trip_observed_step(g,input)
        sound_transition(before,g)
        if g.mode==.Review {
            momentum_accept_portal(g,selection)
            return
        }
        if g.mode==.Over { return }
    }
}
