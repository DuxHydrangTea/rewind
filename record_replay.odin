package main

import "core:fmt"
import "core:hash"
import "core:os"
import rl "vendor:raylib"

// Explicit, bounded packet: fixed 40-byte little-endian header, then one byte
// per simulated Play tick. No paths, code, image assets or raw structs in it.
RT_HEAD :: 40
RT_LIMIT :: 144_000
RT_LAN1_HASH :: u64(0x173879cad38ddc62)
RT_MAGIC :: u32(0x31505752) // RWP1
RT_ABI :: u8(1)
RT_CUE_RESET :: u8(0x40)
RT_Tape :: struct {
	n, active: int,
	stage, mode: u8,
	start:f32,
	verify,version:u64,
	valid, overflow, practice:bool,
	data:[]u8,
}

rt_u32 :: proc(data:[]u8,o:int,v:u32) {
	for i in 0..<4 { data[o+i]=u8(v>>u32(i*8)) }
}

rt_u64 :: proc(data:[]u8,o:int,v:u64) {
	for i in 0..<8 { data[o+i]=u8(v>>u64(i*8)) }
}

rt_get32 :: proc(data:[]u8,o:int) -> (x:u32) {
	for i in 0..<4 { x|=u32(data[o+i])<<u32(i*8) }
	return
}

rt_get64 :: proc(data:[]u8,o:int) -> (x:u64) {
	for i in 0..<8 { x|=u64(data[o+i])<<u64(i*8) }
	return
}

rec_encode :: proc(c:Controls) -> u8 {
	axis:=u8(0)
	if c.axis<0 { axis=1 }
	if c.axis>0 { axis=2 }
	return axis | (u8(c.jump)<<2) | (u8(c.held)<<3) | (u8(c.push)<<4) | (u8(c.action)<<5)
}

rec_valid_word :: proc(b:u8) -> bool { return b&0xc0==0 && b&3!=3 }

rec_decode :: proc(b:u8) -> Controls {
	axis:=f32(0)
	if b&3==1 { axis=-1 }
	if b&3==2 { axis=1 }
	return {axis=axis,jump=b&4!=0,held=b&8!=0,push=b&16!=0,action=b&32!=0}
}

