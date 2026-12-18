package game

import "core:fmt"
import "core:os"

momentum_test_floor :: proc(g:^Game, slick_end:f32=700) {
    g^=Game{mode=.Play,lives=LIVES,momentum_id=MOMENTUM_FIRST}
    build(&g.level,[]Row{{0,560,1250,0,0,1}})
    g.level.high_ferry=-1
    g.momentum={count=2,strips={0={tile=0,left=0,right=slick_end,material=.Slick},
                               1={tile=0,left=slick_end,right=940,material=.Rough}}}
    spawn(g)
}

verify_momentum_core :: proc() {
    g:Game
    momentum_test_floor(&g)
    assert(momentum_layout_ok(&g) && momentum_material(&g)==.Slick)
    step(&g,{axis=1})
    assert(g.hero.vx>0 && g.hero.vx<SPEED && g.hero.body.x>58)
    for _ in 0..<60 { step(&g,{axis=1}) }
    assert(g.hero.vx==SPEED)
    old_x:=g.hero.body.x
    step(&g,{})
    assert(g.hero.vx>280 && g.hero.vx<SPEED && g.hero.body.x>old_x)
    held_speed:=g.hero.vx
    step(&g,{axis=-1})
    assert(g.hero.vx>0 && g.hero.vx<held_speed)
    step(&g,{jump=true,held=true})
    vx:=g.hero.vx
    assert(g.hero.ground<0 && vx>0 && g.hero.inertia)
    for _ in 0..<20 { step(&g,{held=true}); assert(g.hero.vx==vx) }

    // The right endpoint belongs to Rough, not the adjacent Slick strip.
    g.hero=Player{body={682,512,PW,PH},ground=0,face=1,vx=SPEED,inertia=true}
    assert(momentum_material(&g)==.Rough)
    for _ in 0..<15 { step(&g,{}) }
    assert(g.hero.vx==0 && g.hero.body.x<720)
    stopped_x:=g.hero.body.x
    for _ in 0..<30 { step(&g,{}) }
    assert(g.hero.body.x==stopped_x)

    // A physical body on top of Slick is Grip and commands snap as on the
    // original floor, not as on the stripe that happens to be underneath.
    g.bodies[0]=Corpse{box={370,512,PW,PH},ferry=-1,number=1}
    g.count=1
    g.hero=Player{body={370,464,PW,PH},ground=ECHO_BASE,face=1,vx=90,inertia=true}
    assert(momentum_material(&g)==.Grip)
    step(&g,{})
    assert(g.hero.vx==0 && g.hero.body.x==370 && g.hero.ground==ECHO_BASE)

    momentum_test_floor(&g)
    for _ in 0..<52 { step(&g,{axis=1}) }
    sample:=history_ago(&g,g.history_count-1)
    assert(sample.vx==0)
    for _ in 0..<600 { step(&g,{axis=0}) }
    step(&g,{axis=1})
    kill(&g,.Thorns)
    assert(g.mode==.Rewinding && g.count==1 && g.lives==LIVES-1)
    recorded:=g.preview
    assert(g.preview_ago>=0 && recorded.vx>0)
    for _ in 0..<115 { if g.mode==.Rewinding { step(&g,{}) } }
    assert(g.mode==.Play && g.hero.body==recorded.body && g.hero.vx==recorded.vx)
    keep:=g.momentum
    momentum_test_floor(&g)
    g.momentum=keep
    g.hero={body={650,260,PW,PH},ground=-1,face=1,vx=200,inertia=true}
    kill(&g,.Thorns)
    assert(g.preview_ago<0 && g.hero.vx==0 && !g.hero.inertia && g.lives==LIVES-1)

    momentum_test_floor(&g)
    g.level.tiles[0].box.width=220
    g.level.tiles[1]=Tile{box={220,560,1030,200},base=220}
    g.level.count=2
    g.momentum={count=1,strips={0={tile=0,left=0,right=220,material=.Slick}}}
    assert(momentum_layout_ok(&g))
    g.hero.body.x=210
    assert(momentum_material(&g)==.Slick) // foot still overlaps tile 0.
    g.momentum.strips[0].right=221
    assert(!momentum_layout_ok(&g))

    fmt.println("PASS Momentum: 120Hz ramp/coast/reverse, true rough brake/echo grip, airborne carry, rewind vx and zero fallback, supported seam")
}

