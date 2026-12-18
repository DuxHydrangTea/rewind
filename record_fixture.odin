package main

import "core:fmt"
import "core:os"

// Explicit file only; exclusive creation keeps an existing artifact intact.
rt_write_tape :: proc(t:^RT_Tape,path:string) -> os.Error {
	if t==nil || !t.valid || t.n<=0 || t.n>len(t.data) { return .Invalid_Argument }
	h:=rt_header(t)
	f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
	if e!=nil { return e }
	a,e1:=os.write(f,h[:])
	b,e2:=os.write(f,t.data[:t.n])
	e3:=os.close(f)
	if a!=RT_HEAD || b!=t.n || e1!=nil || e2!=nil || e3!=nil {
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
