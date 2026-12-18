package game

import "core:bytes"
import "core:fmt"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

editor_round17_play :: proc(r:^Editor_Room,rail:bool,live:^Game=nil) -> (p:Editor_Proof) {
	g:=live if live!=nil else new(Game)
	defer if live==nil { free(g) }
	if live==nil {
		g.editor_room,g.practice=1,true
		assert(editor_room_load(g,r))
	}
	assert(g.editor_room==1 && g.mixed.enabled && g.mode==.Play && g.trace.layout.zone_count==1)
	p.checksum=editor_checksum(r)
	t:=&g.trace
	if rail {
		c:=g.cable.layout.rails[0]
		k:=t.layout.gates[0].box
		assert(c.start.x<k.x && c.primary.x>k.x+k.width && c.start.y>=k.y && c.start.y+PH<=k.y+k.height)
	}
	for _ in 0..<40 { editor_trace_active_tick(g,&p,{}) }
	for _ in 0..<300 {
		editor_trace_active_tick(g,&p,{axis=1})
		assert(!t.open[0] && t.sensor_hits[0]==0)
		if g.serial==1 { break }
	}
	assert(g.serial==1 && g.count==1 && t.tracks[2].state==.Ready)
	for _ in 0..<145 {
		if mixed_pick(g).kind==.Trace_Console { break }
		editor_trace_active_tick(g,&p,{axis=1})
	}
	assert(mixed_pick(g).kind==.Trace_Console)
	editor_trace_active_tick(g,&p,{action=true})
	assert(g.mixed.last.kind==.Trace_Console && t.tracks[2].state==.Playing)
	for _ in 0..<260 {
		if t.open[0] { break }
		editor_trace_active_tick(g,&p,{})
	}
	assert(t.open[0] && t.sensor_hits[0]==1 && t.latched[0])
	mounted,released,valve,wet:=false,false,false,false
	jump:=-90
	for n:=0; g.mode==.Play && n<1000; n+=1 {
		x:=g.hero.body.x+PW/2
		generic_jump:=jump<0 && x>=304
		if generic_jump { jump=n }
		c:=Controls{axis=1,jump=generic_jump,held=n-jump<44}
		target:=mixed_pick(g)
		if rail && !mounted && target.kind==.Cable_Attach { c.action=true }
		if rail && cable_rider(g) {
			c.axis=0
			if g.cable.trip.progress>=g.cable.layout.rails[0].ticks-5 {
				c.jump,c.held=true,true
				released=true
			}
		} else if !rail && !valve && target.kind==.Water_Valve { c.action=true }
		editor_trace_active_tick(g,&p,c)
		mounted=mounted || cable_rider(g)
		valve=valve || g.water.open[0]
		wet=wet || water_foot_basin(g,g.hero.body)>=0
		if g.serial>1 { break }
	}
	if !g.finished_run || !(mounted && released) && rail || !(valve && wet) && !rail {
		fmt.printf("R17 Workshop diagnostic rail=%v body=%v deaths=%v gate=%v mount=%v release=%v valve=%v wet=%v ticks=%v\n",
			rail,g.hero.body,g.serial,t.open[0],mounted,released,valve,wet,g.ticks)
	}
	assert(g.finished_run && g.serial==1 && jump>=0)
	assert(mounted && released if rail else valve && wet)
	assert(editor_replay(r,p.tape[:p.len],p.checksum))
	return
}

editor_round17_overlap :: proc(blueprint:^Editor_Room) {
	for same in ([2]bool{false,true}) {
		r:=blueprint^
		btn:=r.trace_channels[2].button
		r.valves[1].cell=btn if same else btn+1
		report:=editor_check(&r)
		assert(report.problem=="" && report.mixed_action_warning && report.mixed_trace_action_warning && report.marked[int(btn)-1])
		g:=new(Game)
		defer free(g)
		g.editor_room,g.practice=1,true
		assert(editor_room_load(g,&r))
		for _ in 0..<300 {
			step(g,{axis=1})
			if g.serial==1 { finish_rewind(g); break }
		}
		assert(g.trace.tracks[2].state==.Ready && g.trace.sensor_hits[0]==0)
		g.hero.body=editor_actor_box(int(btn)-1)
		target:=mixed_pick(g)
		assert(target.mask&(u16(1)<<uint(Mixed_Kind.Water_Valve))!=0 &&
			target.mask&(u16(1)<<uint(Mixed_Kind.Trace_Console))!=0)
		assert(target.kind==(.Water_Valve if same else .Trace_Console))
		step(g,{action=true})
		assert(g.mixed.count==1 && g.mixed.last.kind==target.kind)
		assert(g.water.open[0]==same && g.trace.tracks[2].state==(.Ready if same else .Playing))
	}
}

