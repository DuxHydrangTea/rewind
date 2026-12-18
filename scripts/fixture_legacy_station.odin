package main

import "core:fmt"

// Copied only into the archived lan-3 source for compatibility tests.
// Its actual shipping writer, physics and room designer produce the tape.
write_legacy_station :: proc() {
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=Game{rec=r}
	launch_wind(&g,7)
	wind_walkthrough(&g,7)
	assert(rt_replay_verify(&r.tape))
	assert(rt_export(r)=="REPLAY SAVED / SEE TERMINAL FOR PATH")
	fmt.printf("OLD_STATION_DIGEST %016x\n",r.tape.verify)
}
