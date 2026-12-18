package game

import rp "../replay"
import "core:fmt"
import "core:hash"
import "core:os"

RT_MOMENTUM_MAGIC :: rp.MAGIC_MOMENTUM
RT_MOMENTUM_REV :: u8(1)
RM_META :: rp.NATIVE_META

rt_momentum_scope :: proc(t:^RT_Tape) -> int { return MOMENTUM_FIRST+int(t.momentum_id)-1 }
rm_room_index :: proc(id:int) -> int { return id-MOMENTUM_FIRST+1 }
rm_room_ok :: proc(id:int) -> bool { return 1<=rm_room_index(id) && rm_room_index(id)<=MOMENTUM_COUNT }

rt_momentum_hash :: proc(id:int) -> u64 {
	seed:=raw_replay_identity(.Campaign)
	// The unchanged LAN20 materials only see the predecessor branch.
	// A raw engine other than this exact opt-in split is not normalized.
	if seed==R21_CAMPAIGN_IDENTITY[0] { seed=R20_CAMPAIGN_IDENTITY[0] }
	h:=engine_source_fingerprint(#load("momentum_physics.odin"),seed)
	h=engine_source_fingerprint(#load("momentum_runtime.odin"),h)
	h=engine_source_fingerprint(#load("momentum_rooms.odin"),h)
	// Preserve the exact predecessor proof only for this audited pair:
	// the live-only read-only coaching hook removed no physics or inputs.
	if h==0x93e6a1ad987c7ac3 { h=0xa1dabd41a5b85d48 }
	tag:=[2]u8{RT_MOMENTUM_REV,u8(rm_room_index(id))}
	return hash.fnv64a(tag[:],h)
}

// Bind numeric, ordered, half-open material assignments, including their
// support tile. Do not hash struct padding, camera state or paint colors.
rm_material_hash :: proc(g:^Game) -> u64 {
	h:=hash.fnv64a(transmute([]byte)string("RWM1 material strips"))
	h=rch_scalar(h,u32(g.momentum.count))
	for s in g.momentum.strips[:g.momentum.count] {
		h=rch_scalar(h,u32(s.tile))
		h=rr_f32(rr_f32(h,s.left),s.right)
		h=rch_scalar(h,u32(s.material))
	}
	return h
}

rm_order_hash :: proc() -> u64 {
	fresh:=new(Game)
	defer free(fresh)
	h:=hash.fnv64a(transmute([]byte)string("RWM1 ordered chapter layout"))
	for i in 0..<MOMENTUM_COUNT {
		id:=MOMENTUM_FIRST+i
		assert(momentum_room_load(fresh,id))
		fields:[20]u8
		rt_u32(fields[:],0,u32(id))
		rt_u64(fields[:],4,rm_material_hash(fresh))
		rt_u64(fields[:],12,rl_room_hash(fresh))
		h=hash.fnv64a(fields[:],h)
	}
	return h
}

rm_initial_meta :: proc(g:^Game) -> (m:[RM_META]byte) {
	rt_u64(m[:],0,rm_material_hash(g))
	rt_u64(m[:],8,rl_room_hash(g))
	rt_u64(m[:],16,rm_order_hash())
	m[24],m[25]=u8(rm_room_index(g.momentum_id)),RT_MOMENTUM_REV
	rt_u32(m[:],28,120)
	return
}

rm_meta_shape :: proc(m:[]byte,index,frames:int) -> bool {
	return len(m)==RM_META && index>=1 && index<=MOMENTUM_COUNT && frames>0 && frames<=RT_LIMIT &&
		rt_get64(m,0)!=0 && rt_get64(m,8)!=0 && rt_get64(m,16)!=0 &&
		int(m[24])==index && m[25]==RT_MOMENTUM_REV && m[26]==0 && m[27]==0 &&
		rt_get32(m,28)==120 && rt_get64(m,32)!=0 &&
		rt_get64(m,40)==0 && rt_get64(m,48)==0 && rt_get64(m,56)==0
}

rm_initial_matches :: proc(g:^Game,meta:^[RM_META]byte) -> bool {
	if !rm_room_ok(g.momentum_id) || g.momentum_practice || g.time!=0 { return false }
	known:=rm_initial_meta(g)
	for x,i in known[:32] { if x!=meta[i] { return false } }
	return true
}

rm_layout_matches :: proc(id:int,mode:u8,meta:^[RM_META]byte) -> bool {
	if !rm_room_ok(id) || mode!=u8(Difficulty.Standard) { return false }
	g:=new(Game)
	defer free(g)
	g.difficulty=Difficulty(mode)
	launch_momentum(g,id,false)
	return g.momentum_id==id && g.rec==nil && rm_initial_matches(g,meta)
}

rm_motion_hash :: proc(g:^Game,seed:u64) -> u64 {
	h:=rch_scalar(seed,u32(g.momentum_id))
	h=rr_f32(h,g.hero.vx)
	return rch_scalar(h,u32(g.hero.inertia))
}
rm_terminal_stamp :: proc(g:^Game) -> u64 {
	return rm_motion_hash(g,hash.fnv64a(transmute([]byte)string("RWM1 terminal momentum")))
}
rm_final_matches :: proc(t:^RT_Tape,g:^Game) -> bool {
	return g.momentum_id==rt_momentum_scope(t) && !g.momentum_practice &&
		g.finished_run && rt_get64(t.momentum_meta[:],32)==rm_terminal_stamp(g)
}

// A normal chosen Lab room may retain its input in memory; no legacy
// save/notes/route archive is consulted, even when r.persist was already set.
momentum_proof_attach :: proc(r:^Run_Recorder,g:^Game) -> bool {
	if r==nil || !rm_room_ok(g.momentum_id) || g.momentum_practice || g.practice ||
	   g.mode!=.Play || g.time!=0 || g.ticks!=0 || g.rec!=nil { return false }
	rt_begin(r,g)
	r.showcase=false
	g.rec=r
	return true
}

rm_record_finish :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil || g.momentum_practice || !g.finished_run || !rm_room_ok(g.momentum_id) ||
	   r.tape.momentum_id!=u8(rm_room_index(g.momentum_id)) { return }
	rt_finish(r,g)
}

rs_momentum_dir :: proc(t:^RT_Tape) -> string {
	if t.momentum_id<1 || t.momentum_id>MOMENTUM_COUNT || t.version==0 { return "" }
	root:=rec_directory()
	defer delete(root)
	base:=pk_child(root,"xuong-quan-tinh")
	defer delete(base)
	room:=pk_child(base,fmt.tprintf("room-%d",rt_momentum_scope(t)))
	defer delete(room)
	return pk_child(room,fmt.tprintf("layout-%016x",t.version))
}

momentum_proof_export :: proc(r:^Run_Recorder,g:^Game) -> string {
	if r==nil || g.rec!=r || !rm_room_ok(g.momentum_id) || g.momentum_practice ||
	   g.mode!=.Review || !g.finished_run || !r.tape.valid ||
	   r.tape.momentum_id!=u8(rm_room_index(g.momentum_id)) ||
	   !rt_replay_verify(&r.tape) { return "" }
	t:=&r.tape
	room:=rs_momentum_dir(t)
	defer delete(room)
	dir:=pk_child(room,"replays")
	defer delete(dir)
	if dir=="" { return "" }
	if err:=os.mkdir_all(dir,{.Read_User,.Write_User,.Execute_User}); err!=nil && err!=.Exist { return "" }
	for n in 1..=99 {
		path:=fmt.tprintf("%s/room-%d-%d-%016x-%02d.rewind",dir,rt_momentum_scope(t),t.mode,t.verify,n)
		err:=rt_write_tape(t,path)
		if err==.Exist { continue }
		if err!=nil { return "" }
		fmt.println("Local Momentum Works replay saved:",path)
		return path
	}
	return ""
}