editor_round17_pack :: proc(a,b:^Editor_Room,p,q:^Editor_Proof) -> (l:Pack_Layout,proofs:Editor_Pack_Proofs) {
	m:=editor_default_metadata()
	l.count=2
	assert(pack_name_set(&l.name,&l.name_len,"Liên Kết Vọng Workshop"))
	for board,i in ([2]^Editor_Room{a,b}) {
		r:=&l.rooms[i]
		r.board,r.meta=board^,m
		assert(pack_name_set(&r.name,&r.name_len,"A Trace Cable" if i==0 else "B Trace Valve"))
	}
	proofs[0],proofs[1]=p^,q^
	return
}

editor_verify_round17 :: proc() {
	prior:=editor_verifying
	editor_verifying=true
	defer editor_verifying=prior
	a,b:=editor_mixed_template(.Trace_Cable),editor_mixed_template(.Trace_Valve)
	for r in ([2]^Editor_Room{&a,&b}) {
		built:=editor_check(r)
		assert(built.problem=="" && !built.mixed_trace_action_warning)
		inventory:=editor_pack_inventory(r)
		assert(inventory.count==1 && inventory.channels[0]==(Editor_Pack_Channel{3,96,0}))
	}
	p,q:=editor_round17_play(&a,true),editor_round17_play(&b,false)
	fmt.printf("PASS R17 Workshop #18–19: exact real optical gate + cable ride/release (%d inputs), actual valve wet crossing (%d inputs)\n",p.len,q.len)
	editor_round17_overlap(&b)
	fmt.println("PASS R17 Workshop #20: both targets are eligible; nearest Trace opens alone, and same-position valve wins stable tie alone")

	doc:=editor_serialize(&a,p.tape[:p.len])
	defer delete(doc)
	with_tape:Editor_Room
	restored:Editor_Proof
	assert(doc!=nil && strings.contains(string(doc),`"version":9`) && strings.contains(string(doc),`"mix":true`))
	assert(editor_deserialize(doc,&with_tape,&restored,true) && with_tape==a && restored==p)
	l,proofs:=editor_round17_pack(&a,&b,&p,&q)
	assert(pack_format(&l)==PACK_OPTICAL_VERSION && pack_seal(&l))
	unopted:=l
	unopted.rooms[1].board.mix=false
	assert(pack_format(&unopted)==0 && !pack_seal(&unopted))
	no_proofs:Editor_Pack_Proofs
	board_only:=editor_pack_export_bytes(&l,&no_proofs)
	defer delete(board_only)
	assert(board_only!=nil && string(board_only[:4])=="RPK2")
	l2:Pack_Layout
	found:Editor_Pack_Proofs
	assert(editor_pack_unpack(board_only,&l2,&found) && l2==l)
	for slot in 0..<l.count {
		inv:=editor_pack_inventory(&l2.rooms[slot].board)
		assert(inv.count==1 && inv.channels[0].id==3 && inv.channels[0].gate_ticks==0)
	}
	packet:=editor_pack_export_bytes(&l,&proofs)
	defer delete(packet)
	assert(packet!=nil && string(packet[:4])=="RPX2")
	assert(editor_pack_unpack(packet,&l2,&found) && found==proofs && editor_pack_open_layout(packet,&l2))
	// Recomputing the transport digest does not turn untested frames into a proof.
	fake:=bytes.clone(packet)
	defer delete(fake)
	at:=4
	n,ok:=editor_pack_take(fake,&at,4)
	assert(ok)
	at+=int(n)+1+19
	for &word in fake[at:at+p.len] { word=0 }
	digest:=editor_digest(fake[:len(fake)-32])
	copy(fake[len(fake)-32:],digest[:])
	assert(editor_pack_unpack(fake,&l2,&found) && !editor_pack_open_layout(fake,&l2))
	copy(fake,packet)
	fake[3]='1'
	digest=editor_digest(fake[:len(fake)-32])
	copy(fake[len(fake)-32:],digest[:])
	assert(!editor_pack_unpack(fake,&l2,&found))
	fmt.println("PASS R17 Workshop #21–22: per-room bounded channel/gate inventory, sealed RPK2/RPX2, downgrade and rehashed fake proof denied")

	changed:=a
	changed.trace_channels[2].sensor-=2
	assert(!editor_replay(&changed,p.tape[:p.len],p.checksum))
	l.rooms[0].board=changed
	check:=new(Editor_Pack_Check)
	defer free(check)
	assert(editor_pack_check_begin(check,&l,&proofs,false))
	for check.running { editor_pack_check_step(check) }
	assert(check.ok && check.omitted==1 && check.verified==1 && proofs[0].len==0 && proofs[1]==q)
	new_p:=editor_round17_play(&changed,true)
	assert(new_p.checksum!=p.checksum && editor_replay(&a,p.tape[:p.len],p.checksum))
	proofs[0]=new_p
	new_packet:=editor_pack_export_bytes(&l,&proofs)
	defer delete(new_packet)
	assert(new_packet!=nil && editor_pack_open_layout(new_packet,&l2))
	if dir,defined:=os.lookup_env("REWIND_EDITOR_VERIFY_DIR",context.allocator); defined && dir!="" {
		defer delete(dir)
		share,local:=editor_pack_dir(dir,true),editor_pack_dir(dir,false)
		defer delete(share); defer delete(local)
		assert(editor_pack_save(share,"Optical V2", &l,&proofs))
		assert(editor_pack_read(share,"Optical V2",&l2,&found) && found==proofs)
		assert(editor_pack_save(local,"Optical V2 new",&l2,&found))
		assert(!editor_pack_save(local,"Optical V2 new",&l2,&no_proofs))
		path:=editor_pack_path(local,"Optical V2 new")
		defer delete(path)
		full,read:=os.read_entire_file(path,context.allocator)
		defer delete(full)
		assert(read==nil && bytes.equal(full,new_packet))
	}
	fmt.printf("PASS R17 Workshop #23: one sensor edit retires only its receipt, other unchanged; native reproof %d inputs and no-clobber exact copy\n",new_p.len)
}

