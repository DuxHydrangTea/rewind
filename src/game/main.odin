package game

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

Run_App :: proc() {
	arg: string
	if len(os.args)>1 { arg=os.args[1] }
	if arg=="--version" { fmt.print("Rewind ",string(#load("../../VERSION"))); return }
	if arg=="--verify" { verify(); return }
	if arg=="--verify-source-fingerprints" { verify_source_fingerprints(); return }
	if arg=="--migrate-campaign-best" { campaign_best_migration_entry(os.args); return }
	if arg=="--migrate-suspend-stdin" { suspend_migration_entry(os.args); return }
	if arg=="--verify-suspend-migration" { verify_suspend_migration(); return }
	if arg=="--verify-suspend" || arg=="--fixture-suspend" || arg=="--verify-suspend-auto" || arg=="--fixture-suspend-interrupt" { suspend_cli(os.args); return }
	if arg=="--fixture-pack" || arg=="--verify-pack" { pack_command(os.args,arg=="--fixture-pack"); return }
	if arg=="--pack-replay" || arg=="--verify-pack-replay" { pack_replay_entry(os.args,arg=="--pack-replay"); return }
	initial_pack:Pack_Layout
	pack_requested:=arg=="--pack"
	if pack_requested && (len(os.args)!=3 || !pack_read_file(os.args[2],&initial_pack)) {
		fmt.eprintln("Refused: choose a valid, bounded room pack with --pack FILE.")
		os.exit(2)
	}
	if arg=="--verify-water" { verify_water_suite(); return }
	if arg=="--verify-cable" { verify_cable_suite(); return }
	if arg=="--verify-trace" { verify_trace_suite(); return }
	if arg=="--fixture-trace" { trace_fixture_entry(os.args); return }
	if arg=="--verify-rhythm" { verify_rhythm_suite(); return }
	if arg=="--verify-packs" { verify_pack_suite(); return }
	if arg=="--verify-lien-khu" { verify_lien_khu_suite(); return }
	if arg=="--verify-echo-links-core" { verify_echo_links_core(); verify_echo_links_boundaries(); verify_echo_overlap(); return }
	if arg=="--verify-echo-links" { verify_echo_links_suite(); return }
	if arg=="--verify-trip" { verify_trip_evidence(); verify_trip_visual(); return }
	if arg=="--verify-ferry" { verify_ferry_core(); verify_ferry_exit_interlock(); verify_ferry_rooms(); verify_ferry_replay(); verify_ferry_progress(); verify_dispatch_visual(); return }
	if arg=="--verify-ferry-desk" { verify_ferry_key_probes(); verify_ferry_desk_visual(); return }
	if arg=="--fixture-ferry" { ferry_fixture_entry(os.args); return }
	if arg=="--verify-momentum" { verify_momentum_core(); verify_momentum_rooms(); verify_momentum_replay(); verify_momentum_progress(); verify_momentum_visual(); return }
	if arg=="--fixture-momentum" { momentum_fixture_entry(os.args); return }
	if arg=="--verify-story-boundary" { verify_story_boundary(); return }
	if arg=="--verify-story-receipts" { verify_story_receipts(); return }
	if arg=="--verify-story-journal" { verify_story_boundary(); verify_story_journal_visual(); return }
	if arg=="--fixture-echo-overlap" { pack_command(os.args,true,overlap=true); return }
	if arg=="--fixture-lien-khu" { pack_command(os.args,true,true); return }
	if arg=="--fixture-echo-links" { pack_command(os.args,true,false,true); return }
	if arg=="--fixture-echo-links-replay" { echo_links_replay_fixture_entry(os.args); return }
	if arg=="--fixture-lien-khu-replay" { lien_khu_replay_fixture_entry(os.args); return }
	if arg=="--audit-profile-item" { profile_audit_entry(os.args); return }
	if arg=="--workshop-transfer" { editor_transfer_entry(os.args); return }
	if arg=="--verify-legacy-profile" { verify_legacy_profile(); return }
	if arg=="--fixture-challenge" { challenge_fixture_entry(os.args); return }
	if arg=="--fixture-water" { water_fixture_entry(os.args); return }
	if arg=="--fixture-cable" { cable_fixture_entry(os.args); return }
	if arg=="--fixture-rhythm" { rhythm_fixture_entry(os.args); return }
	if arg=="--fixture-replay" { replay_fixture_entry(os.args); return }
	if arg=="--replay" || arg=="--verify-replay" { replay_file_entry(os.args,arg=="--replay"); return }
	render_test:=arg=="--verify-render-scale" || arg=="--verify-workshop-render" || arg=="--verify-replay-render" || arg=="--verify-workshop-trace" || arg=="--verify-workshop-optical-pack"
	benchmark_scale:u8=100
	if arg=="--benchmark" && len(os.args)>2 {
		if len(os.args)!=4 || os.args[2]!="--scale" {
			fmt.eprintln("Usage: ghost_ledger --benchmark [--scale 50|75|100]")
			os.exit(2)
		}
		switch os.args[3] {
		case "50": benchmark_scale=50
		case "75": benchmark_scale=75
		case "100": benchmark_scale=100
		case: fmt.eprintln("Scale must be 50, 75 or 100."); os.exit(2)
		}
	}
	hidden:=arg=="--smoke" || arg=="--snap" || arg=="--benchmark" || render_test
	if hidden {
		rl.SetConfigFlags({.WINDOW_HIDDEN,.WINDOW_ALWAYS_RUN,.MSAA_4X_HINT})
		if render_test { rl.SetConfigFlags({.WINDOW_RESIZABLE}) }
		rl.SetTraceLogLevel(.WARNING)
	} else { rl.SetConfigFlags({.MSAA_4X_HINT,.WINDOW_RESIZABLE}) }
	rl.InitWindow(W,H,"REWIND  /  Ghost Ledger")
	defer rl.CloseWindow()
	assert(rl.IsWindowReady())
	rl.SetTargetFPS(60)
	ui_frame_init()
	if hidden {
		// Goldens and native performance probes are independent of a local
		// preferences file and of whichever render mode the user plays.
		ui_settings_state,ui_settings_loaded=ui_default_settings(),true
		world_scale_override=100
	} else { ui_settings_init() }
	defer ui_frame_close()
	if !hidden { perf_apply_cap(); ui_sound_open() }
	defer ui_sound_close()
	if arg=="--benchmark" { dense_benchmark(benchmark_scale); return }
	editor_init()
	if arg=="--verify-render-scale" { verify_world_scale_hidden(); return }
	if arg=="--verify-workshop-render" { editor_verify_round15_hidden(); return }
	if arg=="--verify-workshop-trace" { editor_verify_trace_hidden(); return }
	if arg=="--verify-workshop-optical-pack" { editor_verify_round17_hidden(); return }
	if arg=="--verify-replay-render" { verify_replay_render_scale(); return }
	if hidden { smoke(arg=="--snap"); return }
	run(arg=="--demo",&initial_pack if pack_requested else nil)
}

cable_shortcut :: proc() -> bool {
	return rl.IsKeyPressed(.F8) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL))
}

rhythm_shortcut :: proc() -> bool {
	return rl.IsKeyPressed(.F7) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL))
}