// Source bytes are embedded in the binary, never read from user files at
// playback. Any change in implemented levels or simulation rejects old tapes.
rec_sim_checksum :: proc() -> u64 {
	h:=hash.fnv64a(#load("config.odin"))
	h=hash.fnv64a(#load("game.odin"),h)
	h=hash.fnv64a(#load("level.odin"),h)
	h=hash.fnv64a(#load("corpse.odin"),h)
	h=hash.fnv64a(#load("player.odin"),h)
	h=hash.fnv64a(#load("puzzles.odin"),h)
	return hash.fnv64a(#load("rewind.odin"),h)
}

rt_state_hash :: proc(g:^Game) -> u64 {
	// Pose, momentum, elapsed phase, remaining lives, level/checkpoint, route,
	// and all placed echoes. Not camera/screen state or animation timers.
	floats:=[4]f32{g.hero.body.x,g.hero.body.y,g.hero.vy,g.time}
	data:=[12]i32{i32(g.stage),i32(g.difficulty),i32(g.ticks),i32(g.lives),
		i32(g.serial),i32(g.level.checkpoint),i32(g.rewinds),i32(g.beacon_returns),
		i32(g.route_high),i32(g.count),i32(g.mode),i32(g.hero.ground)}
	buf:[64]u8
	for i in 0..<len(data) { rt_u32(buf[:],i*4,u32(data[i])) }
	for i in 0..<len(floats) { rt_u32(buf[:],(len(data)+i)*4,transmute(u32)floats[i]) }
	h:=hash.fnv64a(buf[:])
	for e in g.bodies[:g.count] {
		rt_u32(buf[:],0,transmute(u32)e.box.x)
		rt_u32(buf[:],4,transmute(u32)e.box.y)
		rt_u32(buf[:],8,u32(e.number))
		h=hash.fnv64a(buf[:12],h)
	}
	return h
}

record_input :: proc(r:^Run_Recorder,g:^Game,c:Controls) {
	if r==nil || g.mode!=.Play { return }
	rn_input(r,g)
	t:=&r.tape
	t.active+=1
	if t.data==nil { t.data=make([]u8,RT_LIMIT) }
	if t.n>=len(t.data) { t.overflow=true; return }
	t.data[t.n]=rec_encode(c)
	t.n+=1
}

record_practice_reset :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil || !r.practice || g.mode!=.Play { return }
	t:=&r.tape
	if t.data==nil { t.data=make([]u8,RT_LIMIT) }
	if t.n>=len(t.data) { t.overflow=true; return }
	t.data[t.n]=RT_CUE_RESET
	t.n+=1
}

rt_begin :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	t.n,t.stage,t.mode,t.start=0,u8(g.stage),u8(g.difficulty),g.time
	t.valid,t.overflow,t.practice,t.active=false,false,g.practice,0
	t.version=rec_sim_checksum()
}

rt_finish :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	t.valid=!t.overflow && t.active>0 && t.active==g.ticks && g.mode==.Review
	t.verify=rt_state_hash(g)
}

rt_header :: proc(t:^RT_Tape) -> [RT_HEAD]u8 {
	h:[RT_HEAD]u8
	rt_u32(h[:],0,RT_MAGIC)
	h[4],h[5],h[6],h[7]=t.stage,t.mode,RT_ABI,u8(t.practice)
	rt_u64(h[:],8,t.version if t.version!=0 else rec_sim_checksum())
	rt_u32(h[:],16,transmute(u32)t.start)
	rt_u32(h[:],20,u32(t.n))
	rt_u64(h[:],24,t.verify)
	rt_u64(h[:],32,hash.fnv64a(t.data[:t.n],hash.fnv64a(h[:32])))
	return h
}

rt_export :: proc(r:^Run_Recorder) -> string {
	t:=&r.tape
	if !t.valid { return "NO FINISHED REPLAY AVAILABLE" }
	dir:=rs_profile_dir(t.practice)
	defer delete(dir)
	if dir=="" { return "REPLAY EXPORT DISABLED" }
	savedir:=fmt.aprintf("%s/replays",dir)
	defer delete(savedir)
	if e:=os.mkdir_all(savedir,{.Read_User,.Write_User,.Execute_User}); e!=nil && e!=.Exist { return "REPLAY DIRECTORY NOT WRITABLE" }
	h:=rt_header(t)
	for i in 1..=99 {
		name:=fmt.tprintf("room-%d-%d-%016x-%02d.rewind",t.stage+1,t.mode,t.verify,i)
		path:=fmt.aprintf("%s/%s",savedir,name)
		defer delete(path)
		f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
		if e==.Exist { continue }
		if e!=nil { return "REPLAY FILE NOT WRITABLE" }
		a,e1:=os.write(f,h[:])
		b,e2:=os.write(f,t.data[:t.n])
		e3:=os.close(f)
		if a!=RT_HEAD || b!=t.n || e1!=nil || e2!=nil || e3!=nil {
			os.remove(path)
			return "REPLAY EXPORT FAILED"
		}
		fmt.println("Replay saved:",path)
		return "REPLAY SAVED / SEE TERMINAL FOR PATH"
	}
	return "TOO MANY COPIES FOR THIS RUN"
}

rt_load :: proc(path:string,t:^RT_Tape) -> string {
	t.valid=false
	info,e:=os.lstat(path,context.allocator)
	if e!=nil { return "cannot read replay file" }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<=RT_HEAD || info.size>RT_HEAD+RT_LIMIT { return "not a regular bounded replay" }
	f,open_err:=os.open(path,{.Read,.Non_Blocking})
	if open_err!=nil { return "cannot open replay file" }
	defer os.close(f)
	fi,ferr:=os.fstat(f,context.allocator)
	if ferr!=nil { return "cannot read replay metadata" }
	defer os.file_info_delete(fi,context.allocator)
	if fi.type!=.Regular || !os.same_file(info,fi) || fi.size!=info.size { return "file changed while opening" }
	h:[RT_HEAD]u8
	_,err:=os.read_full(f,h[:])
	if err!=nil || rt_get32(h[:],0)!=RT_MAGIC || h[6]!=RT_ABI || h[7]>1 { return "unknown replay format" }
	if h[4]>=ROOM_COUNT || h[5]>=3 { return "unknown room or difficulty" }
	n:=int(rt_get32(h[:],20))
	start:=transmute(f32)rt_get32(h[:],16)
	if n<=0 || n>RT_LIMIT || i64(n+RT_HEAD)!=fi.size || !(start>=0 && start<=86400*7) { return "invalid replay bounds" }
	if len(t.data)<n { delete(t.data); t.data=make([]u8,n) }
	_,err=os.read_full(f,t.data[:n])
	if err!=nil || hash.fnv64a(t.data[:n],hash.fnv64a(h[:32]))!=rt_get64(h[:],32) { return "replay integrity check failed" }
	t.practice=h[7]==1
	t.active=0
	for byte in t.data[:n] {
		if t.practice && byte==RT_CUE_RESET { continue }
		if !rec_valid_word(byte) { return "invalid input word" }
		t.active+=1
	}
	if t.active<=0 { return "no play frames in replay" }
	t.version=rt_get64(h[:],8)
	if t.version!=rec_sim_checksum() && t.version!=RT_LAN1_HASH { return "different room or simulation version" }
	t.stage,t.mode,t.n,t.start,t.verify=h[4],h[5],n,start,rt_get64(h[:],24)
	t.valid=true
	return ""
}

rt_start_room :: proc(t:^RT_Tape,g:^Game) {
	g^=Game{time=t.start,difficulty=Difficulty(t.mode),practice=t.practice}
	load_room(g,int(t.stage))
	assert(g.rec==nil)
}

rt_replay_verify :: proc(t:^RT_Tape) -> bool { return rt_run(t,nil) }

record_review_input :: proc(r:^Run_Recorder) {
	if r==nil || !r.showcase { return }
	if rc_panel_input(r) { return }
	if rl.IsKeyPressed(.F5) {
		r.notes.show=!r.notes.show
		r.elapsed=0
	}
	if rl.IsKeyPressed(.F6) {
		r.notes.show=true
		r.notes.export_label=rt_export(r)
	}
	if !r.notes.show { return }
	if rl.IsKeyPressed(.F9) { r.notes.export_label=rc_export_csv(r) }
	if rl.IsKeyPressed(.F10) {
		if r.stage==3 { rc_compare_open(r) }
		else { r.notes.export_label="ROUTE TIMELINES AVAILABLE IN ROOM 4" }
	}
	delta:=int(rl.IsKeyPressed(.DOWN))-int(rl.IsKeyPressed(.UP))
	r.notes.selected=clamp(r.notes.selected+delta,0,max(0,int(r.notes.report.splits_n)-1))
	if rl.IsKeyPressed(.F8) {
		a,ok:=rc_split_end(&r.notes.report,r.notes.selected)
		if !ok || !rc_open(r,&r.tape,a,.Closed) { r.notes.export_label="NO MATCHING REPLAY FOR THIS SPLIT" }
	}
}

replay_file_entry :: proc(args:[]string, visual:bool) {
	if len(args)!=3 { fmt.eprintln("Usage: ghost_ledger --replay FILE (or --verify-replay FILE)"); os.exit(2) }
	t:=new(RT_Tape)
	defer free(t)
	defer delete(t.data)
	err:=rt_load(args[2],t)
	if err!="" { fmt.eprintln("Replay rejected:",err); os.exit(2) }
	if visual { rt_view(t); return }
	if !rt_replay_verify(t) { fmt.eprintln("Replay rejected: simulation does not reach its stated finish"); os.exit(2) }
	fmt.println("Verified replay / room",t.stage+1,"/",t.n,"frames /",t.active,"active ticks / no profile changes")
	fmt.printf("REPLAY_DIGEST %016x\n",t.verify)
}
