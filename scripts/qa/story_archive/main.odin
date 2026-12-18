// Detached acceptance harness for the live Story route and archived facts.
// Reuses real physical navigator/latch/portal steps from the LAN19 gate.
package main

import g "./src/game"
import story "./src/story"
import "core:fmt"
import "core:mem"
import "core:os"

assert_catalog :: proc(cleared:int) {
	r:=g.story_receipts_read()
	assert(r.cleared==cleared && r.status==(.Ready if cleared>0 else .Empty),
		fmt.tprintf("expected %d committed chapters, got %d (%v)",cleared,r.cleared,r.status))
	assert(r.optional==([5]bool{false,cleared>=2,false,false,false}))
	for chapter in 1..=g.ROOM_COUNT {
		entries,n:=story.Earned_Scenes(chapter,r.cleared,r.optional)
		if chapter>cleared {
			assert(n==0)
			line,count,ok:=story.Earned_Line(chapter,r.cleared,r.optional,0,0)
			assert(!ok && count==0 && line.vi=="" && line.en=="")
			continue
		}
		for entry,i in entries[:n] {
			line,total,ok:=story.Earned_Line(chapter,r.cleared,r.optional,i,0)
			original:=story.Lines(entry.beat)
			assert(ok && total==len(original) && total>0 && line==original[0])
			assert(entry.beat!=.Extra_4,"Walking past in room 4 cannot archive its optional conversation.")
			if entry.kind==.Finale { assert(cleared==5 && chapter==5 && entry.beat==.Finale) }
		}
		if chapter==2 { assert(n==3 && entries[0].beat==.Extra_2 && entries[0].kind==.Optional) }
		if chapter==4 { assert(n==2) }
		if chapter==5 { assert(n==2 && entries[1].beat==.Finale) }
	}
}

skip_opened_optional :: proc(w:^g.Game) {
	assert(w.stage==1)
	for _ in 0..<4800 {
		if a,has:=g.story_anchor(w); has && a.optional && in_reach(w,a) {
			assert(!a.used)
			before:=w.hero
			native_step(w,{action=true})
			assert(w.hero==before && g.story_session.modal && g.story_session.beat==.Extra_2)
			_,page,count,ok:=g.story_line(w)
			assert(ok && page==1 && count>1)
			assert(g.story_advance(w,true)) // Production skip; never advances past line one.
			assert(!g.story_session.modal && g.story_session.optional[1])
			assert_catalog(1) // Opened, but chapter 2 is still uncommitted.
			return
		}
		native_step(w,g.navigator(w))
		assert(w.mode==.Play || w.mode==.Rewinding)
	}
	assert(false,"The real optional actor was never reached.")
}

earn :: proc() {
	w:=new(g.Game)
	defer free(w)
	prior:=g.Game{mode=.Menu,unlocked=2,difficulty=.Hard,time=37}
	w^=prior
	assert_catalog(0)
	assert(!g.story_journal_view(w).open)
	assert(g.story_journal_open(w))
	g.story_journal_dispatch(w,.Chapter,5)
	assert(!g.story_journal_view(w).can_read)
	g.story_journal_dispatch(w,.Read)
	assert(!g.story_journal_view(w).reading)
	g.story_journal_dispatch(w,.Continue)
	assert(g.story_live(w) && g.story_session.durable && !g.story_session.rehearsal)
	assert(!g.story_journal_open(w))
	assert(close_lines(w)>1)
	assert_catalog(0)
	for i in 0..<g.ROOM_COUNT {
		assert(w.stage==i && w.mode==.Play && !g.story_session.modal)
		if i==1 { skip_opened_optional(w) }
		// In Room4 the player deliberately walks past the optional anchor.
		near_actor(w,false)
		assert_catalog(i)
		if i==g.ROOM_COUNT-1 {
			final_latch(w)
			assert_catalog(4) // Physical gate release isn't the completion.
		}
		_ = portal(w,i)
		assert_catalog(i) // Even the real portal hasn't acknowledged the scene yet.
		assert(close_lines(w)>0)
		assert_catalog(i+1)
	}
	assert(g.story_session.ended && w.mode==.Won)
	g.story_leave(w)
	assert(!g.story_session.active && w.mode==prior.mode && w.unlocked==prior.unlocked && w.difficulty==prior.difficulty)
	fmt.println("PASS earned archive: actual five portals; fifth acknowledgment required, opened/skipped 2 included, unseen 4 omitted")
}