water_shortcut :: proc() -> bool {
	return rl.IsKeyPressed(.F5) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL))
}

menu_controls :: proc(g,drill:^Game, demo:^bool, r:^Run_Recorder, selection:^int, buttons:UI_Buttons) {
	enter:=buttons.confirm
	if g.pack!=nil {
		if buttons.pause {
			if g.mode==.Pause { g.mode=.Play }
			else if g.mode==.Play { g.mode=.Pause }
		}
		return
	}
	if g.challenge.id!=0 {
		if buttons.pause {
			if g.mode==.Pause { g.mode=.Play }
			else if g.mode==.Play { g.mode=.Pause }
		}
		return
	}
	if rl.IsKeyPressed(.F3) { g.debug_hitboxes=!g.debug_hitboxes }
	if g.mode!=.Review && rl.IsKeyPressed(.N) { g.lore_enabled=!g.lore_enabled }
	if g.checkpoint_drill {
		if buttons.back || (g.mode==.Pause && (enter || rl.IsKeyPressed(.T))) {
			end_checkpoint_drill(g,drill)
		} else if buttons.reset || (g.mode==.Won && enter) {
			reset_checkpoint_drill(g,drill)
		} else if buttons.pause {
			if g.mode==.Pause { g.mode=.Play }
			else if g.mode==.Play { g.mode=.Pause }
		}
		return
	}
	if g.mode==.Pause && !demo^ && (enter || rl.IsKeyPressed(.T)) {
		if begin_checkpoint_drill(g,drill) { return }
	}
	if g.editor_room>0 {
		if buttons.pause && g.mode==.Pause { g.mode=.Play }
		else if buttons.pause && g.mode==.Play { g.mode=.Pause }
		return
	}
	if g.mode==.Cable_Menu {
		if cable_picker_back(buttons) || cable_shortcut() { g.mode=.Menu; return }
		selection^=cable_picker_move(selection^,buttons)
		if room:=cable_picker_click(); room>0 || enter || buttons.practice {
			g.rec=r
			launch_cable(g,room if room>0 else selection^,!buttons.practice)
			demo^=false
		}
		return
	}
	if cable_shortcut() && (g.mode==.Pause || g.mode==.Over || g.mode==.Won || (g.cable_id>0 && g.mode==.Play)) {
		selection^=max(1,g.cable_id)
		g.mode=.Cable_Menu
		return
	}
	if g.mode==.Rhythm_Menu {
		if rhythm_picker_back(buttons) || rhythm_shortcut() { g.mode=.Menu; return }
		selection^=rhythm_picker_move(selection^,buttons)
		if room:=rhythm_picker_click(); room>0 || enter || buttons.practice {
			g.rec=r
			launch_rhythm(g,room if room>0 else selection^,!buttons.practice)
			demo^=false
		}
		return
	}
	if (rhythm_shortcut() && (g.mode==.Menu || g.mode==.Over || g.mode==.Won || g.mode==.Pause ||
	    (g.rhythm_id>0 && g.mode==.Play))) || (g.mode==.Menu && rhythm_hub_click()) {
		selection^=max(1,g.rhythm_id)
		g.mode=.Rhythm_Menu
		return
	}
	if g.mode==.Water_Menu {
		if water_back_requested(buttons) || water_shortcut() { g.mode=.Menu; return }
		selection^=water_picker_move(selection^,buttons)
		if room:=water_picker_click(); room>0 || enter {
			g.rec=r
			launch_water(g,room if room>0 else selection^)
			demo^=false
		}
		return
	}
	if water_shortcut() && (g.mode==.Over || g.mode==.Won || g.mode==.Pause ||
	   (g.water_id>0 && g.mode==.Play)) {
		selection^=max(1,g.water_id)
		g.mode=.Water_Menu
		return
	}
	if g.mode==.Wind_Menu {
		if station_back_requested(buttons) || rl.IsKeyPressed(.F12) { g.mode=.Menu; return }
		selection^=station_picker_move(selection^,buttons)
		if room:=station_picker_click(); room>0 || enter {
			g.rec=r
			launch_wind(g,room if room>0 else selection^)
			demo^=false
		}
		return
	}
	if rl.IsKeyPressed(.F12) && (g.mode==.Menu || g.mode==.Over || g.mode==.Won ||
	   g.mode==.Pause || (g.wind_id>0 && g.mode==.Play)) {
		selection^=max(1,g.wind_id)
		g.mode=.Wind_Menu
		return
	}
	if g.mode==.Annex_Menu {
		if buttons.back || (rl.IsKeyPressed(.F4) && !pack_shortcut()) { g.mode=.Menu; return }
		delta:=int(buttons.right || buttons.down)-int(buttons.left || buttons.up)
		selection^=clamp(selection^+delta,1,annex_count)
		if enter { launch_annex(g,selection^) }
		return
	}
	if rl.IsKeyPressed(.F4) && !pack_shortcut() && (g.mode==.Menu || g.mode==.Over || g.mode==.Won ||
	   g.mode==.Pause || g.annex_id>0) {
		selection^=max(1,g.annex_id)
		g.mode=.Annex_Menu
		return
	}
	if (g.mode==.Menu || g.mode==.Over || g.mode==.Won || g.remix_id>0) &&
	   ((rl.IsKeyPressed(.F7) && !rhythm_shortcut()) || (g.remix_id>0 && rl.IsKeyPressed(.F8) && !cable_shortcut())) {
		id:=weekly_now() if rl.IsKeyPressed(.F7) else g.remix_id%WEEKLY_COUNT+1
		load_weekly(g,id)
		demo^=false
		return
	}
	if rl.IsKeyPressed(.V) {
		g.rec=nil
		restart(g)
		demo^=true
		return
	}
	if buttons.reset && g.annex_id>0 { launch_annex(g,g.annex_id); return }
	if buttons.reset && g.remix_id>0 { load_weekly(g,g.remix_id); return }
	if buttons.reset || (enter && demo^) {
		g.rec=r
		g.unlocked=max(0,r.unlocked-1)
		restart(g)
		demo^=false
		return
	}
	if g.mode==.Practice_Menu {
		if buttons.practice || buttons.back { g.mode=.Menu; return }
		delta:=int(buttons.right || buttons.down)-int(buttons.left || buttons.up)
		selection^=clamp(selection^+delta,0,g.unlocked)
		if enter { begin_practice(g,selection^) }
		return
	}
	if g.mode==.Menu || g.mode==.Over || g.mode==.Won {
		if rl.IsKeyPressed(.M) { g.difficulty=Difficulty((int(g.difficulty)+1)%3) }
		if rl.IsKeyPressed(.K) { g.skip_fx=!g.skip_fx }
		if buttons.practice { selection^=0; g.mode=.Practice_Menu; return }
		if enter {
			if g.trace_id>0 { g.rec=r; launch_trace(g,g.trace_id,!g.trace_practice) }
			else if g.cable_id>0 { g.rec=r; launch_cable(g,g.cable_id,!g.cable_practice) }
			else if g.rhythm_id>0 { g.rec=r; launch_rhythm(g,g.rhythm_id,!g.rhythm_practice) }
			else if g.water_id>0 { g.rec=r; launch_water(g,g.water_id) }
			else if g.wind_id>0 { g.rec=r; launch_wind(g,g.wind_id) }
			else if g.remix_id>0 { load_weekly(g,g.remix_id) }
			else if g.annex_id>0 { launch_annex(g,g.annex_id) }
			else if g.practice { begin_practice(g,g.stage) }
			else { restart(g) }
		}
	}
	if g.mode==.Play && g.practice && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.trace_id==0 && rl.IsKeyPressed(.C) {
		p:=safe_beacon(g)
		if past_clear(g,p) {
			record_practice_reset(g.rec,g)
			g.hero=p
			g.history_at,g.history_count=0,0
		}
	}
	if buttons.pause {
		if g.mode==.Pause { g.mode=.Play }
		else if g.mode==.Play { g.mode=.Pause }
	}
	if rl.IsKeyPressed(.G) { g.ghost_enabled=!g.ghost_enabled }
}

