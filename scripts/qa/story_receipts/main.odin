// Independent real-control acceptance fixture, copied with the earlier
// verified Story route helpers into a private source tree, not the game ELF.
package main

import g "./src/game"
import "core:fmt"
import "core:os"

fresh :: proc(world:^g.Game,stage:int) {
    assert(world.stage==stage && world.mode==.Play && world.rec==nil &&
           world.lives==5 && world.serial==0 && world.count==0 && world.ticks==0 &&
           world.history_count==0 && world.level.checkpoint==0)
    assert(!g.story_session.contact[stage] && !g.story_session.optional[stage] &&
           !g.story_session.final_latch && !world.finished_run)
    _,open:=g.story_gate(world)
    assert(!open)
}

begin :: proc(world:^g.Game,stage:int) {
    assert(world.mode==.Menu && g.story_journal_continue(world))
    fresh(world,stage)
    if stage==0 { assert(close_lines(world)>1) }
    else { assert(!g.story_session.modal) }
}

play_portal :: proc(world:^g.Game,stage,prefix:int,extras:=false) {
    if extras && (stage==1 || stage==3) {
        near_actor(world,true)
        assert(g.story_receipts_read().cleared==prefix)
    }
    near_actor(world,false)
    assert(g.story_receipts_read().cleared==prefix)
    if stage==4 {
        final_latch(world)
        assert(g.story_receipts_read().cleared==prefix)
    }
    portal(world,stage)
    assert(g.story_receipts_read().cleared==prefix && g.story_session.modal &&
           world.finished_run && world.mode==.Review)
}

ack_only :: proc(world:^g.Game,prefix:int,skip:bool) {
    _,line,total,shown:=g.story_line(world)
    assert(shown && line==1 && total>1)
    if !skip {
        for _ in 1..<total {
            assert(g.story_advance(world) && g.story_session.modal &&
                   g.story_receipts_read().cleared==prefix)
        }
    }
    assert(g.story_advance(world,skip) && !g.story_session.modal)
}

all_chapters :: proc(world:^g.Game) {
    assert(g.story_receipts_read().status==.Empty)
    begin(world,0)
    for stage in 0..<g.ROOM_COUNT {
        if stage>0 { fresh(world,stage) }
        play_portal(world,stage,stage,true)
        skipped:=stage%2!=0
        ack_only(world,stage,skipped)
        p:=g.story_receipts_read()
        assert(p.status==.Ready && p.cleared==stage+1 && !g.story_save_failed(world))
        for flag,i in p.optional { assert(flag==(i<=stage && (i==1 || i==3))) }
        if stage==g.ROOM_COUNT-1 { assert(g.story_session.ended && world.mode==.Won) }
        else { assert(world.stage==stage+1 && world.mode==.Play) }
        fmt.printf("PASS real Story chapter %d: contact/latch/portal and preceding lines remain at prefix %d; %v acknowledged, exact prefix %d\n",
                   stage+1,stage,"skip" if skipped else "complete",p.cleared)
    }
    g.story_leave(world)
    assert(world.mode==.Menu && world.unlocked==2 && world.difficulty==.Hard && world.time==47)
    assert(g.story_journal_continue(world) && g.story_journal_is_open(world) && !g.story_live(world))
}

read_only :: proc(world:^g.Game) {
    assert(g.story_receipts_read().status==.Empty)
    begin(world,0)
    play_portal(world,0,0)
    ack_only(world,0,false)
    assert(world.stage==1 && world.mode==.Play && g.story_save_failed(world) &&
           g.story_receipts_read().cleared==0 && g.story_receipts_read().status==.Empty)
    g.story_leave(world)
    begin(world,0)
    fmt.println("PASS real read-only Story exit: ephemeral move to Room 2 with a failed-save flag, new start still Room 1")
}

rehearsal :: proc(world:^g.Game) {
    assert(g.story_receipts_read().cleared==5)
    assert(g.story_journal_open(world) && !g.story_journal_rehearse(world,6))
    assert(g.story_journal_rehearse(world,1))
    fresh(world,0)
    assert(close_lines(world)>1)
    play_portal(world,0,5)
    ack_only(world,5,true)
    assert(world.stage==0 && g.story_rehearsal_done(world) && g.story_receipts_read().cleared==5 &&
           !g.story_save_failed(world))
    g.story_leave(world)
    assert(world.mode==.Menu && world.unlocked==2 && world.difficulty==.Hard)
    fmt.println("PASS earned Chapter 1 rehearsal actually reaches and acknowledges portal without changing receipts or progressing to Room 2")
}

missing_first :: proc(world:^g.Game) {
    p:=g.story_receipts_read()
    assert(p.status==.Corrupt && p.cleared==0)
    begin(world,0)
    assert(!g.story_session.contact[0])
    g.story_leave(world)
    fmt.println("PASS authentic later receipts without chapter 1 give no credit and start real Room 1")
}

main :: proc() {
    assert(len(os.args)==2)
    g.ui_settings_state,g.ui_settings_loaded=g.ui_default_settings(),true
    world:=new(g.Game)
    defer free(world)
    world^=g.Game{mode=.Menu,unlocked=2,difficulty=.Hard,time=47}
    switch os.args[1] {
    case "all": all_chapters(world)
    case "read-only": read_only(world)
    case "rehearsal": rehearsal(world)
    case "missing-first": missing_first(world)
    case: assert(false,"unexpected isolated verifier case")
    }
    if g.story_live(world) { g.story_leave(world) }
    if g.story_journal_is_open(world) { g.story_journal_close(world) }
}
