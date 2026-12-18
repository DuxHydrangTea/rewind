package game

import "core:fmt"
import "core:os"

verify_ferry_core :: proc() {
    prior_cfg,loaded:=ui_settings_state,ui_settings_loaded
    ui_settings_state,ui_settings_loaded=ui_default_settings(),true
    defer { ui_settings_state,ui_settings_loaded=prior_cfg,loaded }
    g:Game
    assert(launch_ferry(&g,801,.Duo))
    s:=&g.ferry
    t:=&g.level.tiles[s.layout.tile]
    parked_before:=t.box
    for _ in 0..<2048 { step(&g,{}) }
    assert(t.box==parked_before && s.speed==0 && s.current==s.target && s.accepted==0)
    assert(s.current==2)
    step(&g,{axis=1,dock=1})
    assert(s.accepted==1 && s.target==1 && t.box.x<parked_before.x && s.current==0)
    for _ in 0..<75 { step(&g,{dock=1}) } // same requested target isn't another change
    assert(s.accepted==1 && s.current==0 && s.speed<0)
    before:=t.box.x
    step(&g,{dock=2})
    assert(s.accepted==2 && s.target==2 && t.box.x<before && abs(t.box.x-before)<=FERRY_MAX_SPEED*STEP+0.001)
    for _ in 0..<800 { step(&g,{}) }
    assert(s.current==2 && s.target==2 && s.speed==0 && t.box==parked_before && s.arrivals==1)
    // Native rewind only changes the actor. Neither accepted call nor deck
    // pose/velocity advances during any of the effect's visible snapshots.
    step(&g,{dock=1})
    for _ in 0..<12 { step(&g,{axis=1}) }
    old:=g.ferry
    box:=t.box
    kill(&g,.Thorns)
    assert(g.mode==.Rewinding && g.count==1 && g.lives==LIVES-1)
    for _ in 0..<8 {
        step(&g,{dock=2})
        assert(g.ferry==old && t.box==box)
    }
    finish_rewind(&g)
    assert(g.mode==.Play && g.ferry==old && t.box==box)
    step(&g,{})
    assert(t.box.x<box.x && s.target==1)
    g.mode=.Pause
    old=g.ferry
    box=t.box
    for _ in 0..<200 { step(&g,{dock=2}) }
    assert(g.ferry==old && t.box==box)
    assert(launch_ferry(&g,801,.Solo))
    step(&g,{dock=1})
    assert(g.ferry.target==2 && g.ferry.accepted==0)
    sset:=ui_default_settings()
    _,_,unsafe:=ferry_key_conflict(&sset)
    assert(!unsafe)
    assert(ui_bind_key(&sset,.Jump,.TWO))
    ck,action,conflict:=ferry_key_conflict(&sset)
    assert(conflict && ck==.TWO && action==.Jump)
    fmt.println("PASS Ferry: parked indefinitely; bounded live reversal; no duplicate target; unchanged rewind/pause world pose; isolated Solo and conflict diagnosis")
}

