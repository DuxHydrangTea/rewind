package game

import "core:bytes"
import "core:fmt"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

editor_trace_fixture_room :: proc() -> Editor_Room {
	r:=editor_default()
	row:=ED_COLS*8
	r.cells[row+6]=.Thorns
	assert(editor_trace_zone_put(&r,2,row+6,row+7,96))
	r.trace_channels[2].button=u8(row+4+1)
	r.trace_channels[2].sensor=u8(row+5+1)
	r.trace_channels[2].gate=u8(row+12+1)
	return r
}

editor_trace_active_tick :: proc(g:^Game,p:^Editor_Proof,c:Controls) {
	assert(g.mode==.Play && p.len<ED_PROOF_CAP)
	p.tape[p.len]=editor_encode(c)
	p.len+=1
	step(g,c)
	if g.mode==.Rewinding { finish_rewind(g) }
}

editor_trace_play_room :: proc(r:^Editor_Room,id:int,open_gate:bool,live:^Game=nil) -> (p:Editor_Proof) {
	g:=live if live!=nil else new(Game)
	defer if live==nil { free(g) }
	if live==nil {
		g.practice,g.editor_room=true,1
		assert(editor_room_load(g,r))
	}
	assert(g.trace_id==0 && g.trace.layout.zones[0].channel==id && g.trace.layout.zone_ticks[0]==int(r.trace_channels[id].zone.record_ticks))
	p.checksum=editor_checksum(r)
	s:=&g.trace
	sensor:=s.layout.sensors[0].box
	saw_player:=false
	for _ in 0..<45 { editor_trace_active_tick(g,&p,{}) }
	for _ in 0..<360 {
		saw_player=saw_player || overlap(sensor,g.hero.body)
		editor_trace_active_tick(g,&p,{axis=1})
		assert(!s.open[0] && s.sensor_hits[0]==0)
		if g.serial==1 { break }
	}
	assert(saw_player && g.serial==1 && g.count==1 && s.tracks[id].state==.Ready)
	assert(s.tracks[id].count==s.layout.zone_ticks[0] && s.tracks[id].count<=240)
	assert(overlap(sensor,g.bodies[0].box))
	// A live solid echo overlaps this sensor for every waiting tick. It
	// still cannot change a trace-only gate.
	for _ in 0..<10 {
		editor_trace_active_tick(g,&p,{})
		assert(s.tracks[id].state==.Ready && !s.open[0] && s.sensor_hits[0]==0)
	}
	for _ in 0..<120 {
		if trace_button_near(g,g.hero.body,true)>=0 { break }
		editor_trace_active_tick(g,&p,{axis=1})
	}
	assert(trace_button_near(g,g.hero.body,true)==0)
	assert(!overlap(sensor,g.hero.body))
	editor_trace_active_tick(g,&p,{action=true})
	assert(s.tracks[id].state==.Playing)
	for _ in 0..<260 {
		assert(!overlap(sensor,g.hero.body))
		if s.open[0] { break }
		editor_trace_active_tick(g,&p,{})
	}
	assert(s.open[0] && s.sensor_hits[0]==1 && g.count==1)
	if !open_gate {
		assert(s.until[0]>g.ticks)
		for _ in 0..<500 {
			if !s.open[0] { break }
			editor_trace_active_tick(g,&p,{})
		}
		assert(!s.open[0] && g.hero.body.x<s.layout.gates[0].box.x && s.sensor_hits[0]==1)
		return
	}
	jump:=-80
	for i:=0; i<850 && g.mode==.Play; i+=1 {
		takeoff:=jump<0 && g.hero.body.x+PW/2>=304
		if takeoff { jump=i }
		editor_trace_active_tick(g,&p,{axis=1,jump=takeoff,held=i-jump<44})
		if g.serial>1 { break }
	}
	if !g.finished_run {
		fmt.printf("R16 trace workshop diagnostic body=%v mode=%v deaths=%v ticks=%v jump=%v ground=%v gate=%v\n",
			g.hero.body,g.mode,g.serial,g.ticks,jump,g.hero.ground,s.open[0])
	}
	assert(g.finished_run && g.serial==1 && jump>=0 && !overlap(g.hero.body,s.layout.gates[0].box))
	assert(editor_replay(r,p.tape[:p.len],p.checksum))
	return
}