restart_current :: proc(g,drill:^Game,t:^Training,demo:bool,r:^Run_Recorder) {
	if g.pack!=nil {
		s:=g.pack
		g.rec=r
		pack_launch_room(g,s,s.index,s.practice)
		return
	}
	if g.editor_room>0 { launch_editor_game(g); return }
	if g.checkpoint_drill { reset_checkpoint_drill(g,drill); training_clean(t); return }
	if t.kind!=.None { training_start(g,t,t.kind); return }
	if g.trace_id>0 { g.rec=r; launch_trace(g,g.trace_id,!g.trace_practice); return }
	if g.cable_id>0 { g.rec=r; launch_cable(g,g.cable_id,!g.cable_practice); return }
	if g.rhythm_id>0 { g.rec=r; launch_rhythm(g,g.rhythm_id,!g.rhythm_practice); return }
	if g.water_id>0 { launch_water(g,g.water_id); return }
	if g.wind_id>0 { launch_wind(g,g.wind_id); return }
	if g.annex_id>0 { launch_annex(g,g.annex_id); return }
	if g.remix_id>0 { load_weekly(g,g.remix_id); return }
	if g.practice { g.rec=r; begin_practice(g,g.stage); training_clean(t); return }
	if !demo { g.rec=r }
	load_room(g,g.stage)
}