when ODIN_OS==.Linux {
	editor_r17_key_mod :: proc(g:^Game,i:Editor_R15_Input,key:rl.KeyboardKey,shift:=false) {
		i.key(i.win,i32(rl.KeyboardKey.LEFT_CONTROL),0,1,0)
		if shift { i.key(i.win,i32(rl.KeyboardKey.LEFT_SHIFT),0,1,0) }
		editor_r15_key(g,i,key)
		if shift { i.key(i.win,i32(rl.KeyboardKey.LEFT_SHIFT),0,0,0) }
		i.key(i.win,i32(rl.KeyboardKey.LEFT_CONTROL),0,0,0)
		paint(g,false)
	}
	editor_r17_pack_center :: proc(g:^Game,i:Editor_R15_Input,x,y:f32) {
		view:=ui_window_rect()
		i.cursor(i.win,f64(view.x+x*view.width/W),f64(view.y+y*view.height/H))
		editor_r15_press(g,i,true)
		editor_r15_press(g,i,false)
	}
	editor_r17_wait_pack :: proc(g:^Game) {
		for _ in 0..<160 {
			if editor_pack.page!=.Import_Check && editor_pack.page!=.Export_Check { break }
			assert(editor_menu(g))
			paint(g,false)
		}
		assert(editor_pack.page==.Preview && editor_pack.check.verified==2)
	}
}

