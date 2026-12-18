// Story owns an optional session and its own door state. The ordinary
// collision, rewind, portal and level code never depend on this package.
package game

import "../story"

Story_Anchor :: struct {
    pos: Vec,
    speaker: story.Speaker,
    used,optional,latch: bool,
}

Story_Session :: struct {
    session: uintptr,
    prior: Game,
    active,modal,ended,final_latch: bool,
    durable,rehearsal,write_failed:bool,
    beat: story.Beat,
    line: int,
    cleared,contact,optional: [ROOM_COUNT]bool,
    gate: Rect,
    gate_tile: int,
    accum: f32,
    jump,action,neutral: bool,
}

story_session:Story_Session

STORY_PRIMARY :: [ROOM_COUNT]Vec{{218,560},{562,536},{194,558},{548,474},{2312,300}}
STORY_EXTRA :: [ROOM_COUNT]Vec{{},{132,575},{},{118,612},{}}
STORY_CONTACT_BEATS :: [ROOM_COUNT]story.Beat{.Contact_1,.Contact_2,.Contact_3,.Contact_4,.Contact_5}
STORY_EXIT_BEATS :: [ROOM_COUNT]story.Beat{.Clear_1,.Clear_2,.Clear_3,.Clear_4,.Finale}

story_live :: proc(g:^Game) -> bool { return g!=nil && story_session.active && story_session.session==uintptr(g) }

story_load :: proc(g:^Game,stage:int) {
    assert(story_live(g) && stage>=0 && stage<ROOM_COUNT)
    g.rec=nil
    g.time,g.practice,g.unlocked=0,false,0
    load_room(g,stage)
    g.ghost_enabled,g.debug_hitboxes,g.lore_enabled=false,false,false
    s:=&story_session
    floor:=g.level.tiles[g.level.count-1].box.y
    if g.level.high_ferry==g.level.count-1 { floor=g.level.tiles[g.level.count-2].box.y }
    x:=g.level.portal.x-60
    s.gate={x,0,26,floor}
    s.gate_tile=-1
    if !s.contact[stage] || (stage==ROOM_COUNT-1 && !s.final_latch) {
        assert(g.level.count<len(g.level.tiles))
        s.gate_tile=g.level.count
        g.level.tiles[g.level.count]=Tile{box=s.gate}
        g.level.count+=1
    }
    s.accum,s.jump,s.action=0,false,false
    s.neutral=true
}

story_open :: proc(g:^Game,beat:story.Beat) {
    assert(story_live(g) && !story_session.modal && len(story.Lines(beat))>0)
    s:=&story_session
    s.beat,s.line,s.modal=beat,0,true
    s.accum,s.jump,s.action=0,false,false
}

// Direct fixtures and legacy development checks don't read or write
// the user's progress. Only an explicit Hub/journal launch opts into it.
story_start :: proc(g:^Game) { story_launch(g,0,false,false) }

story_launch :: proc(g:^Game,stage:int,durable,rehearsal:bool) {
    assert(g!=nil && !story_session.active && stage>=0 && stage<ROOM_COUNT)
    story_session={}
    story_session.prior=g^
    story_session.session,story_session.active=uintptr(g),true
    story_session.durable,story_session.rehearsal=durable && !rehearsal,rehearsal
    g.difficulty=.Standard
    story_load(g,stage)
    if stage==0 { story_open(g,.Prologue) }
}

story_rehearsing :: proc(g:^Game) -> bool { return story_live(g) && story_session.rehearsal }
story_rehearsal_done :: proc(g:^Game) -> bool { return story_rehearsing(g) && story_session.ended }
story_save_failed :: proc(g:^Game) -> bool { return story_live(g) && story_session.write_failed }

story_leave :: proc(g:^Game) {
    if !story_live(g) { return }
    g^=story_session.prior
    story_session={}
}

story_gate :: proc(g:^Game) -> (Rect,bool) {
    if !story_live(g) { return {},false }
    return story_session.gate,story_session.gate_tile<0
}
story_gate_tile :: proc(g:^Game,i:int) -> bool { return story_live(g) && i==story_session.gate_tile }

story_primary :: proc(g:^Game) -> Story_Anchor {
    if !story_live(g) { return {} }
    n:=g.stage
    coords:=STORY_PRIMARY
    return {coords[n],.Kha if n==ROOM_COUNT-1 else .Mai,story_session.contact[n],false,false}
}

story_optional :: proc(g:^Game) -> (Story_Anchor,bool) {
    if !story_live(g) || (g.stage!=1 && g.stage!=3) { return {},false }
    extra:=STORY_EXTRA
    return {extra[g.stage],.Mai,story_session.optional[g.stage],true,false},true
}

