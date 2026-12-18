package game

import rl "vendor:raylib"

FERRY_OPERATOR_KEYS :: [3]rl.KeyboardKey{.ONE,.TWO,.THREE}

Ferry_Session :: struct {
    session:uintptr,
    prior:Game,
    pick:Ferry_Play_Mode,
    unlocked:[Ferry_Play_Mode]int,
    cleared:[Ferry_Play_Mode][FERRY_COUNT]bool,
    rec:^Run_Recorder,
    layout_key:u64,
    accum,notice:f32,
    jump,action,neutral:bool,
    dock:u8,
}

ferry_session:Ferry_Session

ferry_owned :: proc(g:^Game) -> bool {
    return g!=nil && ferry_session.session==uintptr(g)
}

ferry_menu_mode :: proc(g:^Game) -> Ferry_Play_Mode {
    return ferry_session.pick if ferry_owned(g) else g.ferry_mode
}

ferry_unlocked :: proc(g:^Game,mode:Ferry_Play_Mode) -> int {
    return ferry_session.unlocked[mode] if ferry_owned(g) else 1
}

ferry_all_clear :: proc(g:^Game) -> bool {
    if !ferry_owned(g) { return false }
    for cleared in ferry_session.cleared[g.ferry_mode] { if !cleared { return false } }
    return true
}

ferry_result_notice :: proc(g:^Game) -> f32 {
    return ferry_session.notice if ferry_owned(g) else 0
}

ferry_has_storage :: proc(g:^Game) -> bool {
    return ferry_owned(g) && ferry_session.layout_key!=0
}

ferry_key_conflict :: proc(s:^UI_Bindings) -> (key:rl.KeyboardKey,action:UI_Action,conflict:bool) {
    keys:=FERRY_OPERATOR_KEYS
    for k in keys {
        for a in UI_Action {
            if s.keys[a]==k || (s.aliases && ui_alias_key(a)==k) { return k,a,true }
        }
    }
    return .KEY_NULL,.Left,false
}

ferry_operator_ready :: proc(g:^Game) -> bool {
    if !ferry_owned(g) || g.mode!=.Play || g.ferry_mode!=.Duo || ferry_session.neutral || ui_focus.waiting { return false }
    _,_,conflict:=ferry_key_conflict(ui_settings())
    return !conflict
}

ferry_operator_held :: proc() -> bool {
    keys:=FERRY_OPERATOR_KEYS
    for k in keys { if rl.IsKeyDown(k) { return true } }
    return false
}

ferry_operator_edge :: proc(g:^Game) -> u8 {
    keys:=FERRY_OPERATOR_KEYS
    if !ferry_operator_ready(g) { return 0 }
    for i in 0..<g.ferry.layout.count { if rl.IsKeyPressed(keys[i]) { return u8(i+1) } }
    return 0
}

ferry_shortcut :: proc() -> bool {
    return rl.IsKeyPressed(.F4) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)) &&
        (rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT))
}

launch_ferry :: proc(g:^Game,id:int,mode:Ferry_Play_Mode=.Solo,practice:=false) -> bool {
    if id<FERRY_FIRST || id>=FERRY_FIRST+FERRY_COUNT || (mode!=.Solo && mode!=.Duo) { return false }
    g.rec=nil
    g.time,g.practice,g.unlocked=0,practice,0
    g.difficulty=.Standard
    if !ferry_room_load(g,id) { return false }
    ferry_install_exit(g,id)
    if !ferry_layout_ok(g) { return false }
    g.ferry_id,g.ferry_mode,g.ferry_practice=id,mode,practice
    g.ferry.current,g.ferry.target=g.ferry.layout.start,g.ferry.layout.start
    g.ghost_enabled,g.debug_hitboxes,g.lore_enabled=false,false,false
    return true
}

ferry_reset_input :: proc() {
    s:=&ferry_session
    s.accum,s.jump,s.action,s.dock,s.neutral=0,false,false,0,true
}

ferry_open :: proc(g:^Game) {
    assert(g.mode==.Menu && ferry_session.session==0)
    ferry_session={prior=g^,session=uintptr(g),unlocked={.Solo=1,.Duo=1}}
    ferry_visit_restore(&ferry_session)
    g.rec=nil
    g.mode=.Ferry_Menu
    ferry_reset_input()
}

