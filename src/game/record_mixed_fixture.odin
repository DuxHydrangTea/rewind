package game

import "core:fmt"
import "core:os"
import "core:strconv"

lien_khu_record_actual :: proc(g:^Game,r:^Run_Recorder,s:^Pack_Session,index:int,alternate:=false) -> bool {
	lien_khu_pack(&s.layout)
	if !pk_identity_ok(&s.layout,index) || r.persist { return false }
	for i in 0..<index { s.cleared[i]=true } // disposable proof selection only
	s.allow_saves,s.district=false,true
	g.rec=r
	return pack_launch_room(g,s,index,false) && lien_khu_walkthrough(g,index,alternate) &&
		g.mode==.Review && r.tape.valid && g.pack!=nil && g.pack.portal
}

lien_khu_replay_fixture_entry :: proc(args:[]string) {
	room:=4
	if len(args)==4 && len(args[3])==1 {
		n,ok:=strconv.parse_int(args[3])
		if !ok || n<1 || n>PACK_ROOMS { lien_khu_replay_fixture_fail(); return }
		room=n
	} else if len(args)!=3 { lien_khu_replay_fixture_fail(); return }
	// Fixture playback may otherwise fetch camera settings from the live save.
	ui_settings_state,ui_settings_loaded=ui_default_settings(),true
	g:=new(Game)
	defer free(g)
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	s:=new(Pack_Session)
	defer free(s)
	if !lien_khu_record_actual(g,r,s,room-1) || !pk_write_replay(&r.tape,args[2]) {
		fmt.eprintln("Could not write a verified mixed replay to a new file.")
		os.exit(2)
	}
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}

lien_khu_replay_fixture_fail :: proc() {
	fmt.eprintln("Usage: ghost_ledger --fixture-lien-khu-replay FILE [1..7]")
	os.exit(2)
}
