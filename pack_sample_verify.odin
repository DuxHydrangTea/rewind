package main

import "core:bytes"
import "core:fmt"

verify_sample_pack :: proc() {
    authored:=new(Pack_Layout)
    defer free(authored)
    decoded:=new(Pack_Layout)
    defer free(decoded)
    sample_pack(authored)
    raw,valid:=pack_encode(authored)
    assert(valid)
    defer delete(raw)
    assert(pack_decode(raw,decoded) && decoded.identity==authored.identity)
    assert(decoded.rooms==authored.rooms && pack_title(decoded)=="Test Benches" && decoded.count==5)
    copy_raw,copy_valid:=pack_encode(decoded)
    assert(copy_valid && bytes.equal(raw,copy_raw))
    defer delete(copy_raw)

    s:=new(Pack_Session)
    defer free(s)
    g:=new(Game)
    defer free(g)
    rec:=new(Run_Recorder)
    defer free(rec)
    defer run_close(rec)
    trace:=new(Editor_Proof)
    defer free(trace)
    assert(pack_session_open(s,decoded,true,false))
    assert(!pack_room_unlocked(s,1) && s.index==-1)
    g.rec=rec
    assert(pack_launch_room(g,s,0,false))
    high_ticks:=0
    for i in 0..<s.layout.count {
        room:=&s.layout.rooms[i]
        assert(s.index==i && g.mode==.Play && g.unlocked==0)
        trace^={checksum=editor_checksum(&room.board)}
        sample_pack_walkthrough(g,i,false,trace)
        assert(g.mode==.Review && s.portal && s.cleared[i] && s.last.reached && s.last.passed)
        assert(s.last.ticks==trace.len && g.unlocked==0)
        assert(editor_replay(&room.board,trace.tape[:trace.len],trace.checksum,&room.meta.rules))
        assert(s.results[i].verified && s.results[i].ticks==trace.len)
        if i==2 { high_ticks=trace.len }
        if i==4 {
            assert(s.last.echoes==1 && s.last.jumps==2 && editor_has_challenge(room.meta.rules))
            sample_bonus_receipt(room,trace)
        }
        fmt.println("PASS curated Workshop #",i+7,pack_room_name(room),"ticks",trace.len)
        advance_room(g)
    }
    assert(g.mode==.Won && pack_complete(s) && g.unlocked==0)

    // The same board accepts a physically distinct route below the high
    // deck. Practice cannot alter progression or the previous exact proofs.
    verified:=s.results
    assert(pack_launch_room(g,s,2,true) && g.rec==nil)
    wind:=&s.layout.rooms[2]
    trace^={checksum=editor_checksum(&wind.board)}
    sample_pack_walkthrough(g,2,true,trace)
    assert(g.finished_run && s.results==verified && trace.len!=high_ticks)
    assert(editor_replay(&wind.board,trace.tape[:trace.len],trace.checksum))
    fmt.println("PASS curated Workshop #12: exact input uses two low jumps rather than upper wind deck")

    sample_verify_ordinary(s,g,decoded,trace)
}

sample_bonus_receipt :: proc(room:^Pack_Room,trace:^Editor_Proof) {
    checksum:=editor_goal_checksum(&room.board,room.meta.rules)
    assert(checksum!=0)
    receipt:=editor_serialize(&room.board,trace.tape[:trace.len],&room.meta,checksum)
    defer delete(receipt)
    parsed:Editor_Room
    meta:Editor_Metadata
    proof:Editor_Proof
    assert(editor_deserialize(receipt,&parsed,&proof,true,&meta))
    assert(parsed==room.board && meta==room.meta && proof.goal_checksum==checksum && proof.len==trace.len)
}

sample_verify_ordinary :: proc(s:^Pack_Session,g:^Game,l:^Pack_Layout,trace:^Editor_Proof) {
    g.rec=nil
    assert(pack_session_open(s,l,true,false) && pack_launch_room(g,s,0,false))
    for i in 0..<s.layout.count {
        assert(s.index==i && g.mode==.Play)
        room:=&s.layout.rooms[i]
        trace^={checksum=editor_checksum(&room.board)}
        if i==4 {
            extra:=Sample_Walk{g,trace}
            for _ in 0..<3 { sample_leap(&extra,g.hero.body.x,0) }
        }
        sample_pack_walkthrough(g,i,false,trace)
        if i==4 {
            assert(s.last.reached && !s.last.passed && !s.last.jump_ok && s.cleared[i])
            miss:Challenge_Outcome
            assert(editor_replay(&room.board,trace.tape[:trace.len],trace.checksum,&room.meta.rules,&miss))
            assert(miss.reached && !miss.passed && miss.jumps>room.meta.rules.max_jumps)
        }
        advance_room(g)
    }
    assert(g.mode==.Won && pack_complete(s))
    fmt.println("PASS curated Workshop #13: real bonus receipt; a later five-jump ordinary route still clears")
}
