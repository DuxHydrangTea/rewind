package main

import "core:fmt"
import "core:hash"
import "core:os"

RCH_MAGIC :: u32(0x31435752) // RWC1; RWP1/RWS1 layouts remain byte-for-byte.
RCH_META :: 64
RCH_BOARD_CAP :: 8192
RCH_WORKSHOP :: 299
RCH_Stamp :: struct {
	id, scope, room:int,
	layout,board_hash:u64,
	rules:Challenge_Rules,
	outcome:Challenge_Outcome,
	board_n:int,
	board:[RCH_BOARD_CAP]u8,
}
rch_id_ok :: proc(id:int) -> bool { return (id>=201 && id<=203) || id==RCH_WORKSHOP }
rch_rules_ok :: proc(r:Challenge_Rules) -> bool {
	return r.max_echoes>=-1 && r.max_echoes<=RT_LIMIT &&
		r.max_jumps>=-1 && r.max_jumps<=RT_LIMIT && r.max_ticks>=-1 && r.max_ticks<=RT_LIMIT
}
rch_scalar :: proc(h:u64,n:u32) -> u64 {
	buf:[4]byte
	rt_u32(buf[:],0,n)
	return hash.fnv64a(buf[:],h)
}
rch_engine :: proc() -> u64 {
	h:=hash.fnv64a(#load("devices.odin"),rec_sim_checksum())
	h=hash.fnv64a(#load("station_rooms.odin"),h)
	h=hash.fnv64a(#load("editor_checks.odin"),h)
	return hash.fnv64a(#load("challenge.odin"),h)
}
rch_scope :: proc(g:^Game) -> (int,int) {
	if g.editor_room>0 { return 3,RCH_WORKSHOP }
	if g.wind_id>0 { return 2,100+g.wind_id }
	return 1,g.stage+1
}
rch_key :: proc(z:^RCH_Stamp) -> u64 {
	buf:[32]byte
	rt_u32(buf[:],0,u32(z.id))
	rt_u32(buf[:],4,u32(z.scope))
	rt_u32(buf[:],8,u32(z.room))
	rt_u64(buf[:],12,z.layout)
	rt_u64(buf[:],20,challenge_rules_hash(z.rules))
	board:=mem_board_key(z.board_hash)
	return hash.fnv64a(board[:],hash.fnv64a(buf[:28]))
}
mem_board_key :: proc(h:u64) -> [8]u8 {
	x:[8]u8
	rt_u64(x[:],0,h)
	return x
}
rch_flags :: proc(a:Challenge_Outcome) -> u8 {
	return u8(a.reached) | u8(a.passed)<<1 | u8(a.echo_ok)<<2 |
		u8(a.jump_ok)<<3 | u8(a.time_ok)<<4 | u8(a.beacon_ok)<<5
}
rch_outcome :: proc(z:^RCH_Stamp,a:Challenge_Outcome) -> bool {
	if a.echoes<0 || a.jumps<0 || a.ticks<0 || a.beacons<0 ||
		a.echoes>RT_LIMIT || a.jumps>RT_LIMIT || a.ticks>RT_LIMIT || a.beacons>RT_LIMIT { return false }
	cond:=z.rules
	echo:=cond.max_echoes<0 || a.echoes<=cond.max_echoes
	jump:=cond.max_jumps<0 || a.jumps<=cond.max_jumps
	clock:=cond.max_ticks<0 || a.ticks<=cond.max_ticks
	beacon:=!cond.no_beacon || a.beacons==0
	return a.echo_ok==echo && a.jump_ok==jump && a.time_ok==clock && a.beacon_ok==beacon &&
		a.passed==(a.reached && echo && jump && clock && beacon) &&
		a.echoes<=a.ticks && a.jumps<=a.ticks && a.beacons<=a.ticks
}
rch_challenge_hash :: proc(g:^Game,seed:u64) -> u64 {
	a:=challenge_outcome(g)
	h:=rch_scalar(seed,u32(g.challenge.id))
	h=rch_scalar(h,u32(rch_flags(a)))
	for n in ([4]int{a.echoes,a.jumps,a.ticks,a.beacons}) { h=rch_scalar(h,u32(n)) }
	return h
}
rch_encode_meta :: proc(z:^RCH_Stamp) -> [RCH_META]u8 {
	m:[RCH_META]u8
	rt_u64(m[:],0,z.layout)
	rt_u64(m[:],8,challenge_rules_hash(z.rules))
	rt_u32(m[:],16,u32(z.board_n))
	for x,i in ([3]int{z.rules.max_echoes,z.rules.max_jumps,z.rules.max_ticks}) { rt_u32(m[:],20+4*i,u32(x)) }
	m[32],m[33],m[34]=u8(z.rules.no_beacon),rch_flags(z.outcome),u8(z.scope)
	rt_u32(m[:],36,u32(z.room))
	for x,i in ([4]int{z.outcome.echoes,z.outcome.jumps,z.outcome.ticks,z.outcome.beacons}) { rt_u32(m[:],40+4*i,u32(x)) }
	rt_u64(m[:],56,z.board_hash)
	return m
}
rch_decode_meta :: proc(z:^RCH_Stamp,m:[]u8,id:int) -> bool {
	if len(m)!=RCH_META || !rch_id_ok(id) || m[32]>1 || m[33]>63 ||
		m[35]!=0 { return false }
	z.id,z.layout,z.board_n,z.scope,z.room=id,rt_get64(m,0),int(rt_get32(m,16)),int(m[34]),int(rt_get32(m,36))
	if z.board_n>RCH_BOARD_CAP || z.layout==0 || z.scope<1 || z.scope>3 { return false }
	z.board_hash=rt_get64(m,56)
	if id==RCH_WORKSHOP {
		if z.scope!=3 || z.room!=RCH_WORKSHOP || z.board_n==0 || z.board_hash==0 { return false }
	} else if z.scope>2 || z.board_n!=0 || z.board_hash!=0 { return false }
	if z.scope==1 && (z.room<1 || z.room>ROOM_COUNT) { return false }
	if z.scope==2 && (z.room<101 || z.room>100+RT_WIND_COUNT) { return false }
	z.rules=Challenge_Rules{int(i32(rt_get32(m,20))),int(i32(rt_get32(m,24))),int(i32(rt_get32(m,28))),m[32]==1}
	if !rch_rules_ok(z.rules) || rt_get64(m,8)!=challenge_rules_hash(z.rules) { return false }
	f:=m[33]
	z.outcome=Challenge_Outcome{reached=f&1!=0,passed=f&2!=0,echo_ok=f&4!=0,jump_ok=f&8!=0,time_ok=f&16!=0,beacon_ok=f&32!=0,
		echoes=int(rt_get32(m,40)),jumps=int(rt_get32(m,44)),ticks=int(rt_get32(m,48)),beacons=int(rt_get32(m,52))}
	return z.outcome.passed && rch_outcome(z,z.outcome)
}
rch_launch :: proc(t:^RT_Tape,g:^Game) -> bool {
	z:=&t.challenge
	if !rch_id_ok(z.id) || !rch_rules_ok(z.rules) || t.mode>=3 { return false }
	g^=Game{difficulty=Difficulty(t.mode),practice=true}
	if z.id==RCH_WORKSHOP {
		layout,ok:=editor_challenge_from_bytes(g,z.board[:z.board_n])
		g.difficulty=Difficulty(t.mode)
		if !ok || layout!=z.board_hash || !challenge_attach(g,z.id,z.rules) { return false }
	} else {
		if !launch_challenge(g,z.id) || g.challenge.rules!=z.rules { return false }
	}
	origin,room:=rch_scope(g)
	return origin==z.scope && room==z.room && g.challenge.id==z.id && g.challenge.layout==z.layout && g.time==0 && g.rec==nil
}
rch_load :: proc(f:^os.File,size:i64,h:[]u8,t:^RT_Tape) -> string {
	if h[5]>=3 || h[6]!=RT_ABI || h[7]!=1 || rt_get32(h,16)!=0 { return "invalid challenge header" }
	id:=200+int(h[4])
	n:=int(rt_get32(h,20))
	if !rch_id_ok(id) || n<=0 || n>RT_LIMIT { return "invalid challenge ID or input bounds" }
	if rt_get64(h,8)!=rch_engine() { return "unsupported challenge simulation version" }
	m:[RCH_META]byte
	_,err:=os.read_full(f,m[:])
	z:=&t.challenge
	if err!=nil || !rch_decode_meta(z,m[:],id) || i64(RT_HEAD+RCH_META+z.board_n+n)!=size {
		return "invalid challenge layout, rules, result or size"
	}
	if z.outcome.ticks!=n { return "claimed challenge time conflicts with inputs" }
	if z.board_n>0 {
		_,err=os.read_full(f,z.board[:z.board_n])
		if err!=nil { return "truncated workshop layout" }
	}
	if len(t.data)<n { delete(t.data); t.data=make([]u8,n) }
	_,err=os.read_full(f,t.data[:n])
	fingerprint:=hash.fnv64a(h[:32])
	fingerprint=hash.fnv64a(m[:],fingerprint)
	fingerprint=hash.fnv64a(z.board[:z.board_n],fingerprint)
	if err!=nil || rt_get64(h,32)!=hash.fnv64a(t.data[:n],fingerprint) { return "challenge integrity check failed" }
	for c in t.data[:n] { if !rec_valid_word(c) { return "invalid challenge input word" } }
	t.wind_id,t.stage,t.mode,t.n,t.active,t.start=0,0,h[5],n,n,0
	t.version,t.verify,t.practice=rt_get64(h,8),rt_get64(h,24),true
	g:=new(Game)
	defer free(g)
	if !rch_launch(t,g) { return "challenge room layout or rules do not match" }
	t.valid=true
	return ""
}
rch_header :: proc(t:^RT_Tape) -> [RT_HEAD]u8 {
	h:[RT_HEAD]u8
	z:=&t.challenge
	rt_u32(h[:],0,RCH_MAGIC)
	h[4],h[5],h[6],h[7]=u8(z.id-200),t.mode,RT_ABI,1
	rt_u64(h[:],8,t.version)
	rt_u32(h[:],20,u32(t.n))
	rt_u64(h[:],24,t.verify)
	meta:=rch_encode_meta(z)
	key:=hash.fnv64a(meta[:],hash.fnv64a(h[:32]))
	key=hash.fnv64a(z.board[:z.board_n],key)
	rt_u64(h[:],32,hash.fnv64a(t.data[:t.n],key))
	return h
}
rch_heading :: proc(z:^RCH_Stamp) -> string {
	room:="WORKSHOP" if z.scope==3 else "GA GIO" if z.scope==2 else "CAMPAIGN"
	return fmt.tprintf("CHALLENGE %d / %s %d",z.id,room,z.room)
}
