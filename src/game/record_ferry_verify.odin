package game

import "core:fmt"
import "core:os"
import "core:strconv"

ferry_fixture_entry :: proc(args:[]string) {
	index:=3
	mode:=Ferry_Play_Mode.Duo
	if len(args)<3 || len(args)>5 {
		fmt.eprintln("Usage: ghost_ledger --fixture-ferry FILE [1..4] [--solo|--duo]")
		os.exit(2)
	}
	if len(args)>=4 {
		n,ok:=strconv.parse_int(args[3])
		if !ok || n<1 || n>FERRY_COUNT { fmt.eprintln("Expected ferry room 1 to",FERRY_COUNT); os.exit(2) }
		index=n
	}
	if len(args)==5 {
		switch args[4] {
		case "--solo": mode=.Solo
		case "--duo": mode=.Duo
		case: fmt.eprintln("Expected --solo or --duo"); os.exit(2)
		}
	}
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	id:=FERRY_FIRST+index-1
	if !launch_ferry(g,id,mode,false) || !ferry_proof_attach(r,g) ||
	   !ferry_walkthrough(g,id) || !rt_replay_verify(&r.tape) {
		fmt.eprintln("Could not reconstruct a normal Ga Doi Ben fixture")
		os.exit(2)
	}
	if err:=rt_write_tape(&r.tape,args[2]); err!=nil { fmt.eprintln("Could not write an exclusive fixture:",err); os.exit(2) }
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}

verify_ferry_replay :: proc() {
	cfg,loaded:=ui_settings_state,ui_settings_loaded
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	defer { ui_settings_state,ui_settings_loaded=cfg,loaded }
	base,set:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
	defer delete(base)
	dir,e:=os.mkdir_temp("","rewind-ferry-proof-*",context.allocator)
	assert(e==nil && dir!="")
	defer { os.remove_all(dir); delete(dir) }
	profile:=fmt.aprintf("%s/save",dir)
	defer delete(profile)
	assert(os.mkdir(profile,{.Read_User,.Write_User,.Execute_User})==nil && os.set_env("REWIND_SAVE_DIR",profile)==nil)
	defer {
		if set { assert(os.set_env("REWIND_SAVE_DIR",base)==nil) }
		else { assert(os.unset_env("REWIND_SAVE_DIR")) }
	}
	g,final:=new(Game),new(Game)
	defer { free(g); free(final) }
	r:=new(Run_Recorder)
	defer { run_close(r); free(r) }
	r.persist=true // exercise guards even when a caller enabled career writes
	for mode in Ferry_Play_Mode {
		for id in FERRY_FIRST..<FERRY_FIRST+FERRY_COUNT {
			assert(launch_ferry(g,id,mode,false) && ferry_proof_attach(r,g))
			assert(ferry_proof_export(r,g)=="" && !r.tape.valid)
			assert(ferry_walkthrough(g,id))
			t:=&r.tape
			assert(t.valid && t.n==g.ticks && rt_ferry_scope(t)==id && rt_run(t,nil,final))
			assert(g.hero==final.hero && g.ferry==final.ferry && g.level.checkpoint==final.level.checkpoint &&
				g.bodies==final.bodies && g.level.tiles==final.level.tiles && final.rec==nil && g.finished_run==final.finished_run)
			n_operator:=0
			for b in t.data[:t.n] { if b>>6!=0 { n_operator+=1 } }
			assert(n_operator==g.ferry.accepted if mode==.Duo else n_operator==0)
			if id==FERRY_FIRST { assert(g.level.checkpoint>0,"Dock 801 must prove an actual new checkpoint") }
			if id==FERRY_FIRST+2 {
				assert(g.serial==1 && g.count==1)
				rf_verify_seek(t)
				if mode==.Duo { rf_verify_forgery(t,dir) }
			}
			fmt.printf("FERRY_PROOF %d %v %d %d calls %016x\n",id,mode,t.n,g.ferry.accepted,t.verify)
		}
	}
	all,err:=os.read_directory_by_path(profile,0,context.allocator)
	defer os.file_info_slice_delete(all,context.allocator)
	assert(err==nil && len(all)==0,"Simulation/replay must not change the profile before explicit export")
	path:=ferry_proof_export(r,g)
	assert(path!="" && rt_load(path,&r.tape)=="" && rt_replay_verify(&r.tape))
	assert(launch_ferry(g,FERRY_FIRST,.Duo,true) && !ferry_proof_attach(r,g) &&
		ferry_walkthrough(g,FERRY_FIRST) && ferry_proof_export(r,g)=="")
	fmt.println("PASS ferry recorder: exact normal input in both modes, dock order/layout/role, native rewind/echo/checkpoint/finish, explicit export and read-only replay")
}