equal_bytes :: proc(a,b:[]byte) -> bool {
	if len(a)!=len(b) { return false }
	for v,i in a { if v!=b[i] { return false } }
	return true
}

reread :: proc(status:g.Story_Receipt_Status,cleared:int) {
	w:=new(g.Game)
	defer free(w)
	w.difficulty,w.mode,w.unlocked,w.ticks,w.time=.Hard,.Menu,2,509,37
	copy_game:=make([]byte,size_of(g.Game))
	defer delete(copy_game)
	copy(copy_game,mem.ptr_to_bytes(w))
	copy_story:=make([]byte,size_of(g.Story_Session))
	defer delete(copy_story)
	copy(copy_story,mem.ptr_to_bytes(&g.story_session))
	// The actual journal controller is unavailable until explicitly
	// opened. This process has no prior live Story anywhere in memory.
	assert(!g.story_journal_view(w).open)
	g.story_journal_dispatch(w,.Read)
	assert(!g.story_journal_view(w).reading)
	assert(g.story_journal_open(w))
	defer g.story_journal_close(w)
	v:=g.story_journal_view(w)
	assert(v.open && !v.reading && v.ledger.status==status && v.ledger.cleared==cleared)
	if status==.Ready { assert_catalog(5) }
	for ch in 1..=g.ROOM_COUNT {
		g.story_journal_dispatch(w,.Chapter,ch)
		v=g.story_journal_view(w)
		if ch>cleared {
			assert(!v.can_read && !v.can_rehearse && v.scene_count==0 && !v.line_ok)
			g.story_journal_dispatch(w,.Read)
			assert(!g.story_journal_view(w).reading)
			continue
		}
		assert(v.can_read && v.scene_count>0)
		for row in 0..<v.scene_count {
			g.story_journal_dispatch(w,.Scene,row)
			g.story_journal_dispatch(w,.Read)
			current:=g.story_journal_view(w)
			assert(current.open && current.reading && current.line_ok && current.scene==row && current.page==0)
			gold:=story.Lines(current.scenes[row].beat)
			assert(current.total==len(gold))
			// The reader cannot launch either branch, even if asked.
			g.story_journal_dispatch(w,.Continue)
			g.story_journal_dispatch(w,.Rehearse)
			assert(g.story_journal_view(w).reading && !g.story_live(w))
			for line,i in gold {
				page:=g.story_journal_view(w)
				assert(page.reading && page.line_ok && page.page==i && page.line==line)
				g.ui_settings_state.vietnamese=false
				assert(g.ui_words(page.line.en,page.line.vi)==line.en)
				g.ui_settings_state.vietnamese=true
				assert(g.ui_words(page.line.en,page.line.vi)==line.vi)
				g.story_journal_dispatch(w,.Next)
			}
			assert(g.story_journal_view(w).page+1==len(gold))
			g.story_journal_dispatch(w,.Back)
			assert(g.story_journal_view(w).open && !g.story_journal_view(w).reading)
		}
	}
	g.story_journal_dispatch(w,.Back)
	assert(!g.story_journal_view(w).open)
	assert(equal_bytes(copy_game,mem.ptr_to_bytes(w)) && equal_bytes(copy_story,mem.ptr_to_bytes(&g.story_session)))
	fmt.printf("PASS journal from new process: %v/%d; verbatim VI/EN/speaker, exact same Game and gates, no reward or auto-launch\n",status,cleared)
}

main :: proc() {
	assert(len(os.args)==2)
	g.ui_settings_state,g.ui_settings_loaded=g.ui_default_settings(),true
	switch os.args[1] {
	case "earn": earn()
	case "reread": reread(.Ready,5)
	case "corrupt": reread(.Corrupt,4)
	case "disabled": reread(.Disabled,0)
	case: assert(false)
	}
}
