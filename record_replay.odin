package main

import "core:fmt"
import "core:hash"
import "core:os"
import rl "vendor:raylib"

// Explicit, bounded packet: fixed 40-byte little-endian header, then one byte
// per simulated Play tick. No paths, code, image assets or raw structs in it.
RT_HEAD :: 40
RT_LIMIT :: 144_000
RT_MAGIC :: u32(0x31505752) // RWP1
RT_ABI :: u8(1)
RT_Tape :: struct {
	n: int,
	stage, mode: u8,
	start:f32,
	verify:u64,
	valid, overflow:bool,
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
	if r.practice { return }
	t:=&r.tape
	if t.data==nil { t.data=make([]u8,RT_LIMIT) }
	if t.n>=len(t.data) { t.overflow=true; return }
	t.data[t.n]=rec_encode(c)
	t.n+=1
}

rt_begin :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	t.n,t.stage,t.mode,t.start=0,u8(g.stage),u8(g.difficulty),g.time
	t.valid,t.overflow=false,false
}

rt_finish :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	t.valid=!r.practice && !t.overflow && t.n>0 && t.n==g.ticks && g.mode==.Review
	t.verify=rt_state_hash(g)
}

rt_header :: proc(t:^RT_Tape) -> [RT_HEAD]u8 {
	h:[RT_HEAD]u8
	rt_u32(h[:],0,RT_MAGIC)
	h[4],h[5],h[6]=t.stage,t.mode,RT_ABI
	rt_u64(h[:],8,rec_sim_checksum())
	rt_u32(h[:],16,transmute(u32)t.start)
	rt_u32(h[:],20,u32(t.n))
	rt_u64(h[:],24,t.verify)
	rt_u64(h[:],32,hash.fnv64a(t.data[:t.n],hash.fnv64a(h[:32])))
	return h
}

rt_export :: proc(r:^Run_Recorder) -> string {
	t:=&r.tape
	if !t.valid || r.practice { return "NO CAMPAIGN REPLAY AVAILABLE" }
	dir:=rec_directory()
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
	if err!=nil || rt_get32(h[:],0)!=RT_MAGIC || h[6]!=RT_ABI || h[7]!=0 { return "unknown replay format" }
	if h[4]>=ROOM_COUNT || h[5]>=3 { return "unknown room or difficulty" }
	n:=int(rt_get32(h[:],20))
	start:=transmute(f32)rt_get32(h[:],16)
	if n<=0 || n>RT_LIMIT || i64(n+RT_HEAD)!=fi.size || !(start>=0 && start<=86400*7) { return "invalid replay bounds" }
	if len(t.data)<n { delete(t.data); t.data=make([]u8,n) }
	_,err=os.read_full(f,t.data[:n])
	if err!=nil || hash.fnv64a(t.data[:n],hash.fnv64a(h[:32]))!=rt_get64(h[:],32) { return "replay integrity check failed" }
	for byte in t.data[:n] { if !rec_valid_word(byte) { return "invalid input word" } }
	if rt_get64(h[:],8)!=rec_sim_checksum() { return "different room or simulation version" }
	t.stage,t.mode,t.n,t.start,t.verify=h[4],h[5],n,start,rt_get64(h[:],24)
	t.valid=true
	return ""
}

rt_start_room :: proc(t:^RT_Tape,g:^Game) {
	g^=Game{time=t.start,difficulty=Difficulty(t.mode)}
	load_room(g,int(t.stage))
	assert(g.rec==nil)
}

rt_replay_verify :: proc(t:^RT_Tape) -> bool {
	g:Game
	rt_start_room(t,&g)
	for i in 0..<t.n {
		if g.mode==.Rewinding { finish_rewind(&g) }
		if g.mode!=.Play { return false }
		step(&g,rec_decode(t.data[i]))
	}
	return g.mode==.Review && rt_state_hash(&g)==t.verify && g.rec==nil
}

record_review_input :: proc(r:^Run_Recorder) {
	if r==nil || !r.showcase { return }
	if rl.IsKeyPressed(.F5) {
		r.notes.show=!r.notes.show
		r.elapsed=0
	}
	if rl.IsKeyPressed(.F6) {
		r.notes.show=true
		r.notes.export_label=rt_export(r)
	}
}

replay_file_entry :: proc(args:[]string, visual:bool) {
	if len(args)!=3 { fmt.eprintln("Usage: ghost_ledger --replay FILE (or --verify-replay FILE)"); os.exit(2) }
	t:=new(RT_Tape)
	defer free(t)
	defer delete(t.data)
	err:=rt_load(args[2],t)
	if err!="" { fmt.eprintln("Replay rejected:",err); os.exit(2) }
	if !rt_replay_verify(t) { fmt.eprintln("Replay rejected: simulation does not reach its stated finish"); os.exit(2) }
	fmt.println("Verified replay / room",t.stage+1,"/",t.n,"active ticks / no profile changes")
	if visual { rt_view(t) }
}

rt_view :: proc(t:^RT_Tape) {
	rl.SetConfigFlags({.WINDOW_RESIZABLE,.MSAA_4X_HINT})
	rl.InitWindow(W,H,"REWIND / OFFLINE REPLAY")
	defer rl.CloseWindow()
	if !rl.IsWindowReady() { return }
	ui_frame_init()
	defer ui_frame_close()
	rl.SetTargetFPS(60)
	g:Game
	rt_start_room(t,&g)
	accum:f32
	i:=0
	paused:=false
	for !rl.WindowShouldClose() {
		_, keys:=ui_controls(&g,false)
		if keys.confirm && i==t.n { rt_start_room(t,&g); i=0 }
		if rl.IsKeyPressed(.P) { paused=!paused }
		if keys.skip && g.mode==.Rewinding { finish_rewind(&g) }
		if !paused { accum+=min(rl.GetFrameTime(),0.1) }
		for accum>=STEP {
			accum-=STEP
			if g.mode==.Rewinding { step(&g,{}); continue }
			if i>=t.n || g.mode!=.Play { break }
			step(&g,rec_decode(t.data[i]))
			i+=1
		}
		rt_draw_view(&g,i,t.n,paused)
	}
}

rt_draw_view :: proc(g:^Game, frame,total:int, paused:bool) {
	ui_frame_begin()
	defer ui_frame_end()
	rl.ClearBackground(INK)
	draw_scenery(g.time,g.scroll,g.stage)
	world(g)
	block(0,0,W,83,alpha(INK,233))
	label("OFFLINE REPLAY",34,29,2.5,TEAL)
	center_text("VIEW ONLY / NO SAVE CHANGES",W/2,32,1.8,LIGHT)
	buf:[80]u8
	position:=fmt.bprintf(buf[:],"%.2f / %.2f S",f32(frame)*STEP,f32(total)*STEP)
	label(position,1002,32,1.9,GOLD)
	block(0,79,W*f32(frame)/f32(max(total,1)),4,TEAL)
	block(0,H-49,W,49,alpha(INK,230))
	controls:="P / PAUSE       ENTER / SKIP REWIND       ESC / CLOSE"
	if paused { controls="PAUSED       P / RESUME       ESC / CLOSE" }
	if frame==total { controls="FINISH VERIFIED       ENTER / WATCH AGAIN       ESC / CLOSE" }
	center_text(controls,W/2,H-33,1.9,LIGHT)
}
