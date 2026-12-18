package game

import "core:fmt"
import "core:os"
import "core:time"

suspend_cli :: proc(args:[]string) {
	arg:=args[1]
	if arg=="--verify-suspend" && len(args)==2 { verify_suspend_core(); return }
	if arg=="--verify-suspend-auto" && len(args)==3 { verify_suspend_autosave(args[2]); return }
	if arg=="--fixture-suspend-interrupt" && len(args)==4 {
		if verify_suspend_interrupt(args[2],args[3]) { return }
		fmt.eprintln("Refused disposable interruption fixture.")
		os.exit(2)
	}
	if arg=="--fixture-suspend" && (len(args)==3 || len(args)==4) {
		room:=2
		if len(args)==4 {
			if args[3]=="1" { room=0 }
			else if args[3]!="3" { fmt.eprintln("Choose fixture room 1 or 3."); os.exit(2) }
		}
		if suspend_fixture(args[2],room) { return }
		fmt.eprintln("Refused fixture: choose a new file.")
		os.exit(2)
	}
	if arg=="--verify-suspend" && len(args)==4 {
		m:Difficulty
		switch args[3] {
		case "standard": m=.Standard
		case "assist": m=.Assist
		case "hard": m=.Hard
		case: fmt.eprintln("Refused: select standard, assist or hard."); os.exit(2)
		}
		found:=ss_read_leaf(args[2],m)
		if found.status!=.Ready { fmt.eprintln("Refused suspend:",found.status); os.exit(2) }
		info:=found.meta
		delete(found.bytes)
		fmt.printf("SUSPEND_DIGEST %016x / room %d / %d ticks / %d lives\n",info.digest,info.stage+1,info.ticks,info.lives)
		return
	}
	fmt.eprintln("Use --verify-suspend [FILE MODE] or --fixture-suspend FILE.")
	os.exit(2)
}

suspend_fixture :: proc(path:string,stage:int) -> bool {
	g:Game
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g.rec,g.time=r,1.375
	load_room(&g,stage)
	for _ in 0..<880 {
		if g.mode==.Rewinding { finish_rewind(&g) }
		if g.mode==.Play { step(&g,{}) }
	}
	p:=suspend_build(&g)
	defer delete(p)
	if len(p)<=SUSPEND_HEAD { return false }
	f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
	if e!=nil { return false }
	n,w:=os.write(f,p)
	c:=os.close(f)
	if n!=len(p) || w!=nil || c!=nil { os.remove(path); return false }
	fmt.printf("SUSPEND_DIGEST %016x\n",rt_get64(p,32))
	return true
}

// Explicit test entry only: caller gives a pre-existing, disposable root with
// a fixture marker; never autoconfigures or uses the real default profile.
verify_suspend_interrupt :: proc(profile,which:string) -> bool {
	if len(profile)<8 || profile[:5]!="/tmp/" || which!="seed" && which!="stage" && which!="stop" && which!="retry" { return false }
	m:=ss_leaf_state(fmt.tprintf("%s/lab-token",profile))
	if m!=.Ready || os.set_env("REWIND_SAVE_DIR",profile)!=nil { return false }
	g:Game
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g.rec=r
	load_room(&g,0)
	n:=24 if which=="seed" else 180 if which=="stage" else 1040
	for _ in 0..<n { step(&g,{}) }
	p:=suspend_build(&g)
	defer delete(p)
	if which=="stop" {
		return suspend_write(.Standard,p,false,suspend_interruption_boundary)
	}
	if !suspend_write(.Standard,p) { return false }
	fmt.printf("SUSPEND_DIGEST %016x\n",rt_get64(p,32))
	return true
}

suspend_interruption_boundary :: proc() {
	fmt.println("WRITTEN_AND_FSYNCED_BEFORE_RENAME")
	time.sleep(30*time.Second)
}
