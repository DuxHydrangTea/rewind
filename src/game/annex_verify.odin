package game

import "core:fmt"

annex_verify :: proc() {
    a:Game
    annex_load(&a,1)
    assert(a.annex_id==1 && a.level.count==2 && a.level.width>=W)
    assert(a.level.tiles[0].box.y-a.level.tiles[1].box.y>109)
    a.hero.body={244,532,PW,PH}; leave_echo(&a)
    assert(annex_weight(&a)==1)
    annex_wait(&a,130)
    first:=annex_solids(&a)[0].y
    a.hero.body={307,532,PW,PH}; leave_echo(&a)
    annex_wait(&a,130)
    assert(first==509 && annex_solids(&a)[0].y==441 && annex_weight(&a)==2)
    a.hero.body={145,532,PW,PH}
    annex_tick(&a,{action=true})
    assert(a.annex.lore>0)
    fmt.println("PASS Annex #13/#24: two weights, elevator destinations, optional archive")

    annex_load(&a,2)
    a.hero.body={248,522,PW,PH}; leave_echo(&a)
    assert(!annex_power(&a) && annex_solids(&a)[1].width>0)
    a.hero.body={464,522,PW,PH}
    annex_tick(&a,{action=true})
    assert(annex_power(&a) && a.bodies[0].box.x==643 && annex_solids(&a)[1].width==0)
    p:=Player{body={646,486,PW,PH},vy=-350,ground=GROUND_AIR}
    annex_solve_echo_y(&a,&p,a.bodies[0].box,ECHO_BASE)
    assert(p.body.y==486 && p.vy<0)
    p.body.y=430; p.vy=310
    annex_solve_echo_y(&a,&p,a.bodies[0].box,ECHO_BASE)
    assert(p.ground==ECHO_BASE && p.body.y==429)
    a.hero.body={602,439,PW,PH}
    a.lives=2
    old_lives:=a.lives
    annex_tick(&a,{push=true,action=true})
    assert(a.count==1 && a.annex.reclaim_serial==a.bodies[0].number)
    annex_tick(&a,{push=true,action=true})
    assert(a.count==0 && a.lives==old_lives && !annex_power(&a))
    fmt.println("PASS Annex #14-16/#18: jump through/land, move echo by magnet, conduct across both terminals, preview/reclaim one without refund")

    annex_load(&a,3)
    assert(!annex_can_exit(&a) && !annex_power(&a))
    a.hero.body={275,532,PW,PH}; leave_echo(&a)
    a.hero.body={404,532,PW,PH}
    annex_tick(&a,{action=true})
    assert(annex_power(&a) && annex_bridge_echo(&a)>=0)
    assert(annex_ray_to_receiver(&a))
    b:=new(Game)
    defer free(b)
    b^=a
    b.hero.body={400,780,PW,PH}
    for _ in 0..<MAX_BODIES+2 { leave_echo(b); annex_echo(b) }
    assert(b.count==MAX_BODIES && annex_ray_to_receiver(b))
    a.hero.body={760,532,PW,PH}; a.hero.ground=1
    annex_post(&a)
    assert(a.hero.vy < -JUMP && a.annex.bouncing)
    a.hero.body={997,390,PW,PH}; a.hero.vy=0; a.hero.ground=GROUND_AIR
    assert(annex_adv(&a,{}))
    assert(a.annex.inverted && a.hero.body.y<390)
    a.hero.body={1047,235,PW,PH}
    annex_post(&a)
    assert(a.annex.relay && !annex_can_exit(&a))
    a.hero.ground=ECHO_BASE+annex_bridge_echo(&a)
    annex_post(&a)
    assert(annex_can_exit(&a) && a.level.portal.x==118)
    fmt.println("PASS Annex #17/#19-22: same echo gates a reflected beam, boost, inverse gravity, relay then reuse returned bridge")
    annex_verify_routes()
}

annex_wait :: proc(g:^Game, steps:int) {
    for _ in 0..<steps { annex_tick(g,{}) }
}

annex_verify_routes :: proc() {
    g:Game
    launch_annex(&g,1)
    annex_verify_imprint(&g,246)
    annex_run(&g,417)
    annex_settle(&g)
    annex_leap(&g,530)
    assert(g.hero.ground==ANNEX_BASE)
    annex_leap(&g,740)
    assert(g.hero.ground==1)
    annex_run(&g,1150)
    assert(g.mode==.Review && g.finished_run)
    fmt.println("PASS Annex walkthrough 1: real imprint to lift to raised exit")

    launch_annex(&g,2)
    annex_verify_imprint(&g,255)
    annex_run(&g,460)
    step(&g,{action=true})
    assert(annex_power(&g))
    annex_run(&g,604)
    annex_leap(&g,643)
    assert(g.hero.ground==ECHO_BASE)
    annex_leap(&g,740)
    assert(g.hero.ground==1)
    annex_run(&g,1150)
    assert(g.mode==.Review && g.finished_run)
    fmt.println("PASS Annex walkthrough 2: real imprint to magnet to one-way echo to open gate")

    launch_annex(&g,3)
    annex_verify_imprint(&g,260)
    annex_run(&g,397)
    annex_settle(&g)
    step(&g,{action=true})
    assert(annex_power(&g))
    annex_run(&g,412)
    annex_leap(&g,555)
    assert(g.hero.ground==ECHO_BASE)
    annex_leap(&g,696)
    assert(g.hero.ground==1)
    annex_run(&g,1038)
    for _ in 0..<240 {
        if g.annex.relay { break }
        step(&g,{})
    }
    assert(g.annex.relay && g.annex.inverted)
    annex_run(&g,696)
    annex_settle(&g)
    assert(g.hero.ground==1 && !g.annex.inverted)
    annex_leap(&g,555)
    assert(g.hero.ground==ECHO_BASE && g.annex.bridge_return)
    annex_leap(&g,392)
    assert(g.hero.ground==0)
    annex_run(&g,116)
    assert(g.mode==.Review && g.finished_run)
    fmt.println("PASS Annex walkthrough 3: reflected signal, boost, ceiling relay, reuse old echo, return gate")
}

annex_verify_imprint :: proc(g:^Game,x:f32) {
    annex_run(g,x)
    annex_settle(g)
    step(g,{action=true})
    for _ in 0..<200 {
        if g.mode==.Play { break }
        step(g,{})
    }
    assert(g.mode==.Play && g.count==1 && g.serial==1)
}

annex_run :: proc(g:^Game,x:f32,jump_first:bool=false) {
    previous_x:=g.hero.body.x
    for i in 0..<760 {
        if g.mode!=.Play || abs(g.hero.body.x-x)<2.5 { return }
        axis:=f32(1) if g.hero.body.x<x else -1
        stopped:=i>0 && abs(g.hero.body.x-previous_x)<0.02
        jump:=(i==0 && jump_first) || (stopped && g.hero.ground>=0)
        previous_x=g.hero.body.x
        step(g,{axis=axis,jump=jump,held=true})
    }
    fmt.println("Annex route stalled",g.annex_id,x,g.hero.body,g.hero.ground)
    assert(false)
}

annex_settle :: proc(g:^Game) {
    for _ in 0..<210 {
        if g.mode!=.Play || g.hero.ground>=0 { return }
        step(g,{held=true})
    }
    fmt.println("Annex landing stalled",g.annex_id,g.hero.body,g.hero.ground)
    assert(false)
}

annex_leap :: proc(g:^Game,x:f32) {
    annex_run(g,x,true)
    annex_settle(g)
}