editor_verify_round17_hidden :: proc() {
	when ODIN_OS==.Linux {
		previous,defined:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
		defer delete(previous)
		dir,err:=os.mkdir_temp("","rewind-opt-workshop-*",context.allocator)
		assert(err==nil && dir!="" && os.set_env("REWIND_SAVE_DIR",dir)==nil)
		defer {
			if defined { assert(os.set_env("REWIND_SAVE_DIR",previous)==nil) }
			else { assert(os.unset_env("REWIND_SAVE_DIR")) }
			os.remove_all(dir)
			delete(dir)
		}
		rooms,share,local:=editor_catalog_path(dir),editor_pack_dir(dir,true),editor_pack_dir(dir,false)
		defer delete(rooms); defer delete(share); defer delete(local)
		a,b:=editor_mixed_template(.Trace_Cable),editor_mixed_template(.Trace_Valve)
		editor_verifying=true
		p,q:=editor_round17_play(&a,true),editor_round17_play(&b,false)
		editor_verifying=false
		assert(editor_named_save(rooms,"A Trace Cable",&a,p.tape[:p.len],true))
		assert(editor_named_save(rooms,"B Trace Valve",&b,q.tape[:q.len],true))

		g:Game
		restart(&g)
		g.mode=.Menu
		editor_legacy_pending=false
		editor_r15_resize(&g,960,540)
		i:=editor_r15_keys()
		editor_r15_key(&g,i,.F2)
		editor_r17_key_mod(&g,i,.B,true)
		assert(editor_draft==a && editor_draft.mix)
		editor_r17_key_mod(&g,i,.N,true)
		assert(editor_draft==a)
		editor_r17_key_mod(&g,i,.N,true)
		assert(editor_draft==b && editor_draft.mix)
		editor_r17_key_mod(&g,i,.P)
		assert(editor_dialog==.Pack && !editor_pack.include_optical && !editor_pack.include_replay)
		editor_r17_pack_center(&g,i,399,274)
		editor_r17_pack_center(&g,i,401,302)
		assert(editor_pack.count==2 && editor_pack.items[0].inventory.channels[0].id==3 &&
			editor_pack.items[1].inventory.channels[0]==(Editor_Pack_Channel{3,96,0}))
		editor_r15_key(&g,i,.ENTER)
		assert(editor_pack.page==.Compose && editor_pack_list(share).count==0)
		editor_r17_pack_center(&g,i,899,197) // same F5 opt-in via actual scaled mouse
		assert(editor_pack.include_optical && !editor_pack.include_replay)
		editor_r15_key(&g,i,.F6)
		editor_r15_key(&g,i,.ENTER)
		editor_r17_wait_pack(&g)
		assert(!editor_pack.preview_import && editor_pack_list(share).count==0)
		editor_r15_key(&g,i,.DOWN)
		assert(editor_pack.preview_at==1)
		editor_r15_key(&g,i,.ENTER)
		assert(editor_pack.page==.Export_Copy && editor_pack_list(share).count==0)
		editor_r15_key(&g,i,.ENTER)
		assert(editor_dialog==.Closed && editor_pack_list(share).count==1)
		path:=editor_pack_path(share,"Workshop pack")
		defer delete(path)
		src,read:=os.read_entire_file(path,context.allocator)
		defer delete(src)
		assert(read==nil && string(src[:4])=="RPX2")

		for retry in 0..<2 {
			editor_r17_key_mod(&g,i,.P)
			editor_r15_key(&g,i,.F7)
			editor_r15_key(&g,i,.ENTER)
			assert(editor_pack.page==.Browse && !editor_pack.include_optical)
			editor_r15_key(&g,i,.F5)
			editor_r15_key(&g,i,.ENTER)
			editor_r17_wait_pack(&g)
			assert(editor_pack.preview_import && editor_pack_list(local).count==retry)
			editor_r15_key(&g,i,.ENTER)
			assert(editor_pack.page==.Import_Copy && editor_pack_list(local).count==retry)
			editor_r15_key(&g,i,.ENTER)
			assert(editor_pack_list(local).count==1 && editor_draft==b)
			if retry==1 { assert(editor_dialog==.Pack && editor_pack.page==.Import_Copy) }
		}
		copied_path:=editor_pack_path(local,"Workshop pack copy")
		defer delete(copied_path)
		cloned,read_copy:=os.read_entire_file(copied_path,context.allocator)
		defer delete(cloned)
		assert(read_copy==nil && bytes.equal(src,cloned))
		fmt.println("PASS R17 Workshop hidden #18–22: real scaled author template keys, mouse room assignment/inventory, explicit F5 + F6, exact export/import preview, named no-clobber copy")
	} else {
		fmt.println("Workshop Optical Pack input fixture is available on Linux/GLFW.")
	}
}
