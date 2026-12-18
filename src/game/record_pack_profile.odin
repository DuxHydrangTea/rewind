package game

import "core:fmt"
import "core:os"
import "core:strings"

PK_Result :: struct {
	verified,prior,goals_passed:bool,
	mode:u8,
	ticks,echoes,jumps,beacons:int,
	terminal:u64,
}

// Keys/leaf names are internal, not document filenames. Check each pack
// directory separately so a symlink or non-directory at any nesting level
// is not traversed for a read, new result, or explicit export.
pk_child :: proc(root,leaf:string) -> string {
	if root=="" { return "" }
	path:=fmt.aprintf("%s/%s",root,leaf)
	if !editor_catalog_dir_ok(path) { delete(path); return "" }
	return path
}

pk_run_root :: proc(l:^Pack_Layout) -> string {
	if !pk_identity_ok(l,0) { return "" }
	base:=rec_directory()
	defer delete(base)
	if base=="" { return "" }
	group:=pk_child(base,"pack-runs")
	defer delete(group)
	key:=pk_hex(l.identity)
	return pk_child(group,string(key[:]))
}

pk_run_room :: proc(l:^Pack_Layout,index:int) -> string {
	if !pk_identity_ok(l,index) { return "" }
	base:=pk_run_root(l)
	defer delete(base)
	room:=pk_child(base,fmt.tprintf("room-%d-%016x",index+1,editor_checksum(&l.rooms[index].board)))
	defer delete(room)
	return pk_child(room,fmt.tprintf("engine-%016x",pk_engine_for(l,index)))
}

pk_result :: proc(t:^RT_Tape,g:^Game,prior:bool) -> PK_Result {
	a:=g.pack.last
	return {true,prior,a.passed,t.mode,a.ticks,a.echoes,a.jumps,a.beacons,t.verify}
}

pk_record_reset :: proc(r:^Run_Recorder,g:^Game) {
	rt_begin(r,g)
	r.showcase=false
	s:=g.pack
	if s==nil || s.practice || !pk_identity_ok(&s.layout,s.index) { return }
	if r.pack_context==nil { r.pack_context=new(PK_Tape_Context) }
	p:=r.pack_context
	p.layout,p.index=&s.layout,s.index
	r.tape.pack,r.tape.version=p,pk_engine_for(&s.layout,s.index)
}

pk_record_finish :: proc(r:^Run_Recorder,g:^Game) {
	s:=g.pack
	if r==nil || s==nil || s.practice || !s.portal || !s.last.reached { return }
	t:=&r.tape
	if t.pack==nil || t.pack.layout!=&s.layout || t.pack.index!=s.index || t.mode!=u8(g.difficulty) { return }
	rt_finish(r,g)
	if !t.valid || t.start!=0 { return }
	final:=new(Game)
	defer free(final)
	if !rt_run(t,nil,final) {
		t.valid=false
		return
	}
	s.results[s.index]=pk_result(t,final,false)
	if !r.persist || !s.allow_saves { return }
	dir:=pk_run_room(&s.layout,s.index)
	defer delete(dir)
	if dir=="" { return }
	if e:=os.mkdir_all(dir,{.Read_User,.Write_User,.Execute_User}); e!=nil && e!=.Exist { return }
	path:=fmt.aprintf("%s/pb-m%d.rewind",dir,t.mode)
	defer delete(path)
	if info,e:=os.lstat(path,context.allocator); e==.Not_Exist {
		_ = pk_write_replay(t,path)
	} else if e==nil {
		os.file_info_delete(info,context.allocator)
		old:=new(RT_Tape)
		defer free(old)
		defer delete(old.data)
		p:=PK_Tape_Context{layout=&s.layout}
		defer pk_context_close(&p)
		// Preserve foreign, damaged, unreadable and mismatched files.
		if pk_load(path,old,&p)!="" || p.index!=s.index || old.mode!=t.mode ||
		   !rt_replay_verify(old) || old.n<=t.n { return }
		h:=pk_header(t)
		_ = rs_replace(dir,path,h[:],t.data[:t.n])
	}
}

// Only called on explicit open of a validated exact pack. Attempts in
// practice neither reach this writer nor affect the loaded scoped records.
pk_progress_restore :: proc(s:^Pack_Session) {
	if !s.allow_saves || s.layout.count<1 || s.layout.count>len(s.layout.rooms) { return }
	t:=new(RT_Tape)
	defer free(t)
	defer delete(t.data)
	p:=PK_Tape_Context{layout=&s.layout}
	defer pk_context_close(&p)
	out:=new(Game)
	defer free(out)
	for i in 0..<s.layout.count {
		dir:=pk_run_room(&s.layout,i)
		defer delete(dir)
		if dir=="" { return }
		for mode in 0..<3 {
			path:=fmt.tprintf("%s/pb-m%d.rewind",dir,mode)
			if pk_load(path,t,&p)!="" || p.index!=i || int(t.mode)!=mode { continue }
			if s.results[i].verified && s.results[i].ticks<=t.n { continue }
			if !rt_run(t,nil,out) { continue }
			s.cleared[i]=true
			s.results[i]=pk_result(t,out,true)
		}
	}
}