dispatch_hub :: proc(g:^Game,t:^Training,demo:^bool,r:^Run_Recorder,selection:^int,a:UI_Hub_Action) {
	training_clean(t)
	demo^=false
	switch a {
	case .None:
	case .Campaign:
		g.rec=r
		g.unlocked=max(0,r.unlocked-1)
		restart(g)
	case .Practice:
		g.rec=r
		g.unlocked=max(0,r.unlocked-1)
		g.mode=.Practice_Menu
		selection^=0
	case .Workshop: editor_enter(g)
	case .Annex: g.mode=.Annex_Menu; selection^=1
	case .Weekly: load_weekly(g,weekly_now())
	case .Wind: g.mode=.Wind_Menu; selection^=max(1,g.wind_id)
	case .Water: g.mode=.Water_Menu; selection^=max(1,g.water_id)
	case .Cable: g.mode=.Cable_Menu; selection^=max(1,g.cable_id)
	}
}

workshop_challenge_recorder :: proc(g:^Game,r:^Run_Recorder) {
	if g.mode==.Play && g.challenge.id==CHALLENGE_WORKSHOP && !editor_open && g.ticks==0 && g.rec==nil {
		g.rec=r
		record_reset(r,g)
	}
}

launch_from_journey :: proc(g:^Game,t:^Training,r:^Run_Recorder,a:Journey_Target) {
	// The map may be opened while a run is paused, but never replaces it.
	if !a.valid || g.mode==.Pause || g.challenge.id!=0 || !journey_target_available(a,r.unlocked) { return }
	training_clean(t)
	g.rec=r
	g.unlocked=max(0,r.unlocked-1)
	switch a.chapter {
	case .All:
	case .Campaign: begin_practice(g,a.room-1)
	case .Annex: launch_annex(g,a.room)
	case .Wind: launch_wind(g,a.room)
	}
}

