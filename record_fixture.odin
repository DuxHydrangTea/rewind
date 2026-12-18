package main

import "core:fmt"
import "core:os"

// Explicit file only; exclusive creation keeps an existing artifact intact.
rt_write_tape :: proc(t:^RT_Tape,path:string) -> os.Error {
	if t==nil || !t.valid || t.n<=0 || t.n>len(t.data) || (t.challenge.id>0 && !t.challenge.outcome.passed) { return .Invalid_Argument }
	h:=rt_header(t)
	f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
	if e!=nil { return e }
	a,e1:=os.write(f,h[:])
	meta_ok:=true
	if t.challenge.id>0 {
		m:=rch_encode_meta(&t.challenge)
		x,er:=os.write(f,m[:])
		y,er2:=os.write(f,t.challenge.board[:t.challenge.board_n])
		meta_ok=x==RCH_META && y==t.challenge.board_n && er==nil && er2==nil
	} else if t.cable_id>0 {
		n,err:=os.write(f,t.cable_meta[:])
		meta_ok=n==RL_META && err==nil
	} else if t.rhythm_id>0 {
		n,err:=os.write(f,t.rhythm_meta[:])
		meta_ok=n==RR_META && err==nil
	}
	b,e2:=os.write(f,t.data[:t.n])
	e3:=os.close(f)
	if a!=RT_HEAD || b!=t.n || e1!=nil || e2!=nil || e3!=nil || !meta_ok {
		os.remove(path)
		return .Short_Write
	}
	return nil
}

replay_fixture_entry :: proc(args:[]string) {
	if len(args)!=3 && !(len(args)==4 && args[3]=="high") {
		fmt.eprintln("Usage: ghost_ledger --fixture-replay FILE [high]")
		os.exit(2)
	}
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=Game{rec=r}
	rn_clear_check(r,&g,len(args)==4)
	assert(rt_replay_verify(&r.tape))
	if e:=rt_write_tape(&r.tape,args[2]); e!=nil {
		fmt.eprintln("Fixture could not be saved:",e); os.exit(2)
	}
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}

challenge_fixture_entry :: proc(args:[]string) {
	id:=201
	if len(args)==4 {
		if args[3]=="201" { id=201 }
		else if args[3]=="202" { id=202 }
		else if args[3]=="203" { id=203 }
		else { fmt.eprintln("Expected challenge 201, 202 or 203"); os.exit(2) }
	} else if len(args)!=3 {
		fmt.eprintln("Usage: ghost_ledger --fixture-challenge FILE [201|202|203]")
		os.exit(2)
	}
	r:=new(Run_Recorder)
	defer free(r)
	defer run_close(r)
	g:=new(Game)
	defer free(g)
	g.rec=r
	assert(launch_challenge(g,id))
	if id==201 {
		for _ in 0..<3250 {
			if g.mode==.Review { break }
			step(g,high_navigator(g))
		}
	} else { wind_walkthrough(g,g.wind_id) }
	if !r.tape.challenge.outcome.passed || !rt_replay_verify(&r.tape) {
		fmt.eprintln("Challenge fixture did not produce a passing replay")
		os.exit(2)
	}
	if e:=rt_write_tape(&r.tape,args[2]); e!=nil {
		fmt.eprintln("Challenge fixture could not be saved:",e)
		os.exit(2)
	}
	fmt.printf("REPLAY_DIGEST %016x\n",r.tape.verify)
}