ferry_close :: proc(g:^Game) {
    if !ferry_owned(g) { return }
    s:=&ferry_session
    if s.rec!=nil { run_close(s.rec); free(s.rec) }
    g^=s.prior
    s^={}
}

ferry_begin :: proc(g:^Game,id:int,mode:Ferry_Play_Mode,practice:bool) {
    _,_,conflict:=ferry_key_conflict(ui_settings())
    if mode==.Duo && conflict { return }
    s:=&ferry_session
    if !launch_ferry(g,id,mode,practice) { return }
    if !practice {
        if s.rec==nil { s.rec=new(Run_Recorder) }
        ferry_proof_attach(s.rec,g)
    }
    s.notice=0
    ferry_reset_input()
}

ferry_to_picker :: proc(g:^Game) {
    g.mode,g.rec=.Ferry_Menu,nil
    ferry_reset_input()
}

ferry_frame :: proc(g:^Game,selection:^int,cmd:Controls,b:UI_Buttons,dt:f32) {
    s:=&ferry_session
    if g.mode==.Ferry_Menu {
        if ferry_picker_back(b) || ferry_shortcut() { ferry_close(g); return }
        if mode,clicked:=ferry_picker_mode_click(); clicked { s.pick=mode; return }
        if rl.IsKeyPressed(.F7) {
            s.pick=.Duo if s.pick==.Solo else .Solo
            selection^=min(max(1,selection^),s.unlocked[s.pick])
            return
        }
        selection^=ferry_picker_move(selection^,b)
        n:=ferry_picker_click()
        if n>0 { selection^=n }
        if (n>0 || b.confirm || b.practice) && selection^<=s.unlocked[s.pick] {
            ferry_begin(g,FERRY_FIRST+selection^-1,s.pick,b.practice)
        }
        return
    }
    if g.mode==.Review {
        s.notice=max(0,s.notice-dt) if s.notice>=0 else min(0,s.notice+dt)
        if !g.ferry_practice && rl.IsKeyPressed(.F6) {
            s.notice=2.0 if ferry_proof_export(s.rec,g)!="" else -2.0
            return
        }
        if b.confirm || b.back { ferry_to_picker(g) }
        return
    }
    _,_,conflict:=ferry_key_conflict(ui_settings())
    bad:=g.ferry_mode==.Duo && conflict
    if g.mode==.Pause || g.mode==.Over {
        if b.back { ferry_to_picker(g) }
        else if !bad {
            if b.reset || (g.mode==.Over && b.confirm) { ferry_begin(g,g.ferry_id,g.ferry_mode,g.ferry_practice) }
            else if g.mode==.Pause && (b.pause || b.confirm) { g.mode=.Play; ferry_reset_input() }
        }
        return
    }
    if g.mode==.Play && (b.pause || bad) { g.mode=.Pause; ferry_reset_input(); return }
    if g.mode==.Rewinding && (b.skip || g.skip_fx) {
        before:=g.mode
        finish_rewind(g)
        sound_transition(before,g,true)
        ferry_reset_input()
        return
    }
    if s.neutral {
        if cmd.axis!=0 || cmd.held || cmd.push || cmd.action || b.confirm ||
           ui_key_held(ui_settings(),.Action,ui_active_pad()) || (g.ferry_mode==.Duo && ferry_operator_held()) { return }
        s.neutral=false
        return
    }
    if g.mode==.Play {
        s.jump=s.jump || cmd.jump
        s.action=s.action || cmd.action
        if dock:=ferry_operator_edge(g); dock>0 && (s.dock==0 || dock<s.dock) { s.dock=dock }
    }
    s.accum+=dt
    for s.accum>=STEP {
        input:=cmd
        input.jump,input.action,input.dock=s.jump,s.action,s.dock
        s.accum-=STEP
        s.jump,s.action,s.dock=false,false,0
        before:=g.mode
        trip_observed_step(g,input)
        sound_transition(before,g)
        if g.mode==.Review { ferry_accept_portal(g,selection); return }
        if g.mode==.Over { return }
        if before==.Rewinding && g.mode==.Play { ferry_reset_input(); return }
    }
}