resolve_overlay :: proc(g:^Game,dt:f32,action:bool) {
	switch g.mode {
	case .Rewinding:
		if action || g.skip_fx { finish_rewind(g) }
	case .Review:
		if g.pack!=nil { return }
		if g.challenge.id!=0 { advance_room(g); return }
		if g.rec!=nil { record_review_input(g.rec) }
		if g.rec!=nil { highlight_update(g.rec,dt,action,g.skip_fx) }
		if g.rec==nil || !g.rec.showcase { advance_room(g) }
	case .Menu,.Play,.Over,.Won,.Pause,.Practice_Menu,.Annex_Menu,.Wind_Menu,.Challenge_Menu,.Challenge_Countdown,.Water_Menu,.Pack_Menu,.Rhythm_Menu,.Cable_Menu,.Trace_Menu,.Momentum_Menu,.Ferry_Menu:
	}
}

run :: proc(autoplay:bool,initial:^Pack_Layout=nil) {
	g:Game
	defer if story_live(&g) { story_session={} }
	defer story_journal={}
	defer momentum_close(&g)
	defer ferry_close(&g)
	defer ferry_desk={}
	defer trip_reset()
	pack_session:=new(Pack_Session)
	defer free(pack_session)
	district_session:=new(Pack_Session)
	defer free(district_session)
	optical_session:=new(Pack_Session)
	defer free(optical_session)
	training:Training
	training_init(&training)
	defer training_close(&training)
	drill:=new(Game)
	defer free(drill)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	challenge_rec:=new(Run_Recorder)
	defer free(challenge_rec)
	defer run_close(challenge_rec)
	challenge_rec.persist=true
	challenge_prior:=new(Game)
	defer free(challenge_prior)
	challenge_menu:=Challenge_UI{prior=challenge_prior}
	demo:=autoplay
	if initial==nil { run_init(r); if !demo { g.rec=r } }
	else { r.persist=true; r.unlocked=1 }
	g.unlocked=max(0,r.unlocked-1)
	g.ghost_enabled=true
	restart(&g)
	if !demo { g.mode,g.rec=.Menu,r }
	accum:f32
	selection:=0
	if initial!=nil {
		if pack_session_open(pack_session,initial,false,true) {
			pack_session.scope_only=true
			g.pack,g.mode=pack_session,.Pack_Menu
		} else { run_init(r); g.unlocked=max(0,r.unlocked-1) }
	}
	pending,pending_action:=false,false
	frame_clock:Frame_Recovery
	suspend_flow_start()
	for !rl.WindowShouldClose() {
		started_frame:=rl.GetTime() if perf_collecting() else -1
		frame_dt:=rl.GetFrameTime()
		perf_frame_begin(f64(frame_dt))
		dt:=min(frame_dt,0.1)
		geometry:=rl.IsWindowResized()
		before_focus:=g.mode
		unfocused:=ui_focus_gate(&g)
		blocked:=unfocused || rl.IsWindowMinimized() || (before_focus==.Play && g.mode==.Pause)
		timing_discard:=frame_discard_time(&frame_clock,rl.GetScreenWidth(),rl.GetScreenHeight(),blocked,geometry)
		if timing_discard {
			dt=0
			pending,pending_action,accum=false,false,0
			if story_live(&g) { story_drop_input() }
			if momentum_owned(&g) { momentum_reset_input() }
			if ferry_owned(&g) { ferry_reset_input() }
			if trip_practicing(&g) { trip_brake() }
		}
		if blocked {
			ferry_desk_focus_lost(&g)
			if suspend_ui_modal_open() { suspend_ui_focus_lost() }
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if rl.IsKeyPressed(.F11) {
			ui_fullscreen_input()
			frame_clock.discard_next=true
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if story_journal_is_open(&g) {
			input,buttons:=ui_controls(&g,false)
			story_journal_input(&g,buttons,input)
			pending,pending_action,accum=false,false,0
			paint(&g,false,0,nil,nil,started_frame)
			continue
		}
		if trip_control(&g,&training,demo,&selection,dt) {
			pending,pending_action,accum=false,false,0
			t:=&trip_state.exercise if trip_practicing(&g) else &training
			paint(&g,demo,selection,t,&challenge_menu,started_frame)
			continue
		}
		if ferry_owned(&g) {
			if ferry_desk_engaged(&g) {
				_,buttons:=ui_controls(&g,false)
				ferry_desk_control(&g,selection,buttons)
			} else if perf_control(&g) || ui_settings_handle(&g) {
				ferry_reset_input()
			} else {
				cmd,buttons:=ui_controls(&g,false)
				if !ferry_desk_control(&g,selection,buttons) {
					ferry_frame(&g,&selection,cmd,buttons,dt)
					if ferry_owned(&g) { ui_hint_tick(&g,buttons.hint,dt) }
				}
			}
			if !ferry_owned(&g) { frame_clock.discard_next=true }
			pending,pending_action,accum=false,false,0
			paint(&g,false,selection,nil,nil,started_frame)
			continue
		}
		if momentum_owned(&g) {
			if perf_control(&g) || ui_settings_handle(&g) {
				momentum_reset_input()
			} else {
				cmd,buttons:=ui_controls(&g,false)
				momentum_frame(&g,&selection,cmd,buttons,dt)
				if momentum_owned(&g) { ui_hint_tick(&g,buttons.hint,dt) }
			}
			if !momentum_owned(&g) { frame_clock.discard_next=true }
			pending,pending_action,accum=false,false,0
			paint(&g,false,selection,nil,nil,started_frame)
			continue
		}
		if story_live(&g) {
			if !story_session.modal && (perf_control(&g) || ui_settings_handle(&g)) {
				story_drop_input()
			} else {
				cmd,buttons:=ui_controls(&g,false)
				story_frame(&g,cmd,buttons,dt)
			}
			if !story_live(&g) { frame_clock.discard_next=true }
			pending,pending_action,accum=false,false,0
			paint(&g,false,0,nil,nil,started_frame)
			continue
		}
		if !profile_help_open && !suspend_ui_modal_open() && perf_control(&g) {
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		editor_ok:=g.pack==nil && ((g.challenge.id==0 && g.mode!=.Challenge_Menu) || g.challenge.id==CHALLENGE_WORKSHOP)
		if g.challenge.id==CHALLENGE_WORKSHOP && !profile_help_open && !editor_open && !ui_settings_open &&
		   !ui_restart_modal.open && !suspend_ui_modal_open() && (g.mode==.Play || g.mode==.Pause) &&
		   (rl.IsKeyPressed(.F2) || rl.IsKeyPressed(.T)) { record_challenge_attempt(g.rec,&g) }
		if !profile_help_open && !suspend_ui_modal_open() && !ui_restart_modal.open && !journey_view.open && ((editor_ok && editor_job_busy() && editor_menu(&g)) || ui_settings_handle(&g) || (editor_ok && editor_menu(&g))) {
			workshop_challenge_recorder(&g,challenge_rec)
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		cmd,buttons:=ui_controls(&g,demo)
		if g.mode==.Menu && !profile_help_open && !suspend_ui_modal_open() && !journey_view.open &&
		   !ui_restart_modal.open && !editor_open && !ui_settings_open &&
		   (ferry_shortcut() || ferry_hub_click()) {
			ferry_open(&g)
			selection,demo=1,false
			pending,pending_action,accum=false,false,0
			paint(&g,false,selection,nil,nil,started_frame)
			continue
		}
		if g.mode==.Menu && !profile_help_open && !suspend_ui_modal_open() && !journey_view.open &&
		   !ui_restart_modal.open && !editor_open && !ui_settings_open &&
		   (story_journal_shortcut() || story_journal_link_click()) {
			story_journal_open(&g)
			demo=false
			pending,pending_action,accum=false,false,0
			paint(&g,false,0,nil,nil,started_frame)
			continue
		}
		if g.mode==.Menu && !profile_help_open && !suspend_ui_modal_open() && !journey_view.open &&
		   !ui_restart_modal.open && !editor_open && !ui_settings_open &&
		   (story_shortcut() || story_hub_click()) {
			story_journal_continue(&g)
			demo=false
			pending,pending_action,accum=false,false,0
			paint(&g,false,0,nil,nil,started_frame)
			continue
		}
		if g.mode==.Menu && !profile_help_open && !suspend_ui_modal_open() && !journey_view.open &&
		   !ui_restart_modal.open && !editor_open && !ui_settings_open &&
		   (momentum_shortcut() || momentum_hub_click()) {
			momentum_open(&g)
			selection,demo=1,false
			pending,pending_action,accum=false,false,0
			paint(&g,false,selection,nil,nil,started_frame)
			continue
		}
		if !demo && !profile_help_open && !journey_view.open && !ui_restart_modal.open &&
		   !editor_open && !ui_settings_open && suspend_game_ui(&g,r,&training,buttons) {
			pending,pending_action,accum=false,false,0
			frame_clock.discard_next=true
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if !journey_view.open && !ui_restart_modal.open && profile_help_control(&g,buttons) {
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if !journey_view.open && !ui_restart_modal.open && !editor_open && g.pack==nil &&
		   trace_menu_input(&g,r,&selection,buttons) {
			training_clean(&training)
			demo=false
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if !journey_view.open && !ui_restart_modal.open &&
		   (pack_hub(&g,pack_session,district_session,optical_session,&selection) || pack_mode_input(&g,r,&selection,buttons)) {
			demo=false
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if (g.mode==.Won || g.mode==.Over) && g.challenge.id==CHALLENGE_WORKSHOP && !ui_restart_modal.open {
			record_challenge_result_input(g.rec)
		}
		if !ui_restart_modal.open && !demo && g.pack==nil && g.challenge.id==0 && g.mode!=.Challenge_Menu {
			if used,target:=journey_handle(&g,r,buttons); used {
				launch_from_journey(&g,&training,r,target)
				pending,pending_action,accum=false,false,0
				paint(&g,demo,selection,&training,&challenge_menu,started_frame)
				continue
			}
		}
		if !ui_restart_modal.open && !demo && g.pack==nil && !water_shortcut() && challenge_ui_input(&challenge_menu,&g,challenge_rec,buttons,dt) {
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if used,ok:=ui_restart_handle(&g,buttons); used {
			if ok {
				if g.challenge.id!=0 && g.challenge.id!=CHALLENGE_WORKSHOP {
					record_challenge_attempt(g.rec,&g)
					challenge_ui_launch(&challenge_menu,&g,challenge_rec,g.challenge.id)
				} else {
					if g.challenge.id==CHALLENGE_WORKSHOP { record_challenge_attempt(g.rec,&g) }
					restart_current(&g,drill,&training,demo,r)
					workshop_challenge_recorder(&g,challenge_rec)
				}
			}
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		if a:=ui_hub_request(&g,buttons); a!=.None && !(g.mode==.Menu && (rhythm_shortcut() || rhythm_hub_click())) {
			dispatch_hub(&g,&training,&demo,r,&selection,a)
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		training.notice_time=max(0,training.notice_time-dt)
		if training_input(&g,&training,&selection,&demo,buttons) {
			pending,pending_action,accum=false,false,0
			paint(&g,demo,selection,&training,&challenge_menu,started_frame)
			continue
		}
		old_mode:=g.mode
		if old_mode==.Rewinding || old_mode==.Review { buttons.reset=false }
		was_training:=training_regular(&g)
		old_stage,old_ticks,old_drill:=g.stage,g.ticks,g.checkpoint_drill
		if old_mode==.Practice_Menu && buttons.confirm { g.rec=r }
		menu_controls(&g,drill,&demo,r,&selection,buttons)
		if was_training!=training_regular(&g) || old_drill!=g.checkpoint_drill ||
		   (training_regular(&g) && (g.stage!=old_stage || g.ticks<old_ticks || buttons.reset)) {
			training_clean(&training)
		}
		if g.mode==.Play && g.practice && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.trace_id==0 && rl.IsKeyPressed(.C) { training.attempt_open=false }
		ui_pause_input(&g,cmd,dt)
		resolve_overlay(&g,dt,buttons.skip)
		sound_transition(old_mode,&g,buttons.skip || g.skip_fx)
		ui_hint_tick(&g,buttons.hint,dt)
		pending=pending || (!timing_discard && g.mode==.Play && old_mode==.Play && cmd.jump)
		pending_action=pending_action || (!timing_discard && g.mode==.Play && cmd.action)
		accum+=training_frame_time(&g,&training,dt)
		for accum>=STEP {
			cmd.jump,cmd.action=pending,pending_action
			if demo && g.editor_room==0 { cmd=navigator(&g) }
			before:=g.mode
			before_stage,before_beacon:=g.stage,g.level.checkpoint
			observed:=trip_before(&g,cmd.axis==0,!demo && training.kind==.None,cmd.jump)
			training_step(&g,&training,cmd)
			trip_after(&g,observed)
			if suspend_session.view.autosave && !demo && training.kind==.None {
				suspend_autosave_tick(&g,before,before_stage,before_beacon)
			}
			sound_transition(before,&g)
			pending,pending_action=false,false
			accum-=STEP
		}
		if g.mode==.Over && g.challenge.id!=0 { record_challenge_attempt(g.rec,&g) }
		journey_observe(&g,r,demo,training.kind!=.None || g.challenge.id!=0 || g.water_id>0 || g.rhythm_id>0 || g.cable_id>0 || g.trace_id>0 || g.pack!=nil)
		paint(&g,demo,selection,&training,&challenge_menu,started_frame)
	}
}

sound_transition :: proc(before:Mode,g:^Game,skipped:bool=false) {
	if before!=.Rewinding && g.mode==.Rewinding && !g.skip_fx { ui_sound_start_rewind() }
	if before==.Rewinding && g.mode!=.Rewinding {
		ui_sound_stop()
		if g.mode==.Play && !skipped { ui_sound_ready() }
	}
}

// Hidden QA only: no input automation or desktop screenshot. Capture the
// game's own framebuffer only if --snap was explicitly requested.
smoke :: proc(snap:bool) {
	g: Game
	restart(&g)
	g.mode=.Menu
	paint(&g,false)
	paint(&g,false)
	if snap { rl.TakeScreenshot("rewind-menu.png") }
	restart(&g)
	verify_ui_font()
	verify_readability_pixels()
	verify_trip_postcard_pixels()
	verify_lien_khu_pixels()
	verify_rewind_framebuffer()
	verify_station_visuals()
	verify_perf_pixels()
	start:=rl.GetTime()
	touched:[ROOM_COUNT]bool
	shown_echo, shown_death:=false,false
	for i in 0..<380 {
		for _ in 0..<20 {
			if g.mode==.Rewinding { shown_death=true }
			replay_step(&g,navigator(&g))
		}
		paint(&g,true)
		if exit_hint(&g)!="" && g.mode==.Play { touched[g.stage]=true }
		if g.stage==0 && g.count>0 && g.mode==.Play { shown_echo=true }
		if snap && i==16 { rl.TakeScreenshot("rewind-game.png") }
		if snap && i==241 { rl.TakeScreenshot("rewind-last.png") }
	}
	elapsed:=rl.GetTime()-start
	assert(g.mode==.Won && shown_echo && shown_death)
	for hint in touched { assert(hint) }
	fmt.println("PASS: 5 rooms drawn with first echo cues and all 5 exit affordances,",380/elapsed,"average fps (hidden, target 60)")
}
