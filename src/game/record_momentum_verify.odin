package game

import "core:fmt"
import "core:os"
import "core:strconv"

momentum_fixture_entry :: proc(args:[]string) {
	index:=2
	if len(args)==4 {
		n,ok:=strconv.parse_int(args[3])
		if !ok || n<1 || n>MOMENTUM_COUNT { fmt.eprintln("Expected Momentum Works room 1 to",MOMENTUM_COUNT); os.exit(2) }
		index=n
	} else if len(args)!=3 { fmt.eprintln("Usage: ghost_ledger --fixture-momentum FILE [1..5]"); os.exit(2) }
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	id:=MOMENTUM_FIRST+index-1
	if !launch_momentum(g,id,false) || !momentum_proof_attach(r,g) ||
	   !momentum_walkthrough(g,id) || !rt_replay_verify(&r.tape) {
		fmt.eprintln("Could not reconstruct a normal Momentum Works fixture")
		os.exit(2)
	}
	if err:=rt_write_tape(&r.tape,args[2]); err!=nil { fmt.eprintln("Could not write an exclusive fixture:",err); os.exit(2) }
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}

verify_momentum_replay :: proc() {
	cfg,loaded:=ui_settings_state,ui_settings_loaded
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	defer { ui_settings_state,ui_settings_loaded=cfg,loaded }
	base,set:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
	defer delete(base)
	dir,e:=os.mkdir_temp("","rewind-momentum-proof-*",context.allocator)
	assert(e==nil && dir!="")
	defer { os.remove_all(dir); delete(dir) }
	profile:=fmt.aprintf("%s/save",dir)
	defer delete(profile)
	assert(os.mkdir(profile,{.Read_User,.Write_User,.Execute_User})==nil && os.set_env("REWIND_SAVE_DIR",profile)==nil)
	defer {
		if set { assert(os.set_env("REWIND_SAVE_DIR",base)==nil) }
		else { assert(os.unset_env("REWIND_SAVE_DIR")) }
	}
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	// If a legacy death/PB/notes path were invoked, it would write here.
	r.persist=true
	for i in 0..<MOMENTUM_COUNT {
		id:=MOMENTUM_FIRST+i
		assert(launch_momentum(g,id,false) && momentum_proof_attach(r,g) && momentum_walkthrough(g,id))
		t:=&r.tape
		assert(t.valid && t.n==g.ticks && rt_momentum_scope(t)==id && rt_replay_verify(t))
		assert(!t.practice && !rt_has_reset(t) && t.verify!=0)
		fmt.printf("MOMENTUM_PROOF %d %d %016x\n",id,t.n,t.verify)
		if i==1 { rm_verify_seek(t) }
		if i==2 {
			last:=t.verify
			words:=t.n
			assert(launch_momentum(g,id,false) && momentum_proof_attach(r,g) &&
				momentum_walkthrough(g,id,true) && rt_replay_verify(t))
			assert(t.verify!=last && t.n>words)
		}
		if i==3 { assert(g.serial>0,"The proof must exercise a real death without legacy notes writes") }
	}
	before,err:=os.lstat(profile,context.allocator)
	defer os.file_info_delete(before,context.allocator)
	all,err2:=os.read_directory_by_path(profile,0,context.allocator)
	defer os.file_info_slice_delete(all,context.allocator)
	assert(err==nil && err2==nil && len(all)==0,"Normal completion or death wrote save files before explicit export")
	t:=&r.tape
	rm_verify_forgery(t,dir)
	path:=momentum_proof_export(r,g)
	assert(path!="" && rt_load(path,t)=="" && rt_replay_verify(t))
	assert(launch_momentum(g,MOMENTUM_FIRST,true) && !momentum_proof_attach(r,g) &&
		momentum_walkthrough(g,MOMENTUM_FIRST) && momentum_proof_export(r,g)=="")
	fmt.println("PASS Momentum #24/#25: all authored controls, carried velocity, exact scoped export, practice isolation, changed material/geometry/order/ABI rejected")
}