pk_export_current :: proc(r:^Run_Recorder,g:^Game) -> string {
	if r==nil || g.pack==nil || g.pack.practice || !g.pack.allow_saves || !g.pack.portal {
		return "FINISH A PACK ROOM OUTSIDE PRACTICE"
	}
	t:=&r.tape
	s:=g.pack
	if !t.valid || t.pack==nil || t.pack.layout!=&s.layout || t.pack.index!=s.index || !rt_replay_verify(t) {
		return "NO VERIFIED ROOM REPLAY AVAILABLE"
	}
	dir:=pk_run_room(&s.layout,s.index)
	defer delete(dir)
	if dir=="" { return "PACK REPLAY EXPORT DISABLED" }
	out:=pk_child(dir,"replays")
	defer delete(out)
	if out=="" { return "PACK REPLAY DIRECTORY NOT WRITABLE" }
	if e:=os.mkdir_all(out,{.Read_User,.Write_User,.Execute_User}); e!=nil && e!=.Exist {
		return "PACK REPLAY DIRECTORY NOT WRITABLE"
	}
	for n in 1..=99 {
		path:=fmt.aprintf("%s/room-%d-%d-%016x-%02d.rewind",out,s.index+1,t.mode,t.verify,n)
		defer delete(path)
		if i,e:=os.lstat(path,context.allocator); e==nil {
			os.file_info_delete(i,context.allocator)
			continue
		} else if e!=.Not_Exist { return "PACK REPLAY FILE NOT WRITABLE" }
		if !pk_write_replay(t,path) { return "PACK REPLAY EXPORT FAILED" }
		fmt.println("Local pack replay saved:",path)
		return "VERIFIED PACK REPLAY SAVED"
	}
	return "TOO MANY PACK REPLAY EXPORTS"
}

pk_summary_body :: proc(s:^Pack_Session,proof:string) -> string {
	msg:strings.Builder
	strings.builder_init_none(&msg)
	defer strings.builder_destroy(&msg)
	key:=pk_hex(s.layout.identity)
	fmt.sbprintf(&msg,"REWIND / OFFLINE PACK ROUTE SUMMARY\nLocally reconstructed stage results. Not a global certificate.\npack_sha256=%s\nroom_count=%d\n",
		string(key[:]),s.layout.count)
	for row,i in s.results[:s.layout.count] {
		room:=&s.layout.rooms[i]
		fmt.sbprintf(&msg,"room=%d geometry=%016x rules=%016x source=%s difficulty=%d active_ticks=%d echoes=%d jumps=%d beacon_returns=%d optional_goals=%s terminal=%016x\n",
			i+1,editor_checksum(&room.board),challenge_rules_hash(room.meta.rules),
			"prior_verified" if row.prior else "current_verified",row.mode,row.ticks,row.echoes,row.jumps,row.beacons,"met" if row.goals_passed else "missed",row.terminal)
	}
	fmt.sbprintf(&msg,"last_stage_replay=%s\n",proof)
	return strings.clone(strings.to_string(msg))
}

pk_summary_export :: proc(r:^Run_Recorder,s:^Pack_Session,include_proof:bool) -> string {
	if s==nil || s.practice || !s.allow_saves || s.index!=s.layout.count-1 || !s.portal ||
	   !pk_identity_ok(&s.layout,s.index) { return "FINISH THE PACK ROUTE TO EXPORT" }
	for i in 0..<s.layout.count {
		if !s.cleared[i] || !s.results[i].verified { return "ALL STAGES NEED LOCALLY VERIFIED CLEARS" }
	}
	dir:=pk_run_root(&s.layout)
	defer delete(dir)
	if dir=="" { return "PACK SUMMARY EXPORT DISABLED" }
	output:=pk_child(dir,"summaries")
	defer delete(output)
	if output=="" { return "SUMMARY FOLDER NOT WRITABLE" }
	if e:=os.mkdir_all(output,{.Read_User,.Write_User,.Execute_User}); e!=nil && e!=.Exist {
		return "SUMMARY FOLDER NOT WRITABLE"
	}
	t:^RT_Tape
	if r!=nil { t=&r.tape }
	can_prove:=include_proof && t!=nil && t.valid && t.pack!=nil && t.pack.layout==&s.layout &&
		t.pack.index==s.index && t.verify==s.results[s.index].terminal && rt_replay_verify(t)
	for i in 1..=99 {
		name:=fmt.tprintf("route-%02d",i)
		path:=fmt.aprintf("%s/%s.txt",output,name)
		defer delete(path)
		f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
		if e==.Exist { continue }
		if e!=nil { return "SUMMARY NOT WRITABLE" }
		proof:="none"
		proof_path:string
		if can_prove {
			proof=fmt.tprintf("%s.rewind",name)
			proof_path=fmt.aprintf("%s/%s",output,proof)
			if !pk_write_replay(t,proof_path) { proof="none" }
		}
		body:=pk_summary_body(s,proof)
		defer delete(body)
		n,write:=os.write_string(f,body)
		closed:=os.close(f)
		if write!=nil || closed!=nil || n!=len(body) {
			os.remove(path)
			if proof!="none" { os.remove(proof_path) }
			delete(proof_path)
			return "SUMMARY EXPORT FAILED"
		}
		delete(proof_path)
		fmt.println("Local pack summary saved:",path)
		if proof!="none" { return "SUMMARY AND OPT-IN LAST-STAGE REPLAY SAVED" }
		return "SUMMARY SAVED / NO INPUTS INCLUDED"
	}
	return "TOO MANY PACK SUMMARIES"
}
