package main

import "core:os"

Suspension_Session :: struct {
	view:Suspend_UI_View,
	cached,storage:bool,
	mode:Difficulty,
	pending:bool,
	stage,beacon:int,
}
suspend_session:Suspension_Session

suspend_refresh :: proc(g:^Game) {
	s:=&suspend_session
	slot:=suspend_read(g.difficulty)
	defer delete(slot.bytes)
	s.cached,s.mode=true,g.difficulty
	suspend_view_slot(g,slot)
}

suspend_flow_start :: proc() {
	override,set:=os.lookup_env("REWIND_SAVE_DIR", context.allocator)
	defer delete(override)
	suspend_session=Suspension_Session{storage=!set || override!=""}
}

suspend_view_slot :: proc(g:^Game,slot:Suspend_Read) {
	v:=&suspend_session.view
	v.status,v.meta,v.previous,v.legacy_build=slot.status,slot.meta,slot.previous,slot.legacy_build
	if v.status==.Ready && v.meta.stage>g.unlocked { v.status=.Mismatch }
}

suspend_game_ui :: proc(g:^Game,r:^Run_Recorder,t:^Training,buttons:UI_Buttons) -> bool {
	s:=&suspend_session
	if !s.storage { return false }
	if g.mode!=.Menu { s.cached=false }
	if g.mode==.Menu && (!s.cached || s.mode!=g.difficulty) { suspend_refresh(g) }
	s.view.eligible=g.mode==.Pause && t.kind==.None && suspend_eligible(g)
	if g.mode!=.Pause { s.view.notice="" }
	if g.mode==.Pause && (t.kind!=.None || !suspend_campaign(g)) { return false }
	was_modal:=suspend_ui_modal_open()
	action:=suspend_ui_input(g,buttons,s.view)
	switch action {
	case .None: return was_modal || suspend_ui_modal_open()
	case .Cancel: s.view.confirm_fresh=false
	case .Fresh:
		s.view.confirm_fresh=false
		training_clean(t)
		g.rec=r
		g.unlocked=max(0,r.unlocked-1)
		restart(g)
	case .Continue:
		slot:=suspend_read(g.difficulty)
		defer delete(slot.bytes)
		suspend_view_slot(g,slot)
		if s.view.status==.Ready {
			if suspend_restore(slot.bytes,g,r) { training_clean(t); return true }
			s.view.status=.Corrupt
		}
		// A disk change after menu preflight never starts a fresh run.
		if s.view.status==.None { s.view.status=.Unavailable }
		suspend_ui_control.phase=.Problem
	case .Discard:
		if g.mode!=.Menu || s.view.status!=.Ready { return true }
		if !suspend_discard(g.difficulty,true) {
			s.view.status=.Unavailable
			suspend_ui_control.phase=.Problem
			return true
		}
		suspend_refresh(g)
	case .Save_Exit:
		if !s.view.eligible { return true }
		payload:=suspend_build(g)
		defer delete(payload)
		if !suspend_write(g.difficulty,payload) {
			s.view.notice="Save could not be written; still paused."
			return true
		}
		s.cached,s.pending=false,false
		g.mode=.Menu
	case .Toggle_Auto:
		s.view.autosave=!s.view.autosave
		s.pending=false
	}
	return true
}

suspend_autosave_tick :: proc(g:^Game, previous:Mode,stage,beacon:int) {
	s:=&suspend_session
	if !s.storage || !s.view.autosave { return }
	keep:=suspend_campaign(g)
	if !keep || g.stage!=stage || (s.pending && (g.stage!=s.stage || g.level.checkpoint!=s.beacon)) { s.pending=false }
	if !keep { return }
	if previous==.Play && g.stage==stage && g.level.checkpoint>beacon {
		s.pending,s.stage,s.beacon=true,stage,g.level.checkpoint
	}
	if !s.pending || g.mode!=.Play { return }
	// Never label a checkpoint fallback, an unsafe pose or a subsequent
	// visit to a previously activated flag as a new automatic snapshot.
	s.pending=false
	if g.hero.ground!=g.level.checkpoint || !past_clear(g,g.hero) || hazard_kind(g,g.hero.body)!=.None { return }
	p:=suspend_build(g)
	defer delete(p)
	_ = suspend_write(g.difficulty,p,true)
}
