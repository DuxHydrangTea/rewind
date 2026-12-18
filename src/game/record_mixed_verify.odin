package game

import "core:fmt"
import "core:os"

// This tests the order-sensitive trace used both live and in verification;
// equal ticks, event multisets and terminal device state are not enough.
verify_pk_mixed_trace :: proc() {
	a,b:PK_Mixed_Trace
	pick:=PK_Mixed_Event{family=.Arbitration,kind=2,index=1,value=0x12,tick=184}
	valve:=PK_Mixed_Event{family=.Water,kind=0,index=1,value=1,tick=184}
	pk_mixed_append(&a,pick)
	pk_mixed_append(&a,valve)
	pk_mixed_append(&b,valve)
	pk_mixed_append(&b,pick)
	assert(a.total==2 && a.digest!=b.digest)
	assert(pk_mixed_at(&a,0)==pick && pk_mixed_at(&a,1)==valve)
	for i in 0..<PK_MIXED_CAP+17 {
		pk_mixed_append(&a,{family=.Cable,kind=0,index=0,value=i32(i),tick=i32(260+i)})
	}
	assert(a.total==PK_MIXED_CAP+19)
	assert(pk_mixed_at(&a,0).tick==277 && pk_mixed_at(&a,PK_MIXED_CAP-1).tick==260+PK_MIXED_CAP+16)
	fmt.printf("PASS mixed trace: same-tick order committed, maintains newest %d chronological events\n",PK_MIXED_CAP)
}

verify_lien_khu_recorder :: proc() {
	settings,loaded:=ui_settings_state,ui_settings_loaded
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	defer { ui_settings_state,ui_settings_loaded=settings,loaded }
	verify_pk_mixed_trace()
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	s:=new(Pack_Session)
	defer free(s)
	assert(lien_khu_record_actual(g,r,s,3))
	t:=&r.tape
	assert(pk_mixed_room(&s.layout,3) && g.mixed.enabled && t.version==pk_mixed_engine())
	assert(t.version!=pk_engine() && !pk_version_for(&s.layout,3,pk_engine()))
	idx:RT_Index
	defer rc_index_close(&idx)
	job:=new(RT_Validation)
	defer free(job)
	rt_verify_begin(t,job,&idx)
	// Use normal snapshot creation, with a shorter interval for this
	// fixture so subsequent seeks actually start from intermediate states.
	job.stride=max(1,(t.n+3)/4)
	assert(rt_verify_batch(t,job,&idx,RT_LIMIT)==.Good && len(idx.snapshots)>1)
	final:=&job.g
	assert(g.pack_events==final.pack_events && final.mixed==g.mixed && !final.pack.allow_saves)
	seen_valve,seen_brake,seen_grip,seen_release:=false,false,false,false
	previous,targets:=0,0
	fwd:=new(Game)
	defer free(fwd)
	rt_start_room(t,fwd)
	view:=new(RT_View)
	defer free(view)
	defer rt_view_close(view)
	for m in idx.marks {
		e,tagged:=m.event.(PK_Mixed_Event)
		if !tagged { continue }
		assert(m.frame==int(e.tick) && m.frame>=previous && m.frame<=t.n)
		seen_valve |= e.family==.Water && Water_Event_Kind(e.kind)==.Valve
		seen_brake |= e.family==.Rhythm && Rhythm_Event_Kind(e.kind)==.Brake_On
		seen_grip |= e.family==.Cable && Cable_Event_Kind(e.kind)==.Attach
		seen_release |= e.family==.Cable && Cable_Event_Kind(e.kind)==.Release
		if m.frame==previous { continue }
		assert(rt_event_target(&idx,previous,1)>previous)
		for i in previous..<m.frame { assert(rt_replay_word(t,fwd,i)) }
		rt_seek(t,view,&idx,m.frame)
		v:=&view.g
		assert(view.frame==m.frame && v.hero==fwd.hero && v.ticks==fwd.ticks &&
			v.water.open==fwd.water.open && v.water.depth==fwd.water.depth && v.water.target==fwd.water.target &&
			v.rhythm.clock==fwd.rhythm.clock && v.rhythm.braked==fwd.rhythm.braked &&
			v.cable.trip==fwd.cable.trip && v.mixed==fwd.mixed && v.pack_events==fwd.pack_events)
		previous=m.frame
		targets+=1
	}
	assert(seen_valve && seen_brake && seen_grip && seen_release && targets>=4)
	assert(rt_event_target(&idx,previous,-1)>=0)
	fmt.printf("PASS Liên Khu #24/#25: %d actual mixed events, %d exact native seeks including water valve, held brake and cable attach/release\n",
		g.pack_events.total,targets)

	// Same Room4 native words, but claim a changed same-tick event order
	// or a different candidate mask. Recompute a valid RPR1 checksum.
	q:=g.pack_events
	assert(q.total>=2 && q.total<=PK_MIXED_CAP)
	at:=-1
	for i in 0..<q.total-1 {
		a,b:=pk_mixed_at(&q,i),pk_mixed_at(&q,i+1)
		if a.family==.Arbitration && b.family!=.Arbitration && a.tick==b.tick { at=i; break }
	}
	assert(at>=0)
	dir,e:=os.mkdir_temp("","rewind-mixed-verification-*",context.allocator)
	assert(e==nil)
	defer { os.remove(dir); delete(dir) }
	genuine:=fmt.tprintf("%s/proof.rewind",dir)
	defer os.remove(genuine)
	assert(pk_write_replay(t,genuine))
	assert(!pk_write_replay(t,genuine))
	disk:=new(RT_Tape)
	defer free(disk)
	defer { delete(disk.data) }
	ctx:=PK_Tape_Context{layout=&s.layout}
	defer pk_context_close(&ctx)
	assert(pk_load(genuine,disk,&ctx)=="" && rt_replay_verify(disk))
	for fault in 0..<2 {
		forged:PK_Mixed_Trace
		for j in 0..<q.total {
			i:=j
			if fault==0 && j==at { i=at+1 }
			if fault==0 && j==at+1 { i=at }
			x:=pk_mixed_at(&q,i)
			if fault==1 && j==at { x.value~=i32(1)<<uint(Mixed_Kind.Workshop_Switch) }
			pk_mixed_append(&forged,x)
		}
		assert(forged.total==q.total && forged.digest!=q.digest)
		ghost:=t^
		g.pack_events=forged
		ghost.verify=rt_state_hash(g)
		g.pack_events=q
		assert(ghost.verify!=t.verify)
		path:=fmt.tprintf("%s/forged%d.rewind",dir,fault)
		defer os.remove(path)
		assert(pk_write_replay(&ghost,path))
		assert(pk_load(path,disk,&ctx)=="" && !rt_replay_verify(disk))
	}
	changed:=s.layout
	changed.rooms[3].board.mix=false
	assert(pack_seal(&changed) && changed.identity!=s.layout.identity)
	bad:=PK_Tape_Context{layout=&changed}
	defer pk_context_close(&bad)
	assert(pk_load(genuine,disk,&bad)!="")
	ordinary:Pack_Layout
	sample_pack(&ordinary)
	assert(pk_engine_for(&ordinary,0)==pk_engine())
	bad.layout=&ordinary
	assert(pk_load(genuine,disk,&bad)!="")
	fmt.printf("PASS Liên Khu #26/#27: exact mixed layout and engine, no save writes, same-tick reordering/priority forgery refused / %016x\n",t.verify)
}
