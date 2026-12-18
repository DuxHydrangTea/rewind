package game

// Publish only the reconstructed *unfinished current run*. The caller has
// already validated the input prefix in a private simulation. Never copy the
// temporary recorder's unlocks, PBs, heat-map totals or persistence settings.
suspend_adopt :: proc(r,scratch:^Run_Recorder,stage:int) -> bool {
	if r==nil || scratch==nil || r==scratch || stage<0 || stage>=ROOM_COUNT ||
	   scratch.stage!=stage || scratch.mode<0 || scratch.mode>=3 ||
	   scratch.practice || rec_station_scope(scratch) || scratch.persist ||
	   scratch.showcase || scratch.notes.finished || scratch.tape.valid ||
	   scratch.tape.overflow || scratch.tape.practice || scratch.tape.pack!=nil ||
	   scratch.tape.challenge.id!=0 || scratch.tape.stage!=u8(stage) ||
	   scratch.tape.mode!=u8(scratch.mode) || scratch.tape.n<0 ||
	   scratch.tape.n>len(scratch.tape.data) || scratch.tape.n!=scratch.tape.active {
		return false
	}
	rc_panel_close(r)
	delete(r.tape.data)
	r.tape,scratch.tape=scratch.tape,RT_Tape{}
	r.stage,r.mode,r.practice,r.wind_id,r.water_id,r.rhythm_id,r.cable_id,r.trace_id=stage,scratch.mode,false,0,0,0,0,0
	r.current,r.rolling,r.placed,r.cut=scratch.current,scratch.rolling,scratch.placed,scratch.cut
	r.level,r.high_power=scratch.level,scratch.high_power
	r.flags,r.elapsed,r.showcase,r.improved,r.review_block=0,0,false,false,false

	n,from:=&r.notes,&scratch.notes
	kept:=&n.levels[stage][scratch.mode]
	n.report,n.baseline,n.previous,n.alternative=from.report,kept.best,kept.last,{}
	n.seen,n.active,n.split_started,n.turn_notice=from.seen,from.active,from.split_started,from.turn_notice
	n.current_checkpoint,n.selected=from.current_checkpoint,0
	n.awaiting_return,n.show,n.finished,n.export_label=from.awaiting_return,false,false,""
	return true
}
