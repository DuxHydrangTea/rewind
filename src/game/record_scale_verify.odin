package game

import "core:fmt"
import "core:mem"
import rl "vendor:raylib"

// Native hidden viewer gate; deliberately not a dependency of headless --verify.
verify_replay_render_scale :: proc() {
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	// Run_App owns the active hidden window and logical target for all
	// graphical verification commands. Never reinitialize that GL context.
	assert(rl.IsWindowReady() && ui_target.id!=0)
	// Generic hidden goldens force 100%. This test specifically exercises
	// inherited manual Graphics as well as viewer-local overrides.
	override:=world_scale_override
	world_scale_override=0
	defer { world_scale_override=override }

	for family in Replay_Scale_Fixture {
		r:=new(Run_Recorder)
		g:=new(Game)
		s:=new(Pack_Session)
		defer free(g)
		defer free(s)
		defer free(r)
		defer run_close(r)
		vscale_fixture(family,r,g,s)
		t:=&r.tape
		idx:RT_Index
		defer rc_index_close(&idx)
		assert(rt_run(t,&idx) && t.valid)
		v:=new(RT_View)
		defer free(v)
		defer rt_view_close(v)
		v.paused=true
		event:=0
		for m in idx.marks {
			if family==.Campaign && m.death { event=m.frame; break }
			if e,ok:=m.event.(Cable_Event); family==.Cable && ok && e.kind==.Attach { event=m.frame; break }
			if e,ok:=m.event.(PK_Mixed_Event); ok {
				if family==.Mixed && e.family==.Water && Water_Event_Kind(e.kind)==.Valve { event=m.frame; break }
				if family==.Optical && e.family==.Optical && pk_opt_event(e).kind==.Sense { event=m.frame; break }
			}
		}
		assert(event>0)
		rt_seek(t,v,&idx,event)
		assert(v.frame==event && v.paused)
		fixed:=v.g

		pixel_reference:[2]u64
		for pending in ([2]bool{false,true}) {
			if pending {
				rt_request_seek(t,v,&idx,t.n)
				assert(rt_is_seeking(v) && v.frame==event)
			}
			for pct in ([3]u8{100,75,50}) {
				// First exercise inherited inline Graphics, then explicit
				// session-only override on the standalone drawing path.
				ui_settings_state.render_scale=pct
				v.world_scale=0 if !pending else pct
				if !pending {
					ui_frame_begin()
					rt_draw_scene(t,v,&idx,inline=true)
					ui_frame_end()
				} else { rt_draw_view(t,v,&idx) }
				assert(world_scale_actual()==pct && v.frame==event && v.paused)
				width,height:=world_scale_dimensions()
				assert(width==W*i32(pct)/100 && height==H*i32(pct)/100)
				assert(mem.compare(mem.ptr_to_bytes(&v.g),mem.ptr_to_bytes(&fixed))==0)
				assert(rt_is_seeking(v)==pending)
				fingerprint,n:=vscale_hud_pixels(pending,family!=.Campaign)
				assert(n>120)
				if pct==100 { pixel_reference[int(pending)]=fingerprint }
				else { assert(fingerprint==pixel_reference[int(pending)]) }
			}
		}
		rt_cancel_seek(v)
		assert(v.frame==event && !rt_is_seeking(v) && v.world_scale==50)
		assert(mem.compare(mem.ptr_to_bytes(&v.g),mem.ptr_to_bytes(&fixed))==0)
		fmt.printf("PASS replay world-scale %v: both viewer surfaces, real marker %d; 100/75/50 preserve exact native HUD/caption/alert pixels and committed pose\n",family,event)

		for cap in ([3]u8{30,60,120}) {
			ui_settings_state.quality.cap=cap
			perf_apply_cap()
			for pct in ([3]u8{50,75,100}) {
				ui_settings_state.render_scale=pct
				v.world_scale=pct
				rt_draw_view(t,v,&idx)
				assert(world_scale_actual()==pct)
				vscale_rerecord(t,cap)
			}
		}
		fmt.printf("PASS replay input equivalence %v: 9 scale×cap schedules reproduce header, input bytes and terminal %016x\n",family,t.verify)
	}
}

