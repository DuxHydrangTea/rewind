package game

// This layer never changes the campaign physics or recorded input packet.
// A bookmark belongs to the current practice session and lives in RAM.
Training_Kind :: enum {None, Turn, Ferry, Echo}
Training_Notice :: enum {None, Marked, Unstable, No_Mark, Reset}
TRAINING_COUNT :: 3
TRAIN_LEFT :: f32(92)
TRAIN_RIGHT :: f32(202)

Training :: struct {
	bookmark:^Game,
	kind:Training_Kind,
	notice:Training_Notice,
	marked,picker,slow,sandbox:bool,
	attempt_open,ferry_used,echo_used,jumped_right,mark_ferry,mark_echo:bool,
	attempts,landings,deaths:int,
	takeoff_x,peak_x,notice_time:f32,
}

training_init :: proc(t:^Training) { t.bookmark=new(Game) }
training_close :: proc(t:^Training) { free(t.bookmark) }

training_clean :: proc(t:^Training) {
	mark,slow:=t.bookmark,t.slow
	t^={bookmark=mark,slow=slow}
}

training_regular :: proc(g:^Game) -> bool {
	return g.practice && g.pack==nil && g.editor_room==0 && g.annex_id==0 && g.remix_id==0 && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.trace_id==0 && g.challenge.id==0
}

training_frame_time :: proc(g:^Game,t:^Training,dt:f32) -> f32 {
	// Only active physics uses half wall time. Rewind animation is still
	// <=0.75 seconds (plus optional safe transfer) at either training speed.
	return dt*0.5 if t.slow && training_regular(g) && g.mode==.Play else dt
}

training_standing :: proc(g:^Game) -> bool {
	p:=g.hero
	if p.ground<0 || !past_clear(g,p) || hazard_kind(g,p.body)!=.None { return false }
	boxes:=room_solids(g)
	if p.ground>=len(boxes) { return false }
	b:=boxes[p.ground]
	probe:=p.body
	probe.y+=0.25
	return overlap(probe,b) && abs(p.body.y+p.body.height-b.y)<0.55
}

training_notice :: proc(t:^Training,id:Training_Notice) {
	t.notice,t.notice_time=id,2.5
}

training_tag :: proc(g:^Game,t:^Training) -> bool {
	if !training_regular(g) || g.mode!=.Play { return false }
	if !training_standing(g) {
		training_notice(t,.Unstable)
		return false
	}
	t.bookmark^=g^
	t.bookmark.rec=nil
	t.marked,t.mark_ferry,t.mark_echo=true,t.ferry_used,t.echo_used
	training_notice(t,.Marked)
	return true
}

training_reset_tag :: proc(g:^Game,t:^Training) -> bool {
	if !training_regular(g) || g.mode!=.Play { return false }
	if !t.marked || g.stage!=t.bookmark.stage || g.checkpoint_drill!=t.bookmark.checkpoint_drill {
		training_notice(t,.No_Mark)
		return false
	}
	// Run recording follows a continuous timeline; a restored bookmark
	// switches this take to an explicitly labelled sandbox, not a false PB.
	g^=t.bookmark^
	t.sandbox,t.attempt_open=true,false
	t.jumped_right,t.ferry_used,t.echo_used=false,t.mark_ferry,t.mark_echo
	training_notice(t,.Reset)
	return true
}

training_start :: proc(g:^Game,t:^Training,kind:Training_Kind) {
	training_clean(t)
	t.kind=kind
	g.rec=nil
	g.practice=true
	g.time=0
	stage:=2 if kind==.Ferry else 0
	load_room(g,stage)
	if kind==.Turn {
		g.level={}
		g.level.high_ferry=-1
		build(&g.level, []Row{{0,556,385,0,0,1},{564,495,304,0,0,0}})
		// Decorative far bank is not the objective. Land inside the
		// illuminated strip after changing direction in the same jump.
		spawn(g)
	}
	g.level.portal={-380,-380}
}

training_step :: proc(g:^Game,t:^Training,cmd:Controls) {
	if !training_regular(g) || g.mode!=.Play { step(g,cmd); return }
	was_ground:=g.hero.ground
	was_x:=g.hero.body.x
	serial:=g.serial
	step(g,cmd)
	if g.serial!=serial {
		t.deaths+=1
		t.attempt_open=false
		return
	}
	if g.mode!=.Play && g.mode!=.Review { return }
	x:=g.hero.body.x
	if was_ground>=0 && g.hero.ground==GROUND_AIR {
		t.attempts+=1
		t.attempt_open=true
		t.takeoff_x,t.peak_x=was_x,x
		t.jumped_right=cmd.jump || g.hero.vy<0
	}
	if t.attempt_open && g.hero.ground==GROUND_AIR { t.peak_x=max(t.peak_x,x) }
	landing:=t.attempt_open && was_ground==GROUND_AIR && training_standing(g)
	if landing { t.landings+=1; t.attempt_open=false }
	if t.kind==.Ferry && g.hero.ground==1 { t.ferry_used=true }
	if t.kind==.Echo && g.hero.ground>=ECHO_BASE && g.hero.ground<ECHO_BASE+g.count {
		t.echo_used=true
	}
	done:=false
	#partial switch t.kind {
	case .Turn:
		done=landing && g.hero.ground==0 && t.jumped_right && t.peak_x-t.takeoff_x>=25 &&
		     t.peak_x-x>=25 && x+PW/2>=TRAIN_LEFT && x+PW/2<=TRAIN_RIGHT
	case .Ferry: done=t.ferry_used && g.hero.ground==2 && training_standing(g)
	case .Echo: done=t.echo_used && g.count>0 && g.hero.ground==1 && training_standing(g)
	}
	if done { g.mode=.Won }
}
