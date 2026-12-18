package game

import "core:fmt"
import "core:time"
import rl "vendor:raylib"

ED_SLICE_INPUTS :: 512
ED_SLICE_TIME :: 2*time.Millisecond
ED_CANCEL_PROOF :: Rect{733,376,194,38}
Editor_Replay_State :: enum { Idle, Running, Passed, Failed }
Editor_Replay_Run :: struct {
	game:Game,
	total,done:int,
	state:Editor_Replay_State,
	outcome:Challenge_Outcome,
}
Editor_Job_Kind :: enum { Idle, Live, Room, Import, Legacy, Export }
Editor_Proof_Job :: struct {
	kind:Editor_Job_Kind,
	run:Editor_Replay_Run,
	room:Editor_Room,
	proof:Editor_Proof,
	meta:Editor_Metadata,
	name:Editor_Name,
	goals:u64,
	slices:int,
	max_slice_ms:f64,
}
editor_proof_job:Editor_Proof_Job
editor_live_verified,editor_live_goal_verified:bool

editor_replay_begin :: proc(run:^Editor_Replay_Run,r:^Editor_Room,total:int,checksum:u64,rules:^Challenge_Rules=nil) -> bool {
	run.state=.Failed
	if total<1 || total>ED_PROOF_CAP || checksum!=editor_checksum(r) { return false }
	run.game=Game{mode=.Play,practice=true,editor_room=1}
	if !editor_room_load(&run.game,r) { return false }
	if rules!=nil && editor_has_challenge(rules^) &&
	   (!editor_room_rules_valid(rules^) || !challenge_attach(&run.game,CHALLENGE_WORKSHOP,rules^)) { return false }
	run.done,run.total,run.outcome,run.state=0,total,{},.Running
	return true
}

editor_replay_slice :: proc(run:^Editor_Replay_Run,tape:[]u8,budget:int,time_limit:time.Duration) {
	if run.state!=.Running { return }
	if run.total!=len(tape) { run.state=.Failed; return }
	t0:=time.tick_now()
	prior,feet:=editor_verifying,ui_feet
	editor_verifying=true
	defer { editor_verifying=prior; ui_feet=feet }
	g:=&run.game
	stop:=run.done+min(budget,run.total-run.done)
	for run.done<stop {
		b:=tape[run.done]
		if !editor_valid_word(b) || g.mode!=.Play { run.state=.Failed; return }
		step(g,editor_decode(b))
		run.done+=1
		if g.finished_run || g.mode==.Won {
			if run.done!=run.total { run.state=.Failed; return }
			if g.challenge.id==CHALLENGE_WORKSHOP { run.outcome=challenge_outcome(g) }
			run.state=.Passed
			return
		}
		if g.mode==.Rewinding { finish_rewind(g) }
		if time_limit>0 && time.tick_since(t0)>=time_limit { break }
	}
	if run.done==run.total { run.state=.Failed }
}

editor_job_busy :: proc() -> bool { return editor_proof_job.kind!=.Idle }

editor_job_begin :: proc(kind:Editor_Job_Kind,r:^Editor_Room,p:^Editor_Proof,m:^Editor_Metadata,name:Editor_Name,goals:u64) -> bool {
	if editor_job_busy() { return false }
	j:=&editor_proof_job
	if !editor_replay_begin(&j.run,r,p.len,p.checksum,&m.rules) { return false }
	j.kind,j.room,j.proof,j.meta,j.name,j.goals=kind,r^,p^,m^,name,goals
	j.slices,j.max_slice_ms=0,0
	return true
}

editor_job_start_live :: proc(p:^Editor_Proof) -> bool {
	return editor_job_begin(.Live,&editor_draft,p,&editor_meta,{},0)
}

editor_job_cancel :: proc() {
	j:=&editor_proof_job
	if j.kind==.Idle { return }
	msg:="Replay check cancelled. Your previous proof is unchanged."
	if j.kind==.Export { msg="Export cancelled. No file created; replay opt-in can be turned off." }
	editor_status=msg
	if editor_dialog!=.Closed { editor_dialog_note=msg }
	j.kind,j.run.state=.Idle,.Idle
}