rf_verify_seek :: proc(t:^RT_Tape) {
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
	defer { rt_view_close(v); free(v) }
	moving,echo_found:=false,false
	for i in 0..<t.n {
		assert(rt_replay_word(t,left,i))
		in_car:=left.hero.ground==left.ferry.layout.tile && left.ferry.current==0 && left.ferry.speed!=0
		if (!moving && in_car) || (!echo_found && left.count>0 && left.mode==.Play) {
			rt_seek(t,v,&idx,i+1)
			assert(v.frame==i+1 && v.g.ferry==left.ferry && v.g.level==left.level && v.g.hero==left.hero &&
				v.g.bodies==left.bodies && v.g.ticks==left.ticks)
			moving=moving || in_car
			echo_found=echo_found || left.count>0
		}
	}
	assert(moving && echo_found)
}

rf_verify_forgery :: proc(t:^RT_Tape,dir:string) {
	path:=fmt.tprintf("%s/ferry-valid.rewind",dir)
	assert(rt_write_tape(t,path)==nil && rt_write_tape(t,path)==.Exist)
	read:=new(RT_Tape)
	defer { delete(read.data); free(read) }
	assert(rt_load(path,read)=="" && rt_replay_verify(read))
	raw,err:=os.read_entire_file(path,context.allocator)
	defer delete(raw)
	name:=fmt.tprintf("f:%d:%d:%016x:%016x:-",rt_ferry_scope(t),t.mode,t.verify,t.version)
	assert(err==nil && rpa_replay(raw,name)==.VERIFIED)
	assert(rpa_replay(raw,fmt.tprintf("f:%d:0:%016x:%016x:-",rt_ferry_scope(t),t.verify,t.version))==.HASH_OR_LAYOUT_MISMATCH)
	g:=new(Game)
	defer free(g)
	for fault in 0..<8 {
		bad:=t^
		switch fault {
		case 0:
			rt_start_room(t,g)
			g.ferry.layout.docks[1]+=1 // plausible different exact berth, same player inputs
			rt_u64(bad.ferry_meta[:],0,rf_layout_hash(g))
		case 1: rt_u64(bad.ferry_meta[:],8,rt_get64(t.ferry_meta[:],8)~1)
		case 2: bad.mode=u8(Ferry_Play_Mode.Solo)
		case 3:
			assert(launch_ferry(g,rt_ferry_scope(t),.Solo,false))
			solo:=rf_initial_meta(g)
			rt_u64(solo[:],16,rt_get64(t.ferry_meta[:],16))
			bad.ferry_meta,bad.mode=solo,u8(Ferry_Play_Mode.Solo)
			bad.data=make([]byte,bad.n)
			for b,i in t.data[:bad.n] { bad.data[i]=b&0x3f }
		case 4: rt_u64(bad.ferry_meta[:],16,rt_get64(t.ferry_meta[:],16)~1)
		case 5: bad.n-=1 // valid bytes through tick before the true portal
		case 6: bad.version~=1
		case 7:
			bad.data=make([]byte,bad.n)
			copy(bad.data,t.data[:bad.n])
			bad.data[0]=0xc0 // three does not exist in room 803
		}
		file:=fmt.tprintf("%s/ferry-altered-%d.rewind",dir,fault)
		assert(rt_write_tape(&bad,file)==nil)
		if fault==0 || fault==1 || fault==2 {
			assert(rt_load(file,read)=="ferry dock order, layout or mode does not match")
		} else if fault==7 {
			assert(rt_load(file,read)=="invalid input word")
		} else if fault==6 {
			assert(rt_load(file,read)=="different ferry simulation version")
		} else { assert(rt_load(file,read)=="" && !rt_replay_verify(read)) }
		if fault==3 || fault==7 { delete(bad.data) }
	}
}
