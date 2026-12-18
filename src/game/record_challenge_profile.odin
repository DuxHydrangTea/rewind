package game

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import rl "vendor:raylib"

RCH_BUS_MAGIC :: u32(0x314a4843)
RCH_ATTEMPT_CAP :: 24
RCH_Disk_Score :: struct {flags,echoes,jumps,ticks,beacons:u32}
RCH_Disk :: struct {
	magic,attempts,completed:u32,
	key:u64,
	best,last:RCH_Disk_Score,
	recent:[RCH_ATTEMPT_CAP]RCH_Disk_Score,
	recent_next,recent_count,checksum:u32,
}
RCH_Run :: struct {
	loaded:RCH_Disk,
	before:Challenge_Outcome,
	report:Challenge_Outcome,
	saved,finished,other:bool,
	status:string,
}
rch_dir :: proc(z:^RCH_Stamp) -> string {
	if !rch_id_ok(z.id) || z.layout==0 { return "" }
	base:=rec_directory()
	defer delete(base)
	if base=="" { return "" }
	return fmt.aprintf("%s/challenges/id-%d/%016x",base,z.id,rch_key(z))
}
rec_tape_dir :: proc(t:^RT_Tape) -> string {
	if t.momentum_id>0 { return rs_momentum_dir(t) }
	if t.challenge.id>0 { return rch_dir(&t.challenge) }
	if t.trace_id>0 { return rs_trace_dir(int(t.trace_id),t.version) }
	if t.cable_id>0 { return rs_cable_dir(int(t.cable_id),t.version) }
	if t.rhythm_id>0 { return rs_rhythm_dir(int(t.rhythm_id),t.version) }
	if t.water_id>0 { return rs_tide_dir(int(t.water_id),t.version) }
	return rs_scope_dir(int(t.wind_id),t.practice)
}
rch_score :: proc(a:Challenge_Outcome) -> RCH_Disk_Score {
	return {u32(rch_flags(a)),u32(a.echoes),u32(a.jumps),u32(a.ticks),u32(a.beacons)}
}
rch_unscore :: proc(s:RCH_Disk_Score) -> Challenge_Outcome {
	return {reached=s.flags&1!=0,passed=s.flags&2!=0,echo_ok=s.flags&4!=0,
		jump_ok=s.flags&8!=0,time_ok=s.flags&16!=0,beacon_ok=s.flags&32!=0,
		echoes=int(s.echoes),jumps=int(s.jumps),ticks=int(s.ticks),beacons=int(s.beacons)}
}
rch_check_db :: proc(z:^RCH_Stamp,d:^RCH_Disk) -> bool {
	if d.magic!=RCH_BUS_MAGIC || d.key!=rch_key(z) || d.completed>d.attempts ||
		d.checksum!=hash.fnv32a(mem.ptr_to_bytes(d)[:offset_of(RCH_Disk,checksum)]) { return false }
	if d.attempts==0 || d.last.flags>63 || !rch_outcome(z,rch_unscore(d.last)) ||
		d.recent_next>=RCH_ATTEMPT_CAP || d.recent_count!=min(d.attempts,RCH_ATTEMPT_CAP) { return false }
	for i in 0..<d.recent_count {
		a:=d.recent[(d.recent_next+RCH_ATTEMPT_CAP-1-i)%RCH_ATTEMPT_CAP]
		if a.flags>63 || !rch_outcome(z,rch_unscore(a)) { return false }
	}
	if d.completed==0 { return d.best==(RCH_Disk_Score{}) }
	return d.best.flags<=63 && d.best.flags&2!=0 && rch_outcome(z,rch_unscore(d.best))
}
rch_read_db :: proc(z:^RCH_Stamp,path:string,db:^RCH_Disk) -> RS_Status {
	state:=rs_raw_read(path,mem.ptr_to_bytes(db))
	if state==.Good && !rch_check_db(z,db) { return .Damaged }
	return state
}
rch_better :: proc(a,b:Challenge_Outcome) -> bool {
	if !a.passed { return false }
	if !b.passed { return true }
	if a.ticks!=b.ticks { return a.ticks<b.ticks }
	if a.echoes!=b.echoes { return a.echoes<b.echoes }
	if a.jumps!=b.jumps { return a.jumps<b.jumps }
	return a.beacons<b.beacons
}
rch_attempt :: proc(d:^RCH_Disk,a:Challenge_Outcome) {
	d.last=rch_score(a)
	d.recent[d.recent_next]=d.last
	d.recent_next=(d.recent_next+1)%RCH_ATTEMPT_CAP
	d.recent_count=min(d.recent_count+1,RCH_ATTEMPT_CAP)
	if d.attempts<max(u32) { d.attempts+=1 }
	if a.passed && d.completed<max(u32) { d.completed+=1 }
	if rch_better(a,rch_unscore(d.best)) { d.best=rch_score(a) }
}
rch_load_other :: proc(z:^RCH_Stamp) -> bool {
	base:=rec_directory()
	defer delete(base)
	if base=="" { return false }
	scope:=fmt.aprintf("%s/challenges/id-%d",base,z.id)
	defer delete(scope)
	f,e:=os.open(scope,{.Read,.Non_Blocking})
	if e!=nil { return false }
	defer os.close(f)
	info,err:=os.fstat(f,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Directory { return false }
	cur:=fmt.tprintf("%016x",rch_key(z))
	entries,_:=os.read_dir(f,64,context.allocator)
	defer os.file_info_slice_delete(entries,context.allocator)
	for ent in entries {
		if ent.type==.Directory && len(ent.name)==16 && ent.name!=cur { return true }
	}
	return false
}

rch_begin :: proc(r:^Run_Recorder,g:^Game) {
	r.chall={}
	r.stage,r.mode,r.practice,r.wind_id,r.water_id,r.rhythm_id,r.cable_id,r.trace_id=g.stage,int(g.difficulty),true,g.wind_id,0,0,0,0
	rt_begin(r,g)
	t:=&r.tape
	z:=&t.challenge
	z.id,z.rules,z.layout=g.challenge.id,g.challenge.rules,g.challenge.layout
	z.scope,z.room=rch_scope(g)
	t.wind_id,t.water_id,t.rhythm_id,t.cable_id,t.trace_id,t.version=0,0,0,0,0,rch_engine()
	if z.id==RCH_WORKSHOP {
		board:=editor_challenge_snapshot()
		defer delete(board)
		if len(board)>0 && len(board)<=RCH_BOARD_CAP {
			z.board_n=len(board)
			copy(z.board[:],board)
			// Exact Workshop geometry excluding local title, note and proof.
			// The canonical launch hash is checked separately after decode.
			fresh:=new(Game)
			defer free(fresh)
			if sig,ok:=editor_challenge_from_bytes(fresh,board); ok { z.board_hash=sig }
		}
	}
	if !r.persist { return }
	dir:=rch_dir(z)
	defer delete(dir)
	if dir=="" { return }
	path:=fmt.aprintf("%s/attempts-v1.bin",dir)
	defer delete(path)
	db:=&r.chall.loaded
	if rch_read_db(z,path,db)==.Good { r.chall.before=rch_unscore(db.best) }
	else { db^={} }
	r.chall.other=rch_load_other(z)
}
rch_store :: proc(r:^Run_Recorder) {
	z:=&r.tape.challenge
	if !rch_outcome(z,r.chall.report) { r.chall.status="ATTEMPT OUTSIDE SAVE BOUNDS / NO WRITE"; return }
	dir:=rch_dir(z)
	defer delete(dir)
	if dir=="" { r.chall.status="SAVE DISABLED / LOCAL RESULT ONLY"; return }
	if err:=os.mkdir_all(dir,{.Read_User,.Write_User,.Execute_User}); err!=nil && err!=.Exist {
		r.chall.status="CHALLENGE PROFILE NOT WRITABLE"; return
	}
	path:=fmt.aprintf("%s/attempts-v1.bin",dir)
	defer delete(path)
	db:RCH_Disk
	state:=rch_read_db(z,path,&db)
	if state!=.Good && state!=.Absent { r.chall.status="UNREADABLE RECORD KEPT / WRITE SKIPPED"; return }
	if state==.Absent { db={magic=RCH_BUS_MAGIC,key=rch_key(z)} }
	r.chall.before=rch_unscore(db.best)
	rch_attempt(&db,r.chall.report)
	db.checksum=hash.fnv32a(mem.ptr_to_bytes(&db)[:offset_of(RCH_Disk,checksum)])
	if rs_replace(dir,path,mem.ptr_to_bytes(&db)) {
		r.chall.loaded,r.chall.saved=db,true
		r.chall.status="ATTEMPT SAVED / CHALLENGE PROFILE ONLY"
	} else { r.chall.status="ATTEMPT NOT WRITTEN" }
}
record_challenge_attempt :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil || r.chall.finished || g.challenge.id==0 || r.tape.challenge.id!=g.challenge.id { return }
	if g.ticks<=0 { return }
	t:=&r.tape
	z:=&t.challenge
	a:=challenge_outcome(g)
	z.outcome=a
	r.chall.report,r.chall.finished=a,true
	t.valid=a.passed && !t.overflow && t.n==g.ticks && t.active==g.ticks &&
		(z.id!=RCH_WORKSHOP || (z.board_n>0 && z.board_hash!=0))
	t.verify=rt_state_hash(g)
	if r.persist { rch_store(r) }
	else { rch_attempt(&r.chall.loaded,a) }
}