editor_job_tick :: proc() {
	j:=&editor_proof_job
	if j.kind==.Idle { return }
	t0:=time.tick_now()
	editor_replay_slice(&j.run,j.proof.tape[:j.proof.len],ED_SLICE_INPUTS,ED_SLICE_TIME)
	j.slices+=1
	j.max_slice_ms=max(j.max_slice_ms,time.duration_milliseconds(time.tick_since(t0)))
	if j.run.state==.Running { return }
	kind:=j.kind
	j.kind=.Idle
	expected_goal:=editor_goal_checksum(&j.room,j.meta.rules) if j.run.outcome.passed else 0
	if j.run.state!=.Passed || (j.goals!=0 && j.goals!=expected_goal) {
		editor_status="Replay failed its exact check. Previous proof unchanged."
		if kind==.Export { editor_status="Replay failed its exact check; no file created. Turn off F6 to export room only." }
		if editor_dialog!=.Closed { editor_dialog_note=editor_status }
		return
	}
	j.proof.goal_checksum=expected_goal if kind==.Live else j.goals
	if kind==.Export {
		_=editor_export_done(j.name,&j.room,&j.meta,&j.proof)
		return
	}
	if kind==.Live {
		// Validate the current exact draft again, independently of drag feedback.
		editor_validate_draft()
		if editor_draft!=j.room || editor_meta.rules!=j.meta.rules || editor_validation.problem!="" {
			editor_status="Draft changed before proof could be committed."
			return
		}
		editor_live_verified=true
		editor_live_goal_verified=j.proof.goal_checksum!=0
		if !editor_live_goal_verified && editor_has_goal_proof() {
			editor_status="Portal valid; cap missed. Previous challenge proof kept."
			return
		}
		editor_certificate=j.proof
		editor_proof_stale=false
		editor_dirty=true
		editor_status="Portal clear verified. Ctrl+S saves its proof."
		if editor_has_challenge(j.meta.rules) {
			editor_status="Portal and authored challenge verified." if editor_live_goal_verified else "Portal valid, but a challenge cap was missed."
		}
	} else {
		editor_job_apply_room(kind,&j.room,&j.proof,&j.meta,j.name)
	}
}

editor_job_frame :: proc(cancel:bool) {
	if cancel { editor_job_cancel() }
	else { editor_job_tick() }
}

// Bounded parse still happens once on selection. Only the exact playback
// uses the frame controller. The outline/thumbnails never certify a tape.
editor_job_read :: proc(kind:Editor_Job_Kind,path:string,name:Editor_Name) -> bool {
	r:Editor_Room
	p:Editor_Proof
	m:Editor_Metadata
	input:Editor_Pending_Proof
	strict:=kind==.Import
	loaded:=path!="" && editor_read_file(path,&r,&p,strict,&m,false,&input)
	if !loaded || input.bad {
		if kind!=.Legacy {
			editor_dialog_note="Room or attached replay rejected. Draft unchanged."
		}
		return false
	}
	if input.proof.len==0 {
		editor_job_apply_room(kind,&r,&p,&m,name)
		return true
	}
	if !editor_job_begin(kind,&r,&input.proof,&m,name,input.claim) {
		editor_dialog_note="Replay does not match this layout. Draft unchanged."
		return false
	}
	return true
}

editor_job_apply_room :: proc(kind:Editor_Job_Kind,r:^Editor_Room,p:^Editor_Proof,m:^Editor_Metadata,name:Editor_Name) {
	if kind==.Import {
		editor_import_room,editor_import_proof,editor_import_meta,editor_import_name=r^,p^,m^,name
		editor_import_check=editor_check(r)
		editor_import_previewed=true
		editor_dialog=.Import_Preview
		editor_dialog_note="Checked offline. Nothing has been written or loaded into the editor."
		return
	}
	editor_draft,editor_certificate,editor_meta,editor_current_name=r^,p^,m^,name
	editor_local_draft_name={}
	editor_undo,editor_redo={},{}
	editor_selected={}
	editor_proof_stale=false
	editor_dirty=false
	editor_validate_draft()
	editor_dialog=.Closed
	editor_status="Loaded a legacy copy. Its original stays unchanged." if name.len==0 else "Loaded named room."
}

editor_job_draw :: proc() {
	if !editor_job_busy() { return }
	j:=&editor_proof_job
	block(0,0,W,H,alpha(INK,204))
	panel:=Rect{330,243,620,190}
	rl.DrawRectangleRounded(panel,0.16,6,INK)
	rl.DrawRectangleRoundedLinesEx(panel,0.16,6,2,TEAL)
	rw_text("CHECKING EXACT WORKSHOP INPUT",354,265,23,LIGHT)
	caption:=fmt.tprintf("%d / %d inputs replayed",j.run.done,j.run.total)
	rw_text(caption,354,306,19,TEAL)
	bar:=Rect{354,340,573,12}
	block(bar.x,bar.y,bar.width,bar.height,alpha(TEAL,35))
	block(bar.x,bar.y,bar.width*f32(j.run.done)/f32(j.run.total),bar.height,TEAL)
	rw_text("Existing proof is kept until success.",354,386,16,LIGHT)
	editor_draw_button(ED_CANCEL_PROOF,"CANCEL  /  BACKSPACE",HOT,false,editor_mouse_position())
}

// The headless fixtures drain the same controller an interactive frame calls.
editor_job_flush :: proc() {
	for editor_job_busy() { editor_job_tick() }
}
