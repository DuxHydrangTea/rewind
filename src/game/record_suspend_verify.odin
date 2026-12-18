package game

import "core:fmt"
import "core:mem"

// Independently prove that resuming from a real echo-bearing prefix does
// not change player input boundaries, progression or the native final tape.
verify_suspend_resume_recorder :: proc() {
	a,b:=new(Game),new(Game)
	defer free(a)
	defer free(b)
	live,again:=new(Run_Recorder),new(Run_Recorder)
	defer free(live)
	defer free(again)
	defer run_close(live)
	defer run_close(again)
	a.rec,a.time=live,1.375
	load_room(a,3)
	for _ in 0..<4000 {
		step(a,navigator(a))
		if a.mode==.Rewinding { break }
		assert(a.mode==.Play)
	}
	assert(a.mode==.Rewinding && a.serial==1 && a.count==1)
	finish_rewind(a)
	for _ in 0..<11 { step(a,navigator(a)) }
	assert(a.mode==.Play && a.serial==1)
	a.mode=.Pause
	packet:=suspend_build(a)
	defer delete(packet)
	assert(len(packet)>SUSPEND_HEAD)
	a.mode=.Play
	before:=live.tape.n

	// Previous profile-scoped journal/PB are preserved on hydrate, not
	// replaced by the temporary recorder that regenerated the prefix.
	again.unlocked=4
	b.unlocked=3
	again.best[3][0].ticks=9999
	again.notes.levels[3][0].falls[0][0]=3
	b.rec=again
	assert(suspend_restore(packet,b,again))
	assert(again.unlocked==4 && again.best[3][0].ticks==9999 && again.notes.levels[3][0].falls[0][0]==3)
	assert(again.current==live.current && again.tape.n==before && again.tape.active==before &&
	       !again.tape.valid && !again.notes.finished && !again.showcase)
	assert(a.hero==b.hero && a.history==b.history && a.bodies==b.bodies && a.rewinds==b.rewinds)

	for _ in 0..<8000 {
		if a.mode==.Review { break }
		c:=navigator(a)
		replay_step(a,c)
		replay_step(b,c)
		assert(a.mode==b.mode && a.hero==b.hero && a.bodies==b.bodies && a.ticks==b.ticks)
	}
	assert(a.mode==.Review && b.mode==.Review && a.finished_run && b.finished_run && a.serial==2)
	x,y:=&live.tape,&again.tape
	assert(x.valid && y.valid && x.n==y.n && x.n>before && x.start==y.start && x.verify==y.verify &&
	       mem.compare(x.data[:x.n],y.data[:y.n])==0 && rt_replay_verify(x) && rt_replay_verify(y))
	assert(again.best[3][0].ticks==again.current.ticks && again.unlocked==5)

	// A hostile packet can claim all genuine inputs through the portal and
	// recompute its checksum and state fields, but cannot be resumed as an
	// unfinished run or award progression from reconstruction.
	forged:=make([]byte,SUSPEND_HEAD+x.n)
	defer delete(forged)
	copy(forged[:SUSPEND_HEAD],packet[:SUSPEND_HEAD])
	copy(forged[SUSPEND_HEAD:],x.data[:x.n])
	rt_u32(forged,8,u32(x.n))
	rt_u64(forged,32,suspend_digest(a))
	rt_u32(forged,40,u32(a.lives))
	rt_u32(forged,44,u32(a.serial))
	rt_u32(forged,48,u32(a.level.checkpoint))
	rt_u32(forged,52,transmute(u32)a.scroll)
	rt_u32(forged,56,transmute(u32)a.camera_look)
	rt_u64(forged,72,suspend_packet_checksum(forged))
	parsed:Suspend_Meta
	assert(suspend_header(forged,.Standard,&parsed)==.Ready)
	assert(suspend_open_packet(forged,.Standard,nil)==.Corrupt)
	blank:=new(Run_Recorder)
	defer free(blank)
	defer run_close(blank)
	target:=Game{difficulty=.Standard,rec=blank,mode=.Menu}
	assert(!suspend_restore(packet,&target,blank))
	assert(target.mode==.Menu && target.unlocked==0 && blank.unlocked==0)
	// With that room already available, the fake terminal still cannot
	// bypass native in-progress verification or touch the local profile.
	target.unlocked,blank.unlocked=3,4
	assert(!suspend_restore(forged,&target,blank))
	assert(target.mode==.Menu && target.unlocked==3 && blank.unlocked==4 &&
	       blank.best[3][0].ticks==0 && !blank.tape.valid)
	fmt.printf("PASS suspend recorder #12–13: %d preserved / %d total inputs, real portal only, terminal %016x\n",before,x.n,x.verify)
}
