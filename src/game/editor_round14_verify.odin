package game

import "core:bytes"
import "core:fmt"
import "core:os"
import "core:strings"

editor_round14_play :: proc(r:^Editor_Room,cable:bool) -> (proof:Editor_Proof) {
	g:=new(Game)
	defer free(g)
	g.practice,g.editor_room=true,1
	assert(editor_room_load(g,r) && g.mixed.enabled)
	proof.checksum=editor_checksum(r)
	wait_for_landing:=false
	started,ended,valve,switch_on,seen_wind,phase_open,phase_closed:=false,false,false,false,false,false,false
	for g.mode==.Play && proof.len<1400 {
		c:=Controls{axis=1}
		if cable {
			cable_station_target:=mixed_pick(g)
			if !valve && cable_station_target.kind==.Water_Valve { c.action=true }
			if valve && !switch_on && cable_station_target.kind==.Cable_Switch { c.action=true }
			if valve && switch_on && !started && cable_station_target.kind==.Cable_Attach { c.action=true }
			if cable_rider(g) {
				c.axis=0
				if g.cable.trip.progress>=g.cable.layout.rails[0].ticks-5 {
					c.jump,c.held=true,true
					wait_for_landing=true
				}
			} else if wait_for_landing && g.hero.vy<0 { c.held=true }
		} else {
			c.jump=g.hero.ground>=0 && !seen_wind && device_wind(g,g.hero.body).x>0
			c.held=c.jump || g.hero.vy<0
			seen_wind=seen_wind || device_wind(g,g.hero.body).x>0
			phase_closed=phase_closed || g.rhythm.shutter_live[0]
			phase_open=phase_open || !g.rhythm.shutter_live[0]
		}
		proof.tape[proof.len]=editor_encode(c)
		proof.len+=1
		t:=g.mixed.count
		step(g,c)
		if g.mixed.count>t {
			kind:=g.mixed.last.kind
			valve=valve || kind==.Water_Valve
			switch_on=switch_on || kind==.Cable_Switch
			started=started || kind==.Cable_Attach && g.cable.trip.alternate
		}
	}
	for i in 1..=g.cable.event_seq {
		if e,ok:=cable_event(g,i); ok && e.kind==.Release { ended=true }
	}
	if !g.finished_run || (cable && !(started && ended && valve && switch_on)) {
		fmt.printf("R14 template diagnostic: mode=%v body=%v ticks=%v valve=%v select=%v cable=%v release=%v\n",
			g.mode,g.hero.body,g.ticks,valve,switch_on,started,ended)
	}
	assert(g.finished_run && g.serial==0)
	assert((started && ended && valve && switch_on) if cable else (seen_wind && phase_open && phase_closed))
	assert(editor_replay(r,proof.tape[:proof.len],proof.checksum))
	return
}

