package game

import "core:fmt"
import "core:hash"
import "core:os"

// Exact released raw source fingerprints, not version ranges or the latest
// numerical build. Generated fixtures in the release gate use these genuine
// predecessor trees; a matching label alone isn't permission to migrate.
SUSPEND_LEGACY_NAMES :: [2]string{"rewind-lan-10","rewind-lan-11"}
SUSPEND_LEGACY_SIM :: [2]u64{0x3b584e60640f7b57,0x5a225038711e05c6}
SUSPEND_LEGACY_BUILD :: [2]u64{0xe9aabff8d9170378,0xe9ae29f8d919ed6d}

Suspend_Migrate_Status :: enum {
	Ready, Malformed, Unsupported_Build, Wrong_Mode, Layout_Mismatch,
	Invalid_Input, Run_Already_Ended, State_Mismatch, Unavailable,
}

suspend_legacy_pair :: proc(p:[]byte) -> string {
	engines,builds,names:=SUSPEND_LEGACY_SIM,SUSPEND_LEGACY_BUILD,SUSPEND_LEGACY_NAMES
	for engine,i in engines {
		if engine==rt_get64(p,16) && builds[i]==rt_get64(p,24) { return names[i] }
	}
	return ""
}

suspend_known_legacy :: proc(p:[]byte) -> string {
	meta:Suspend_Meta
	if suspend_fields(p,&meta)!=.Ready { return "" }
	return suspend_legacy_pair(p)
}

// Only emits new bytes. It cannot grant progress: no recorder, no profile,
// no terminal tape or destination. The managed command checks prerequisites
// independently before launching is ever possible.
suspend_migrate :: proc(p:[]byte,mode:Difficulty) -> ([]byte,Suspend_Migrate_Status) {
	meta:Suspend_Meta
	status:=suspend_fields(p,&meta)
	if status==.Corrupt { return nil,.Malformed }
	if status!=.Ready || suspend_legacy_pair(p)=="" { return nil,.Unsupported_Build }
	if meta.difficulty!=mode { return nil,.Wrong_Mode }
	if rt_get64(p,64)!=suspend_layout(meta.stage,mode) { return nil,.Layout_Mismatch }
	for b in p[SUSPEND_HEAD:] { if !rec_valid_word(b) { return nil,.Invalid_Input } }
	g:Game
	if !suspend_play_prefix(p,meta,&g) { return nil,.Run_Already_Ended }
	if !suspend_exact_state(&g,meta) { return nil,.State_Mismatch }
	out:=make([]byte,len(p))
	copy(out,p)
	rt_u64(out,16,rec_sim_checksum())
	rt_u64(out,24,hash.fnv64a(#load("../../VERSION")))
	rt_u64(out,72,suspend_packet_checksum(out))
	return out,.Ready
}

suspend_migration_entry :: proc(args:[]string) {
	status:=suspend_pipe(args)
	if status!=.Ready {
		fmt.eprintln(status)
		os.exit(2)
	}
}

suspend_pipe :: proc(args:[]string) -> Suspend_Migrate_Status {
	if len(args)!=3 { return .Wrong_Mode }
	mode:Difficulty
	switch args[2] {
	case "standard": mode=.Standard
	case "assist": mode=.Assist
	case "hard": mode=.Hard
	case: return .Wrong_Mode
	}
	buf:=make([]byte,SUSPEND_MAX+1)
	defer delete(buf)
	n,err:=os.read_full(os.stdin,buf)
	if n>SUSPEND_MAX { return .Malformed }
	if err!=nil && err!=.EOF && err!=.Unexpected_EOF { return .Unavailable }
	// Fix visual simulation preferences without consulting on-disk state.
	ui_settings_state=ui_default_settings()
	ui_settings_loaded=true
	migrated,status:=suspend_migrate(buf[:n],mode)
	defer delete(migrated)
	if status!=.Ready { return status }
	for written:=0; written<len(migrated); {
		num,e:=os.write(os.stdout,migrated[written:])
		if num<=0 || e!=nil { return .Unavailable }
		written+=num
	}
	return .Ready
}