editor_verify_round16 :: proc() {
	prior:=editor_verifying
	editor_verifying=true
	defer editor_verifying=prior
	r:=editor_trace_fixture_room()
	check:=editor_check(&r)
	assert(check.problem=="" && check.trace_note==.None && check.trace.zone_count==1 &&
		check.trace.buttons[0].channel==2 && check.trace.sensors[0].channel==2 && check.trace.gates[0].channel==2 &&
		check.trace.gates[0].latch && check.trace.zone_ticks[0]==96)
	m:=editor_default_metadata()
	unlinked:=r
	unlinked.trace_channels[2].sensor=0
	blocked:=editor_check(&unlinked)
	assert(blocked.problem!="" && blocked.trace_note==.Unlinked)
	draft_bytes:=editor_draft_encode(&unlinked,&m)
	defer delete(draft_bytes)
	reopen:Editor_Draft_Snapshot
	assert(draft_bytes!=nil && editor_draft_decode(draft_bytes,&reopen) && reopen.room==unlinked && reopen.room_version==9)
	invalid:=r
	invalid.mix=true
	assert(editor_serialize(&invalid,nil)==nil && editor_check(&invalid).trace_note==.No_Mix)
	risk:=r
	row:=ED_COLS*8
	risk.trace_channels[2].sensor=u8(row+16+1)
	risk.trace_channels[2].zone.record_ticks=24
	blocked=editor_check(&risk)
	assert(blocked.problem=="" && blocked.trace_note==.Window && blocked.marked[row+16])
	risk=r
	assert(editor_beat_put(&risk,.Shutter,row+4,0,false,240,0))
	blocked=editor_check(&risk)
	assert(blocked.problem=="" && blocked.trace_note==.Phase && blocked.marked[row+4])
	risk=r
	risk.trace_channels[2].sensor=u8(row+8+1)
	risk.cells[row+3],risk.cells[row+5]=.Solid,.Solid
	for x in 3..=5 { risk.cells[row-ED_COLS+x]=.Solid }
	blocked=editor_check(&risk)
	assert(blocked.problem=="" && blocked.trace_note==.Route && blocked.marked[row+4])
	fmt.println("PASS R16 #18–21 structural: bounded authored zone/duration, exact sparse channel, timer or latch, partial draft, honest boxed/short/shutter advisories")

	p:=editor_trace_play_room(&r,2,true)
	timed:=r
	timed.trace_channels[2].gate_ticks=30
	assert(!editor_check(&timed).trace.gates[0].latch && editor_check(&timed).trace.gates[0].ticks==30)
	_=editor_trace_play_room(&timed,2,false)
	fmt.println("PASS R16 #20 native: real trace opens latch or finite gate; player and solid overlap never trigger that sensor")

	wire:=editor_serialize(&r,p.tape[:p.len])
	defer delete(wire)
	assert(wire!=nil && strings.contains(string(wire),`"version":9`))
	room:Editor_Room
	got:Editor_Proof
	assert(editor_deserialize(wire,&room,&got,true) && room==r && got==p)
	for pair in ([5][2]string{
		{`"version":9`,`"version":8`},
		{`"trace_channels":`,`"mix":true,"trace_channels":`},
		{`"trace_channels":`,`"trace_channels":[],"trace_channels":`},
		{`"trace_channels":`,`"unlisted_channels":`},
		{`"trace_channels":[`,`"trace_channels":[999,`},
	}) {
		fake,allocated:=strings.replace_all(string(wire),pair[0],pair[1])
		defer if allocated { delete(fake) }
		assert(allocated && !editor_deserialize(transmute([]u8)fake,&room,&got,true))
	}
	pack:Pack_Layout
	pack.count=1
	assert(pack_name_set(&pack.name,&pack.name_len,"Trace stays separate"))
	assert(pack_name_set(&pack.rooms[0].name,&pack.rooms[0].name_len,"Trace sample"))
	pack.rooms[0].board,pack.rooms[0].meta=r,m
	assert(!editor_pack_unique(&pack) && !pack_seal(&pack))

	tuned:=r
	tuned.trace_channels[2].zone.record_ticks+=13
	moved:=tuned
	moved.trace_channels[3],moved.trace_channels[2]=moved.trace_channels[2],{}
	assert(!editor_replay(&tuned,p.tape[:p.len],p.checksum) &&
		!editor_replay(&moved,p.tape[:p.len],p.checksum) && !editor_replay(&timed,p.tape[:p.len],p.checksum))
	q:=editor_trace_play_room(&moved,3,true)
	none:Editor_Proof
	assert(editor_portable_identity(&moved,&m,&none).layout!=editor_portable_identity(&r,&m,&none).layout)
	assert(q.checksum!=p.checksum && editor_replay(&r,p.tape[:p.len],p.checksum))
	if dir,set:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); set && dir!="" {
		defer delete(dir)
		editor_round16_transfer(dir,&r,wire,&p)
	}
	fmt.printf("PASS R16 #22–23: strict V9 single-room export/import, Pack/mixed denied, and new channel/record ticks require a real new proof (%d → %d inputs)\n",p.len,q.len)
}
editor_round16_transfer :: proc(dir:string,src_room:^Editor_Room,source_bytes:[]u8,proof:^Editor_Proof) {
	from,to:=fmt.aprintf("%s/l16-old",dir),fmt.aprintf("%s/l16-new",dir)
	defer delete(from); defer delete(to)
	assert(os.mkdir_all(from)==nil && os.mkdir_all(to)==nil)
	source,target:=editor_catalog_path(from),editor_catalog_path(to)
	defer delete(source); defer delete(target)
	assert(editor_named_save(source,"Trace natural",src_room,proof.tape[:proof.len],true))
	opt:=Editor_Transfer_Options{count=1,include_replay=true}
	editor_name_set(&opt.names[0],"Trace natural")
	plan:Editor_Transfer_Plan
	assert(editor_transfer_prepare(from,to,&opt,&plan))
	assert(plan.count==1 && plan.entries[0].receipt==.Portal && plan.entries[0].source_version==9)
	stats:Editor_Transfer_Stats
	assert(editor_transfer_apply(from,to,&opt,plan.token,&stats) && stats.copied==1)
	remap:=editor_named_path(target,"Trace natural")
	defer delete(remap)
	raw:=editor_read_bytes(remap)
	defer delete(raw)
	assert(raw!=nil && bytes.equal(source_bytes,raw))
}

