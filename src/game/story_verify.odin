package game

import "core:fmt"

verify_story_boundary :: proc() {
    g:=new(Game)
    defer free(g)
    r:=new(Run_Recorder)
    defer free(r)
    load_room(g,1)
    g.mode,g.rec=.Menu,r
    old_stage,old_lives,old_body:=g.stage,g.lives,g.hero.body
    story_start(g)
    assert(story_live(g) && g.rec==nil && g.stage==0)
    _,index,total,seen:=story_line(g)
    assert(seen && index==1 && total>=2)
    prologue_clock:=g.time
    for _ in 0..<12 { story_step(g,{axis=1,jump=true,action=true}) }
    assert(g.ticks==0 && g.time==prologue_clock && g.rec==nil)
    assert(story_advance(g) && story_session.modal && story_session.line==1)
    assert(story_advance(g,true) && !story_session.modal)
    wall,opened:=story_gate(g)
    assert(!opened && story_gate_tile(g,g.level.count-1))
    assert(g.level.tiles[g.level.count-1].box==wall)
    // Actual original path through the first thorns/echo to the closed wall,
    // without any signalled interaction: native collision holds the exit.
    for _ in 0..<2200 { story_step(g,navigator(g)) }
    assert(g.mode==.Play && g.serial>=1 && !story_session.contact[0] && !story_session.cleared[0])
    assert(abs(g.hero.body.x+g.hero.body.width-wall.x)<0.1 && !g.finished_run)
    story_leave(g)
    assert(!story_live(g) && g.mode==.Menu && g.stage==old_stage && g.lives==old_lives &&
           g.hero.body==old_body && g.rec==r)

    story_start(g)
    assert(story_advance(g,true))
    for _ in 0..<150 {
        if _,ok:=story_anchor(g); ok { break }
        story_step(g,{axis=1})
    }
    anchor,ok:=story_anchor(g)
    assert(ok && !anchor.optional && !anchor.used)
    ticks,clock,player,history:=g.ticks,g.time,g.hero,g.history_count
    story_step(g,{axis=1,action=true,jump=true})
    assert(story_session.modal && g.ticks==ticks && g.time==clock &&
           g.hero==player && g.history_count==history)
    for _ in 0..<60 { story_step(g,{axis=-1,action=true,jump=true,held=true}) }
    assert(story_session.line==0 && g.ticks==ticks && g.hero==player && g.history_count==history)
    assert(story_advance(g,true))
    _,opened=story_gate(g)
    assert(opened && !story_session.modal && g.ticks==ticks && g.hero==player)
    assert(story_primary(g).used)
    // Restarting this room does not overwrite the narrative record or
    // restore the opener, the same policy used for subsequent lives.
    story_load(g,0)
    assert(story_primary(g).used && !story_session.modal)
    for _ in 0..<2300 {
        if story_session.modal { break }
        story_step(g,navigator(g))
    }
    assert(g.mode==.Review && g.finished_run && story_session.modal &&
           story_session.cleared[0] && story_session.contact[0] && g.rec==nil)
    assert(story_advance(g,true) && g.stage==1 && !story_session.modal)
    story_leave(g)
    assert(g.rec==r && g.mode==.Menu && g.hero.body==old_body)
    fmt.println("PASS Story boundary: real exit collision, zero ticks in dialogue, E consumes contact only, one real portal, story-only retry and exact Hub restoration")
}