rch_reason :: proc(a:Challenge_Outcome,buf:[]byte) -> string {
	reached:="" if a.reached else "EXIT NOT REACHED / "
	echo:="" if a.echo_ok else "ECHO LIMIT / "
	jump:="" if a.jump_ok else "JUMP LIMIT / "
	clock:="" if a.time_ok else "TIME LIMIT / "
	beacon:="" if a.beacon_ok else "BEACON FALLBACK / "
	if a.passed { return "ALL CONDITIONS MET" }
	text:=fmt.bprintf(buf,"%s%s%s%s%s",reached,echo,jump,clock,beacon)
	return text[:max(0,len(text)-3)]
}
rch_local_card :: proc(t:^RT_Tape,proof:string) -> string {
	z:=&t.challenge
	a:=z.outcome
	buf:[160]byte
	reason:=rch_reason(a,buf[:])
	return fmt.aprintf("REWIND / LOCAL RESULT CARD\nNot a globally verified certificate.\nchallenge_id=%d\nroom_scope=%d\nroom_id=%d\nlayout_checksum=%016x\nrules_checksum=%016x\nchallenge_key=%016x\nmax_echoes=%d\nmax_jumps=%d\nmax_active_ticks=%d\nno_beacon=%t\nreached=%t\npassed=%t\nechoes=%d\njumps=%d\nactive_ticks=%d\nbeacon_returns=%d\nresult=%s\nproof_file=%s\n",
		z.id,z.scope,z.room,z.layout,challenge_rules_hash(z.rules),rch_key(z),
		z.rules.max_echoes,z.rules.max_jumps,z.rules.max_ticks,z.rules.no_beacon,a.reached,a.passed,
		a.echoes,a.jumps,a.ticks,a.beacons,reason,proof)
}
rch_export_card :: proc(r:^Run_Recorder,proof_opt_in:bool) -> string {
	if r==nil || !r.chall.finished { return "NO ATTEMPT TO EXPORT" }
	t:=&r.tape
	z:=&t.challenge
	dir:=rch_dir(z)
	defer delete(dir)
	if dir=="" { return "RESULT EXPORT DISABLED" }
	out:=fmt.aprintf("%s/exports",dir)
	defer delete(out)
	if err:=os.mkdir_all(out,{.Read_User,.Write_User,.Execute_User}); err!=nil && err!=.Exist { return "EXPORT FOLDER NOT WRITABLE" }
	can_prove:=proof_opt_in && t.valid && z.outcome.passed && rt_replay_verify(t)
	for i in 1..=99 {
		name:=fmt.tprintf("result-%d-%016x-%02d",z.id,t.verify,i)
		path:=fmt.aprintf("%s/%s.txt",out,name)
		defer delete(path)
		f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
		if e==.Exist { continue }
		if e!=nil { return "RESULT CARD NOT WRITABLE" }
		proof:="none"
		proof_path:string
		if can_prove {
			proof=fmt.tprintf("%s.rewind",name)
			proof_path=fmt.aprintf("%s/%s",out,proof)
			if err:=rt_write_tape(t,proof_path); err!=nil { proof="none" }
		}
		body:=rch_local_card(t,proof)
		n,write:=os.write_string(f,body)
		close:=os.close(f)
		valid:=write==nil && close==nil && n==len(body)
		delete(body)
		if !valid {
			os.remove(path)
			if proof!="none" { os.remove(proof_path) }
		}
		delete(proof_path)
		if !valid { return "RESULT EXPORT FAILED" }
		fmt.println("Local challenge card saved:",path)
		if proof!="none" { return "LOCAL CARD AND OPT-IN REPLAY SAVED" }
		if proof_opt_in { return "CARD SAVED / NO PASSING REPLAY ATTACHED" }
		return "LOCAL CARD ONLY / NO REPLAY OR NAME SHARED"
	}
	return "TOO MANY LOCAL EXPORT COPIES"
}