verify_ferry_progress :: proc() {
    prior_cfg,loaded:=ui_settings_state,ui_settings_loaded
    ui_settings_state,ui_settings_loaded=ui_default_settings(),true
    defer { ui_settings_state,ui_settings_loaded=prior_cfg,loaded }
    tmp,e:=os.mkdir_temp("","rewind-ferry-progress-*",context.allocator)
    assert(e==nil && tmp!="")
    defer { os.remove_all(tmp); delete(tmp) }
    prior,set:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
    defer delete(prior)
    defer {
        if set { assert(os.set_env("REWIND_SAVE_DIR",prior)==nil) }
        else { assert(os.unset_env("REWIND_SAVE_DIR")) }
    }
    assert(os.set_env("REWIND_SAVE_DIR",tmp)==nil)
    sentinel:=fmt.tprintf("%s/record-v3-0.bin",tmp)
    assert(os.write_entire_file(sentinel,transmute([]byte)string("untouched-old"))==nil)
    g:=new(Game)
    defer free(g)
    g.mode=.Menu
    g.unlocked=4
    ferry_open(g)
    defer ferry_close(g)
    sel:=1
    key:=ferry_progress_key()
    solo:=ferry_progress_path(tmp,key,.Solo)
    defer delete(solo)
    duo:=ferry_progress_path(tmp,key,.Duo)
    defer delete(duo)

    ferry_begin(g,801,.Solo,true)
    assert(g.rec==nil && ferry_walkthrough(g,801))
    ferry_accept_portal(g,&sel)
    assert(ferry_unlocked(g,.Solo)==1 && ferry_unlocked(g,.Duo)==1 && ss_leaf_state(solo)==.None)
    ferry_begin(g,801,.Solo,false)
    assert(g.rec!=nil)
    for _ in 0..<750 { step(g,{}) }
    g.rec.tape.overflow=true // A recording bound is not a clearance condition.
    assert(ferry_route_board(g) && ferry_route_call(g,2) &&
           ferry_route_jump(g,868,1) && ferry_route_portal(g) && !g.rec.tape.valid)
    ferry_accept_portal(g,&sel)
    assert(sel==2 && ferry_unlocked(g,.Solo)==2 && ferry_unlocked(g,.Duo)==1)
    assert(ferry_clear_read(solo,801,.Solo,key) && !ferry_clear_read(solo,801,.Duo,key))
    assert(ss_leaf_state(duo)==.None)
    ferry_close(g)
    assert(g.unlocked==4 && g.mode==.Menu)
    ferry_open(g)
    assert(ferry_menu_mode(g)==.Solo && ferry_unlocked(g,.Solo)==2 && ferry_unlocked(g,.Duo)==1)
    ferry_begin(g,801,.Duo,false)
    assert(g.rec!=nil && ferry_walkthrough(g,801))
    ferry_accept_portal(g,&sel)
    assert(ferry_unlocked(g,.Duo)==2 && ferry_clear_read(duo,801,.Duo,key) && ferry_clear_read(solo,801,.Solo,key))
    ferry_close(g)
    raw,status:=os.read_entire_file(sentinel,context.allocator)
    defer delete(raw)
    assert(status==nil && string(raw)=="untouched-old")
    assert(os.set_env("REWIND_SAVE_DIR","")==nil)
    ferry_open(g)
    assert(ferry_unlocked(g,.Solo)==1 && ferry_unlocked(g,.Duo)==1)
    ferry_begin(g,801,.Duo,false)
    assert(ferry_walkthrough(g,801))
    ferry_accept_portal(g,&sel)
    assert(ferry_unlocked(g,.Duo)==2 && !ferry_has_storage(g))
    fmt.println("PASS Ferry #20–23: real ordinary progress, independent Solo/Duo reload, practice/no-save isolation, no time gate")
}

verify_ferry_exit_interlock :: proc() {
    g:Game
    assert(launch_ferry(&g,FERRY_FIRST,.Duo,true))
    gate:=g.ferry.layout.exit_gate
    // Even an auditor's fixture right beside the exit cannot cross the
    // actual solid without a passenger trip. Nothing is hidden at the portal.
    g.hero={body={gate.x-PW,gate.height-PH,PW,PH},face=1,ground=1}
    step(&g,{axis=1})
    assert(g.hero.body.x+PW==gate.x && !g.finished_run)
    assert(launch_ferry(&g,FERRY_FIRST,.Duo,true))
    assert(ferry_route_call(&g,1) && ferry_route_call(&g,2))
    assert(!g.ferry.ride_approved && g.ferry.gate_tile>=0 && g.ferry.arrivals==2)

    assert(launch_ferry(&g,FERRY_FIRST,.Duo,true) && ferry_route_board(&g))
    step(&g,{dock=2,jump=true,held=true})
    assert(g.hero.ground==GROUND_AIR)
    step(&g,{held=true})
    assert(!g.ferry.boarding)
    for _ in 0..<1400 {
        if g.mode==.Rewinding { finish_rewind(&g) }
        if g.ferry.current==2 { break }
        step(&g,{})
    }
    assert(g.ferry.current==2 && !g.ferry.ride_approved && g.ferry.gate_tile>=0)

    for mode in Ferry_Play_Mode {
        assert(launch_ferry(&g,FERRY_FIRST,mode,true) && ferry_route_board(&g))
        assert(ferry_route_wait(&g,700))
        assert(ferry_runner_supported(&g) && g.ferry.current==1 && !g.ferry.ride_approved)
        assert(ferry_route_call(&g,2) && ferry_runner_supported(&g))
        assert(g.ferry.current==2 && g.ferry.ride_approved && g.ferry.gate_tile<0)
        for _ in 0..<220 {
            step(&g,{axis=-1})
            if g.mode==.Rewinding { break }
        }
        assert(g.mode==.Rewinding && g.death_kind==.Void)
        finish_rewind(&g)
        assert(g.mode==.Play && g.ferry.ride_approved && g.ferry.gate_tile<0 && g.ferry.target==2)
        assert(launch_ferry(&g,FERRY_FIRST,mode,true) && !g.ferry.ride_approved && g.ferry.gate_tile>=0)
    }
    fmt.println("PASS Room801 interlock: blocked passage, empty arrival and airborne departure cannot open it; delayed genuine Solo/Duo passenger opens actual gate, persists across death, resets on restart")
}