verify_momentum_progress :: proc() {
    dir,e:=os.mkdir_temp("","rewind-momentum-progress-*",context.allocator)
    assert(e==nil && dir!="")
    defer { os.remove_all(dir); delete(dir) }
    original,set:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
    defer delete(original)
    defer {
        if set { assert(os.set_env("REWIND_SAVE_DIR",original)==nil) }
        else { assert(os.unset_env("REWIND_SAVE_DIR")) }
    }
    assert(os.set_env("REWIND_SAVE_DIR",dir)==nil)
    old:=fmt.tprintf("%s/record-v3-0.bin",dir)
    assert(os.write_entire_file(old,transmute([]byte)string("do-not-touch"))==nil)
    g:=new(Game)
    defer free(g)
    g.mode=.Menu
    g.unlocked=3
    momentum_open(g)
    defer momentum_close(g)
    assert(momentum_unlocked(g)==1)
    sel:=1
    momentum_begin(g,701,true)
    assert(g.rec==nil && momentum_walkthrough(g,701))
    momentum_accept_portal(g,&sel)
    key:=rm_order_hash()
    root:=momentum_progress_path(dir,key)
    defer delete(root)
    assert(momentum_unlocked(g)==1 && ss_leaf_state(root)==.None)

    momentum_begin(g,701,false)
    for _ in 0..<1234 { step(g,{}) }
    g.rec.tape.overflow=true // Proof cap must never become a clear gate.
    assert(momentum_walkthrough(g,701) && !g.rec.tape.valid)
    momentum_accept_portal(g,&sel)
    assert(sel==2 && momentum_unlocked(g)==2 && momentum_progress_read(dir,key)==1)
    momentum_close(g)
    assert(g.mode==.Menu && g.unlocked==3 && g.momentum_id==0)
    momentum_open(g)
    assert(momentum_unlocked(g)==2)
    for id in 702..=705 {
        momentum_begin(g,id,false)
        assert(momentum_walkthrough(g,id))
        momentum_accept_portal(g,&sel)
    }
    assert(momentum_all_clear(g) && momentum_progress_read(dir,key)==5)
    momentum_close(g)
    momentum_open(g)
    assert(momentum_unlocked(g)==5 && momentum_all_clear(g))
    momentum_close(g)
    assert(g.unlocked==3 && g.momentum_id==0)

    other:=key~0xc0ffee
    assert(momentum_clear_commit(dir,702,other))
    assert(momentum_progress_read(dir,other)==0) // No opening through a gap.
    isolated:=momentum_progress_path(dir,other)
    defer delete(isolated)
    bad:=momentum_clear_leaf(isolated,701)
    assert(os.write_entire_file(bad,transmute([]byte)string("preserve corrupt marker"))==nil)
    assert(!momentum_clear_commit(dir,701,other) && momentum_progress_read(dir,other)==0)
    stamp,err:=os.read_entire_file(bad,context.allocator)
    defer delete(stamp)
    assert(err==nil && string(stamp)=="preserve corrupt marker")
    link:=momentum_clear_leaf(isolated,704)
    assert(os.symlink(old,link)==nil && !momentum_clear_commit(dir,704,other))
    career,result:=os.read_entire_file(old,context.allocator)
    defer delete(career)
    assert(result==nil && string(career)=="do-not-touch")

    assert(os.set_env("REWIND_SAVE_DIR","")==nil)
    momentum_open(g)
    momentum_begin(g,701,false)
    assert(momentum_walkthrough(g,701))
    momentum_accept_portal(g,&sel)
    assert(momentum_unlocked(g)==2 && momentum_session.layout_key==0)
    momentum_close(g)
    momentum_open(g)
    assert(momentum_unlocked(g)==1)
    fmt.println("PASS Momentum #21–23: sandbox practice, isolated durable verified scope, no time or proof-cap gate")
}