rm_verify_seek :: proc(t:^RT_Tape) {
	idx:RT_Index
	defer rc_index_close(&idx)
	job:=new(RT_Validation)
	defer free(job)
	rt_verify_begin(t,job,&idx)
	job.stride=max(1,(t.n+3)/4)
	assert(rt_verify_batch(t,job,&idx,RT_LIMIT)==.Good && len(idx.snapshots)>1)
	left:=new(Game)
	defer free(left)
	rt_start_room(t,left)
	v:=new(RT_View)
	defer free(v)
	defer rt_view_close(v)
	found:=false
	for i in 0..<t.n {
		assert(rt_replay_word(t,left,i))
		if left.hero.ground==GROUND_AIR && left.hero.inertia && left.hero.vx>0 {
			rt_seek(t,v,&idx,i+1)
			assert(v.frame==i+1 && v.g.hero==left.hero && v.g.ticks==left.ticks)
			found=true
			break
		}
	}
	assert(found)
}

rm_verify_forgery :: proc(t:^RT_Tape,dir:string) {
	path:=fmt.tprintf("%s/genuine.rewind",dir)
	assert(rt_write_tape(t,path)==nil && rt_write_tape(t,path)==.Exist)
	read:=new(RT_Tape)
	defer free(read)
	defer delete(read.data)
	assert(rt_load(path,read)=="" && rt_replay_verify(read))
	saved,saved_err:=os.read_entire_file(path,context.allocator)
	defer delete(saved)
	expected:=fmt.tprintf("m:%d:0:%016x:%016x:-",rt_momentum_scope(t),t.verify,t.version)
	assert(saved_err==nil && rpa_replay(saved,expected)==.VERIFIED)
	assert(rpa_replay(saved,fmt.tprintf("m:%d:0:%016x:%016x:-",rt_momentum_scope(t)-1,t.verify,t.version))==.HASH_OR_LAYOUT_MISMATCH)
	project:=new(Game)
	defer free(project)
	rt_start_room(t,project)
	project.momentum.strips[0].material=.Rough if project.momentum.strips[0].material==.Slick else .Slick
	changed_material:=rm_material_hash(project)
	assert(momentum_layout_ok(project) && changed_material!=rt_get64(t.momentum_meta[:],0))
	for fault in 0..<6 {
		bad:=t^
		switch fault {
		case 0: rt_u64(bad.momentum_meta[:],0,changed_material)
		case 1:
			project.level.tiles[0].box.y+=1
			rt_u64(bad.momentum_meta[:],8,rl_room_hash(project))
		case 2: rt_u64(bad.momentum_meta[:],16,rt_get64(t.momentum_meta[:],16)~1)
		case 3: bad.version~=1
		case 4: rt_u64(bad.momentum_meta[:],32,rt_get64(t.momentum_meta[:],32)~1)
		case 5: bad.mode=u8(Difficulty.Hard)
		}
		file:=fmt.tprintf("%s/mismatch-%d.rewind",dir,fault)
		assert(rt_write_tape(&bad,file)==nil)
		stamp:RT_File_Stamp
		if fault==0 {
			assert(rt_probe(file,read,&stamp)=="different momentum materials or room geometry")
			wire,wire_err:=os.read_entire_file(file,context.allocator)
			defer delete(wire)
			assert(wire_err==nil && rpa_replay(wire,"0")==.HASH_OR_LAYOUT_MISMATCH)
		} else if fault==4 { assert(rt_load(file,read)=="" && !rt_replay_verify(read)) }
		else { assert(rt_probe(file,read,&stamp)!="") }
	}
	// An internally intact prefix is still not a portal proof.
	prefix:=t^
	prefix.n-=1
	prefix_file:=fmt.tprintf("%s/prefix.rewind",dir)
	assert(rt_write_tape(&prefix,prefix_file)==nil && rt_load(prefix_file,read)=="" && !rt_replay_verify(read))
}