record_challenge_result_input :: proc(r:^Run_Recorder) {
	if r==nil || !r.chall.finished { return }
	if rl.IsKeyPressed(.F7) {
		include:=rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
		r.chall.status=rch_export_card(r,include)
	}
}
record_challenge_result_draw :: proc(r:^Run_Recorder) {
	if r==nil || !r.chall.finished { return }
	block(0,0,W,H,INK)
	z:=&r.tape.challenge
	a:=&r.chall.report
	title:="CONDITIONS MISSED"
	if a.passed { title="CHALLENGE CLEARED" }
	if !a.reached { title="ATTEMPT ENDED EARLY" }
	center_text(title,W/2,92,5,TEAL if a.passed else HOT)
	center_text(rch_heading(z),W/2,161,2,LIGHT)
	rn_panel(110,212,1060,254,"THIS ATTEMPT / LOCAL RECORD")
	line_buf:[190]byte
	center_text(rch_reason(a^,line_buf[:]),W/2,273,2,GOLD if !a.passed else TEAL)
	s:=fmt.bprintf(line_buf[:],"%d ECHOES / %d JUMPS / %.2f ACTIVE S / %d BEACON RETURNS",
		a.echoes,a.jumps,f32(a.ticks)*STEP,a.beacons)
	center_text(s,W/2,322,1.75,LIGHT)
	prior:=r.chall.before
	if prior.passed {
		base:=fmt.bprintf(line_buf[:],"SAME LAYOUT AND RULES / PRIOR CLEAR %.2f S / %d ECHOES / %d JUMPS",
			f32(prior.ticks)*STEP,prior.echoes,prior.jumps)
		center_text(base,W/2,390,1.65,TEAL)
	} else if r.chall.other {
		center_text("DIFFERENT LAYOUT OR RULES / OLDER RECORDS NOT COMPARED",W/2,390,1.65,GOLD)
	} else { center_text("NO MATCHING PRIOR CLEAR / OTHER LAYOUTS NEVER MIXED",W/2,390,1.65,LIGHT) }
	center_text("F7 EXPORT LOCAL CARD   SHIFT F7 ADD PASSING REPLAY   ENTER CONTINUE",W/2,525,1.8,LIGHT)
	center_text("OFFLINE LOCAL RESULT / NOT A GLOBAL CERTIFICATE",W/2,572,1.65,GOLD)
	if r.chall.status!="" { center_text(r.chall.status,W/2,624,1.55,TEAL) }
}

// Footer fits below the Challenge UI's existing 96..627 result card.
record_challenge_result_footer :: proc(r:^Run_Recorder) {
	if r==nil || !r.chall.finished { return }
	block(0,630,W,90,alpha(INK,245))
	buf:[182]byte
	lead:="NO SAME LAYOUT AND RULES CLEAR TO COMPARE"
	if r.chall.before.passed {
		a:=r.chall.before
		lead=fmt.bprintf(buf[:],"SAME LAYOUT AND RULES / PRIOR CLEAR %.2f S / %d ECHOES / %d JUMPS",
			f32(a.ticks)*STEP,a.echoes,a.jumps)
	} else if r.chall.other {
		lead="DIFFERENT LAYOUT OR RULES / EARLIER RECORD NOT COMPARED"
	}
	center_text(lead,W/2,641,1.65,TEAL)
	center_text("F7 LOCAL CARD / SHIFT F7 ADD PASSING REPLAY",W/2,666,1.7,GOLD)
	if r.chall.status!="" { center_text(r.chall.status,W/2,692,1.55,LIGHT) }
}