when ODIN_OS==.Linux {
	editor_trace_verify_click :: proc(g:^Game,keys:Editor_R15_Input,cell:int) {
		editor_r15_cursor(keys,cell)
		editor_r15_press(g,keys,true)
		editor_r15_press(g,keys,false)
	}
}
editor_verify_trace_hidden :: proc() {
	when ODIN_OS==.Linux {
		g:Game
		restart(&g)
		g.mode=.Menu
		editor_legacy_pending=false
		editor_r15_resize(&g,960,540)
		keys:=editor_r15_keys()
		editor_r15_key(&g,keys,.F2)
		row:=ED_COLS*8
		editor_r15_key(&g,keys,.TWO)
		editor_trace_verify_click(&g,keys,row+6)
		keys.key(keys.win,i32(rl.KeyboardKey.LEFT_CONTROL),0,1,0)
		editor_r15_key(&g,keys,.L)
		keys.key(keys.win,i32(rl.KeyboardKey.LEFT_CONTROL),0,0,0)
		paint(&g,false)
		assert(editor_trace_mode)
		editor_r15_key(&g,keys,.PERIOD)
		editor_r15_key(&g,keys,.PERIOD)
		assert(editor_trace_id==2)
		for _ in 0..<20 { editor_r15_key(&g,keys,.LEFT_BRACKET) }
		assert(editor_trace_record_ticks==24)
		for _ in 0..<6 { editor_r15_key(&g,keys,.RIGHT_BRACKET) }
		assert(editor_trace_record_ticks==96)
		editor_r15_cursor(keys,row+6)
		editor_r15_press(&g,keys,true)
		editor_r15_cursor(keys,row+7)
		assert(editor_menu(&g))
		paint(&g,false)
		editor_r15_press(&g,keys,false)
		assert(editor_validation.trace_note==.Unlinked)
		editor_r15_key(&g,keys,.J)
		editor_trace_verify_click(&g,keys,row+4)
		editor_r15_key(&g,keys,.J)
		editor_trace_verify_click(&g,keys,row+5)
		editor_r15_key(&g,keys,.J)
		editor_trace_verify_click(&g,keys,row+12)
		assert(editor_draft.trace_channels[2].gate_ticks==180)
		editor_r15_key(&g,keys,.F)
		assert(editor_draft==editor_trace_fixture_room() && editor_validation.problem=="")
		editor_r15_key(&g,keys,.Z)
		assert(editor_draft.trace_channels[2].gate_ticks==180)
		keys.key(keys.win,i32(rl.KeyboardKey.LEFT_CONTROL),0,1,0)
		editor_r15_key(&g,keys,.Y)
		keys.key(keys.win,i32(rl.KeyboardKey.LEFT_CONTROL),0,0,0)
		paint(&g,false)
		assert(editor_draft==editor_trace_fixture_room())
		editor_r15_key(&g,keys,.T)
		assert(!editor_open && g.editor_room==1 && g.trace.layout.zone_ticks[0]==96 && g.trace.layout.gates[0].latch)
		p:=editor_trace_play_room(&editor_draft,2,true,&g)
		editor_job_flush()
		assert(editor_has_proof() && editor_certificate==p)
		fmt.printf("PASS R16 graphical Workshop: actual hidden F2, Ctrl+L, J/[]/F, 960 mouse authoring, T and accepted clear with %d exact words\n",p.len)
	} else {
		fmt.println("Workshop Trace input fixture is available on Linux/GLFW.")
	}
}
