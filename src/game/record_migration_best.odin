package game

import rp "../replay"

import "core:fmt"
import "core:mem"
import "core:os"
import "core:strconv"

// Re-run only the scoped Campaign input. No old track, old reported time,
// checkpoint unlock, or profile file is accepted as a win. A private recorder
// samples normally, but cannot read or write storage or change a live profile.
migration_best :: proc(wire:[]byte,mode:Difficulty,stage,route:int,track:^Rec_Track) -> RPA_Status {
	if len(wire)<=RT_HEAD || len(wire)>RT_HEAD+RT_LIMIT { return .MALFORMED }
	if rt_get32(wire,0)!=RT_MAGIC || wire[7]!=0 || wire[5]!=u8(mode) || int(wire[4])!=stage {
		return .HASH_OR_LAYOUT_MISMATCH
	}
	p,offset,ok:=rp.stamp_bytes(wire)
	if !ok { return .MALFORMED }
	t:RT_Tape
	known:bool
	if rt_parse_stamp(&p,&t,&known)!="" { return .MALFORMED }
	t.data=wire[offset:]
	if rp.native_checksum(p.h[:],nil,nil,t.data)!=rt_get64(p.h[:],32) { return .HASH_OR_LAYOUT_MISMATCH }
	if _,shape:=rp.count_words(t.data,false); shape!=.Good { return .MALFORMED }
	if !known { return .UNSUPPORTED_VERSION }

	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g^={time=t.start,difficulty=mode,rec=r}
	load_room(g,stage)
	for i in 0..<t.n {
		if !rt_replay_word(&t,g,i) { return .HASH_OR_LAYOUT_MISMATCH }
	}
	if g.mode!=.Review || !g.finished_run || !r.tape.valid || g.ticks!=t.n ||
	   rt_state_hash(g)!=t.verify || (route>=0 && int(g.route_high)!=route) {
		return .HASH_OR_LAYOUT_MISMATCH
	}
	best:=rec_best(r)
	best.checksum=rec_digest(best)
	if !rs_valid(mem.ptr_to_bytes(best),stage*3+int(mode),.Track) { return .UNAVAILABLE }
	track^=best^
	return .VERIFIED
}

// Stable binary stdout for the managed migration tool, fixed diagnostic enum
// on stderr. Never echoes room names, paths, raw words or account identifiers.
campaign_best_migration_entry :: proc(args:[]string) {
	if len(args)!=4 && len(args)!=5 { migration_best_fail(.MALFORMED) }
	mode:Difficulty
	switch args[2] {
	case "standard": mode=.Standard
	case "assist": mode=.Assist
	case "hard": mode=.Hard
	case: migration_best_fail(.MALFORMED)
	}
	room,ok:=strconv.parse_int(args[3])
	if !ok || room<1 || room>ROOM_COUNT || len(args[3])!=1 { migration_best_fail(.MALFORMED) }
	route:=-1
	if len(args)==5 {
		if room!=4 { migration_best_fail(.MALFORMED) }
		switch args[4] {
		case "0": route=0
		case "1": route=1
		case: migration_best_fail(.MALFORMED)
		}
	}
	wire:=make([]byte,RT_HEAD+RT_LIMIT+1)
	defer delete(wire)
	n,err:=os.read_full(os.stdin,wire)
	if n>RT_HEAD+RT_LIMIT { migration_best_fail(.MALFORMED) }
	if err!=nil && err!=.EOF && err!=.Unexpected_EOF { migration_best_fail(.UNAVAILABLE) }
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	track:Rec_Track
	status:=migration_best(wire[:n],mode,room-1,route,&track)
	if status!=.VERIFIED { migration_best_fail(status) }
	bytes:=mem.ptr_to_bytes(&track)
	for at:=0; at<len(bytes); {
		wrote,write_err:=os.write(os.stdout,bytes[at:])
		if write_err!=nil || wrote<=0 { migration_best_fail(.UNAVAILABLE) }
		at+=wrote
	}
}
migration_best_fail :: proc(status:RPA_Status) {
	fmt.eprintln(status)
	os.exit(2)
}