// Only the live grounded actor can reach a console or speak to Kha.
// Echoes, rewind frames and a mere visual focus cannot open it.
story_anchor :: proc(g:^Game) -> (out:Story_Anchor,ok:bool) {
    if !story_live(g) || story_session.modal || story_session.ended ||
       g.mode!=.Play || g.hero.ground<0 { return }
    b:=g.hero.body
    center,foot:=b.x+b.width/2,b.y+b.height
    p:=story_primary(g)
    if g.stage==ROOM_COUNT-1 && p.used && !story_session.final_latch {
        gate:=story_session.gate
        latch:=Vec{gate.x-6,gate.y+gate.height}
        if abs(center-latch.x)<=54 && abs(foot-latch.y)<=10 {
            return {latch,.Kha,false,false,true},true
        }
    }
    best:=f32(55)
    if d:=abs(center-p.pos.x); !p.used && d<=54 && abs(foot-p.pos.y)<=10 {
        best,out,ok=d,p,true
    }
    if a,has:=story_optional(g); has && !a.used && abs(center-a.pos.x)<best &&
       abs(center-a.pos.x)<=54 && abs(foot-a.pos.y)<=10 { out,ok=a,true }
    return
}

story_line :: proc(g:^Game) -> (line:story.Line,index,total:int,ok:bool) {
    if !story_live(g) || !story_session.modal { return }
    l:=story.Lines(story_session.beat)
    if story_session.line<0 || story_session.line>=len(l) { return }
    return l[story_session.line],story_session.line+1,len(l),true
}

story_unlock_gate :: proc(g:^Game) {
    s:=&story_session
    if s.gate_tile<0 { return }
    assert(s.gate_tile==g.level.count-1)
    g.level.tiles[s.gate_tile]={}
    g.level.count-=1
    s.gate_tile=-1
}

story_advance :: proc(g:^Game,skip:=false) -> bool {
    if !story_live(g) || !story_session.modal { return false }
    s:=&story_session
    if !skip && s.line+1<len(story.Lines(s.beat)) { s.line+=1; return true }
    s.modal,s.neutral,s.line=false,true,0
    s.accum,s.jump,s.action=0,false,false
    contacts,exits:=STORY_CONTACT_BEATS,STORY_EXIT_BEATS
    if s.beat==contacts[g.stage] {
        s.contact[g.stage]=true
        if g.stage!=ROOM_COUNT-1 { story_unlock_gate(g) }
    } else if s.beat==.Extra_2 || s.beat==.Extra_4 {
        s.optional[g.stage]=true
    } else if s.beat==exits[g.stage] {
        // First proof: ordinary collision advanced to the real safe portal.
        // Second proof: this exact exit beat was deliberately finished or
        // skipped. Reading the archive, starting, or quitting can't credit.
        assert(s.cleared[g.stage] && story_at_exit(g))
        if s.durable && !s.rehearsal {
            s.write_failed=!story_receipt_publish(g.stage+1,s.optional[g.stage])
        }
        if !s.rehearsal && g.stage+1<ROOM_COUNT { story_load(g,g.stage+1) }
        else { s.ended=true; g.mode=.Won }
    }
    return true
}

story_step :: proc(g:^Game,cmd:Controls) {
    if !story_live(g) || story_session.modal || story_session.ended { return }
    if cmd.action {
        if anchor,ok:=story_anchor(g); ok {
            if anchor.latch {
                story_session.final_latch=true
                story_unlock_gate(g)
                // The real mechanical E edge is separate from the speech
                // and cannot also act on another game mechanism.
                physical:=cmd
                physical.action=false
                story_physics_step(g,physical)
                return
            }
            contacts:=STORY_CONTACT_BEATS
            beat:=contacts[g.stage]
            if anchor.optional { beat=.Extra_2 if g.stage==1 else .Extra_4 }
            story_open(g,beat)
            return
        }
    }
    story_physics_step(g,cmd)
}

story_at_exit :: proc(g:^Game) -> bool {
    if !story_live(g) || g.mode!=.Review || !g.finished_run || g.lives<=0 ||
       !story_session.contact[g.stage] || story_session.gate_tile>=0 ||
       (g.stage==ROOM_COUNT-1 && !story_session.final_latch) { return false }
    p:=g.level.portal
    return overlap(g.hero.body,{p.x-26,p.y-40,52,90}) && hazard_kind(g,g.hero.body)==.None
}

story_physics_step :: proc(g:^Game,cmd:Controls) {
    step(g,cmd)
    if g.mode==.Review && g.finished_run {
        assert(story_at_exit(g))
        story_session.cleared[g.stage]=true
        exits:=STORY_EXIT_BEATS
        story_open(g,exits[g.stage])
    }
}