Replay_Scale_Fixture :: enum {Campaign,Cable,Mixed,Optical}
vscale_fixture :: proc(family:Replay_Scale_Fixture,r:^Run_Recorder,g:^Game,s:^Pack_Session) {
	g.rec=r
	switch family {
	case .Campaign: rn_clear_check(r,g,false)
	case .Cable: launch_cable(g,4); assert(cable_walkthrough(g,4))
	case .Mixed: assert(lien_khu_record_actual(g,r,s,3))
	case .Optical: echo_links_pack(&s.layout); assert(echo_links_record_actual(g,r,s,0))
	}
	assert(g.mode==.Review && r.tape.valid)
}

// The samples are real controls from the production recorder, not generated
// fake terminal states. Re-record with native step and normal, unskipped
// rewind ticks in present-sized groups while varying the renderer settings.
vscale_rerecord :: proc(source:^RT_Tape,cap:u8) {
	fresh:=new(Run_Recorder)
	g:=new(Game)
	s:=new(Pack_Session)
	defer free(s)
	defer free(g)
	defer free(fresh)
	defer run_close(fresh)
	g^={rec=fresh,time=source.start,difficulty=Difficulty(source.mode)}
	if source.pack!=nil {
		s.layout=source.pack.layout^
		for i in 0..<source.pack.index { s.cleared[i]=true }
		assert(pack_launch_room(g,s,source.pack.index,false))
	} else if source.cable_id>0 { launch_cable(g,int(source.cable_id)) }
	else { load_room(g,int(source.stage)) }
	taken:=0
	steps:=120/int(cap)
	for _ in 0..<RT_LIMIT+1500 {
		for _ in 0..<steps {
			if g.mode==.Rewinding { step(g,{}); continue }
			if g.mode!=.Play || taken==source.n { break }
			step(g,rec_decode(source.data[taken]))
			taken+=1
		}
		if taken==source.n || g.mode==.Over || g.mode==.Review { break }
	}
	proof:=&fresh.tape
	assert(g.mode==.Review && proof.valid && taken==source.n && proof.n==source.n && proof.verify==source.verify)
	assert(mem.compare(proof.data[:proof.n],source.data[:source.n])==0)
	if source.pack!=nil { assert(pk_header(proof)==pk_header(source)) }
	else { assert(rt_header(proof)==rt_header(source)) }
}

// Hash opaque HUD ink positions, not pixels showing through translucent
// cards. This catches accidentally upscaling the actual native labels or
// marker strokes while allowing an intentionally softer backdrop.
vscale_hud_pixels :: proc(pending,with_caption:bool) -> (result:u64,n:int) {
	pic:=rl.LoadImageFromTexture(ui_target.texture)
	defer rl.UnloadImage(pic)
	assert(pic.width==W && pic.height==H)
	rl.ImageFlipVertical(&pic)
	result=0xcbf29ce484222325
	rects:=[5][4]int{{24,18,925,81},{210,663,860,52},{345,130,590,16},{345,158,590,16},{340,119,600,19}}
	for r,i in rects {
		if (i==2 || i==3) && (pending || !with_caption) { continue }
		if i==4 && !pending { continue }
		for y in r[1]..<r[1]+r[3] {
			for x in r[0]..<r[0]+r[2] {
				c:=rl.GetImageColor(pic,i32(x),i32(y))
				if c!=LIGHT && c!=TEAL && c!=GOLD && c!=HOT && c!=rt_mixed_color(.Water) { continue }
				ink:=u64(c.r)<<24 | u64(c.g)<<16 | u64(c.b)<<8 | u64(c.a)
				result=(result~(u64(y*W+x)~ink))*0x100000001b3
				n+=1
			}
		}
	}
	return
}