editor_verify_round14 :: proc() {
	prior:=editor_verifying
	editor_verifying=true
	defer editor_verifying=prior
	basin:=editor_mixed_template(.Basin_Cable)
	wind:=editor_mixed_template(.Wind_Shutter)
	b,w:=editor_check(&basin),editor_check(&wind)
	assert(b.problem=="" && !b.mixed_action_warning && b.water.basin_count==1 && b.water.valves[0].basin==0 &&
		b.cable.group_count==1 && b.cable.rails[0].group==0 && b.cable.switches[0].group==0)
	assert(w.problem=="" && w.devices.wind_count==1 && w.rhythm.shutter_count==1 && w.rhythm.groups[0].period==240)
	bad:=basin
	bad.valves[0]=bad.valves[2]
	bad.valves[2]={}
	assert(editor_check(&bad).problem!="")
	bad=basin
	bad.cable_rails[0].group=1
	assert(editor_check(&bad).problem!="")
	p,q:=editor_round14_play(&basin,true),editor_round14_play(&wind,false)
	fmt.println("PASS L14 #18–19: Basin/Cable and Wind/Shutter templates solve by native valve, branch, dismount, wind and shutter timing")

	compete:=basin
	at:=int(compete.cable_rails[0].start)-1
	compete.valves[2].cell=u8(at+1)
	warning:=editor_check(&compete)
	assert(warning.problem=="" && warning.mixed_action_warning && warning.marked[at])
	g:=new(Game)
	defer free(g)
	g.practice,g.editor_room=true,1
	assert(editor_room_load(g,&compete))
	g.hero.body=editor_actor_box(at)
	g.hero.ground=0
	choice:=mixed_pick(g)
	assert(choice.kind==.Water_Valve && choice.mask&(u16(1)<<uint(Mixed_Kind.Cable_Attach))!=0)
	step(g,{action=true})
	assert(g.water.open[0] && !cable_rider(g) && g.mixed.count==1 && g.mixed.last.kind==.Water_Valve)
	risky:=wind
	risky.checkpoint=ED_COLS*8+9
	assert(editor_tide_paint(&risky,0,risky.checkpoint,risky.checkpoint,0x05))
	assert(editor_tide_valve(&risky,0,risky.checkpoint-3,2))
	warning=editor_check(&risky)
	assert(warning.problem=="" && warning.mixed_restart_warning && warning.marked[risky.checkpoint])
	risky.cells[risky.checkpoint]=.Solid
	assert(editor_check(&risky).problem!="")
	fmt.println("PASS L14 #20–21: geometrically competing E targets are advisory; one valve wins, and flood/phase checkpoint also remains advisory")

	wire:=editor_serialize(&basin,p.tape[:p.len])
	defer delete(wire)
	out:Editor_Room
	got:Editor_Proof
	assert(wire!=nil && strings.contains(string(wire),`"version":8`) && strings.contains(string(wire),`"mix":true`))
	assert(editor_deserialize(wire,&out,&got,true) && out==basin && got==p)
	for pattern in ([4][2]string{
		{`"version":8`,`"version":7`},
		{`"mix":true`,`"mix":false`},
		{`"mix":true`,`"mix":1`},
		{`"mix":true`,`"mix":true,"mix":true`},
	}) {
		fake,allocated:=strings.replace_all(string(wire),pattern[0],pattern[1])
		defer if allocated { delete(fake) }
		assert(allocated && !editor_deserialize(transmute([]u8)fake,&out,&got,true))
	}
	legacy:=basin
	legacy.mix=false
	plain:=editor_serialize(&legacy,nil)
	defer delete(plain)
	assert(strings.contains(string(plain),`"version":8`) && !strings.contains(string(plain),`"mix"`))
	assert(editor_deserialize(plain,&out,&got,true) && out==legacy)
	again:=editor_serialize(&out,nil)
	defer delete(again)
	assert(bytes.equal(plain,again))
	m:=editor_default_metadata()
	none:Editor_Proof
	assert(editor_portable_identity(&legacy,&m,&none).layout!=editor_portable_identity(&basin,&m,&none).layout)
	changed:=basin
	changed.cable_rails[0].ticks+=9
	assert(!editor_replay(&changed,p.tape[:p.len],p.checksum))
	set:Pack_Layout
	assert(pack_name_set(&set.name,&set.name_len,"Liên Khu Workshop"))
	set.count=2
	for board,i in ([2]Editor_Room{changed,wind}) {
		row:=&set.rooms[i]
		row.board,row.meta=board,m
		assert(pack_name_set(&row.name,&row.name_len,"Basin + Cable" if i==0 else "Wind + Shutter"))
	}
	proofs:Editor_Pack_Proofs
	proofs[0],proofs[1]=p,q
	check:=new(Editor_Pack_Check)
	defer free(check)
	assert(editor_pack_check_begin(check,&set,&proofs,false))
	for check.running { editor_pack_check_step(check) }
	assert(check.ok && check.omitted==1 && check.verified==1 && proofs[0].len==0 && proofs[1]==q)
	next:=editor_round14_play(&changed,true)
	assert(next.checksum!=p.checksum && next!=p)
	proofs[0]=next
	raw:=editor_pack_export_bytes(&set,&proofs)
	defer delete(raw)
	assert(raw!=nil && editor_pack_open_layout(raw,&set))
	if dir,defined:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); defined && dir!="" {
		defer delete(dir)
		editor_round14_portable(dir,&changed,&next,&m,&set,&proofs,raw)
	}
	fmt.println("PASS L14 #22–23: strict mixed V8, unchanged legacy bytes, separate no-clobber Room/Pack, and only the edited receipt retired/reproved")
}

editor_round14_portable :: proc(dir:string,room:^Editor_Room,p:^Editor_Proof,m:^Editor_Metadata,l:^Pack_Layout,proofs:^Editor_Pack_Proofs,container:[]u8) {
	a,z:=fmt.aprintf("%s/l14-source",dir),fmt.aprintf("%s/l14-destination",dir)
	defer delete(a); defer delete(z)
	assert(os.mkdir_all(a)==nil && os.mkdir_all(z)==nil)
	source,target:=editor_catalog_path(a),editor_catalog_path(z)
	defer delete(source); defer delete(target)
	assert(editor_named_save(source,"Basin Cable",room,p.tape[:p.len],true,m))
	occupant:=editor_template()
	assert(editor_named_save(target,"Basin Cable",&occupant,nil,true))
	opt:=Editor_Transfer_Options{count=1,include_replay=true}
	editor_name_set(&opt.names[0],"Basin Cable")
	plan:Editor_Transfer_Plan
	assert(editor_transfer_prepare(a,z,&opt,&plan))
	assert(plan.count==1 && plan.entries[0].renamed && plan.entries[0].receipt==.Portal)
	stats:Editor_Transfer_Stats
	assert(editor_transfer_apply(a,z,&opt,plan.token,&stats) && stats.copied==1 && stats.renamed==1)
	original,cloned:=editor_named_path(source,"Basin Cable"),editor_named_path(target,editor_name_text(&plan.entries[0].target))
	defer delete(original); defer delete(cloned)
	src,dst:=editor_read_bytes(original),editor_read_bytes(cloned)
	defer delete(src); defer delete(dst)
	assert(src!=nil && bytes.equal(src,dst))
	occupied:=editor_named_path(target,"Basin Cable")
	defer delete(occupied)
	r:Editor_Room
	preserved:Editor_Proof
	assert(editor_read_file(occupied,&r,&preserved,true) && r==occupant && preserved.len==0)
	share,local:=editor_pack_dir(z,true),editor_pack_dir(z,false)
	defer delete(share); defer delete(local)
	assert(editor_pack_save(share,"Lien Khu",l,proofs))
	assert(editor_pack_save(local,"Lien Khu copy",l,proofs))
	assert(!editor_pack_save(local,"Lien Khu copy",l,proofs))
	file:=editor_pack_path(local,"Lien Khu copy")
	defer delete(file)
	full,err:=os.read_entire_file(file,context.allocator)
	defer delete(full)
	assert(err==nil && bytes.equal(full,container))
}
