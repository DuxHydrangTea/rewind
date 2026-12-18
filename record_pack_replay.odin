package main

import "core:crypto/sha2"
import "core:fmt"
import "core:hash"
import "core:os"

// RPR1 is a replay, not the RPK1 manifest. No titles, layout payload,
// personal data or paths: the player supplies the exact pack separately.
PK_REPLAY_MAGIC :: u32(0x31525052)
PK_REPLAY_ABI :: u8(1)
PK_HEAD :: 112
PK_Header :: [PK_HEAD]byte
PK_Tape_Context :: struct {
	layout:^Pack_Layout, // borrowed, immutable while this tape is in use
	index:int,
	playback:^Pack_Session, // exclusively disposable, never the live session
}

pk_context_close :: proc(p:^PK_Tape_Context) {
	if p!=nil && p.playback!=nil { free(p.playback); p.playback=nil }
}

pk_engine :: proc() -> u64 {
	h:=hash.fnv64a(#load("pack.odin"),rch_engine())
	h=hash.fnv64a(#load("water.odin"),h)
	h=hash.fnv64a(#load("rhythm.odin"),h)
	return hash.fnv64a(#load("pack_file.odin"),h)
}

pk_version_ok :: proc(v:u64) -> bool { return v==pk_engine() || v==RT_LAN8_PACK_HASH || v==RT_LAN10_PACK_HASH }

pk_hex :: proc(key:[32]byte) -> (out:[64]byte) {
	alphabet:="0123456789abcdef"
	for b,i in key { out[2*i],out[2*i+1]=alphabet[b>>4],alphabet[b&15] }
	return
}

pk_identity_ok :: proc(l:^Pack_Layout,index:int) -> bool {
	return l!=nil && l.count>0 && l.count<=len(l.rooms) && index>=0 && index<l.count &&
		l.identity!=([32]byte{})
}

pk_terminal_hash :: proc(g:^Game,seed:u64) -> u64 {
	s:=g.pack
	if !pk_identity_ok(&s.layout,s.index) { return 0 }
	room:=&s.layout.rooms[s.index]
	a:=&s.last
	b:[44]byte
	rt_u64(b[:],0,editor_checksum(&room.board))
	rt_u64(b[:],8,challenge_rules_hash(room.meta.rules))
	for v,i in ([6]u32{u32(s.index),u32(s.layout.count),u32(a.echoes),u32(a.jumps),u32(a.ticks),u32(a.beacons)}) {
		rt_u32(b[:],16+i*4,v)
	}
	rt_u32(b[:],40,u32(rch_flags(a^)))
	h:=hash.fnv64a(b[:],hash.fnv64a(s.layout.identity[:],seed))
	if g.water.layout.basin_count>0 { h=rt_tide_finish_hash(g,h) }
	if g.rhythm.layout.group_count>0 { h=rt_rhythm_finish_hash(g,h) }
	if g.devices.layout.crumble_count>0 || g.devices.layout.belt_count>0 { h=rt_wind_finish_hash(g,h) }
	return h
}

pk_digest :: proc(h,inputs:[]byte) -> (d:[32]byte) {
	c:sha2.Context_256
	sha2.init_256(&c)
	sha2.update(&c,h[:80])
	sha2.update(&c,inputs)
	sha2.final(&c,d[:])
	return
}

pk_header :: proc(t:^RT_Tape) -> (h:PK_Header) {
	p:=t.pack
	l:=p.layout
	r:=&l.rooms[p.index]
	rt_u32(h[:],0,PK_REPLAY_MAGIC)
	h[4],h[5],h[6],h[7]=PK_REPLAY_ABI,u8(p.index),u8(l.count),t.mode
	copy(h[8:40],l.identity[:])
	rt_u64(h[:],40,editor_checksum(&r.board))
	rt_u64(h[:],48,challenge_rules_hash(r.meta.rules))
	rt_u64(h[:],56,t.version)
	rt_u32(h[:],64,u32(t.n))
	rt_u64(h[:],72,t.verify)
	d:=pk_digest(h[:],t.data[:t.n])
	copy(h[80:],d[:])
	return
}

// Fixed bounds, scope, order, selected geometry/rules, and executable
// fingerprint are checked before reading or allocating the input tape.
pk_parse_header :: proc(h:^PK_Header,size:i64,t:^RT_Tape,p:^PK_Tape_Context) -> string {
	t.valid=false
	if rt_get32(h[:],0)!=PK_REPLAY_MAGIC || h[4]!=PK_REPLAY_ABI || h[7]>=3 ||
		rt_get32(h[:],68)!=0 { return "invalid or unsupported pack replay header" }
	index,n:=int(h[5]),int(rt_get32(h[:],64))
	if n<1 || n>RT_LIMIT || size!=i64(PK_HEAD+n) { return "invalid pack replay length" }
	if p==nil || !pk_identity_ok(p.layout,index) || int(h[6])!=p.layout.count {
		return "pack room index or count does not match"
	}
	for b,i in p.layout.identity { if h[8+i]!=b { return "pack identity or room order does not match" } }
	room:=&p.layout.rooms[index]
	if rt_get64(h[:],40)!=editor_checksum(&room.board) ||
		rt_get64(h[:],48)!=challenge_rules_hash(room.meta.rules) { return "pack room layout or rules do not match" }
	v:=rt_get64(h[:],56)
	if !pk_version_ok(v) { return "pack simulation version does not match" }
	p.index=index
	t.stage,t.wind_id,t.water_id,t.rhythm_id,t.cable_id,t.challenge.id=0,0,0,0,0,0
	t.mode,t.n,t.active,t.start,t.version,t.verify=h[7],n,n,0,v,rt_get64(h[:],72)
	t.practice,t.pack=false,p
	return ""
}

pk_probe :: proc(path:string,t:^RT_Tape,p:^PK_Tape_Context,h:^PK_Header) -> string {
	f,size,err:=rt_open_file(path)
	if err!="" { return err }
	defer os.close(f)
	if _,e:=os.read_full(f,h[:]); e!=nil { return "truncated pack replay header" }
	return pk_parse_header(h,size,t,p)
}

pk_load :: proc(path:string,t:^RT_Tape,p:^PK_Tape_Context,expected:^PK_Header=nil) -> string {
	t.valid=false
	f,size,err:=rt_open_file(path)
	if err!="" { return err }
	defer os.close(f)
	h:PK_Header
	if _,e:=os.read_full(f,h[:]); e!=nil { return "truncated pack replay header" }
	if expected!=nil && h!=expected^ { return "selected pack replay changed; preview it again" }
	if problem:=pk_parse_header(&h,size,t,p); problem!="" { return problem }
	if len(t.data)<t.n { delete(t.data); t.data=make([]byte,t.n) }
	if _,e:=os.read_full(f,t.data[:t.n]); e!=nil { return "truncated pack input tape" }
	d:=pk_digest(h[:],t.data[:t.n])
	for b,i in d { if b!=h[80+i] { return "pack input checksum does not match" } }
	for word in t.data[:t.n] { if !rec_valid_word(word) { return "invalid pack input word" } }
	info,e:=os.fstat(f,context.allocator)
	if e!=nil { return "cannot recheck pack replay length" }
	defer os.file_info_delete(info,context.allocator)
	if info.size!=size { return "pack replay length changed" }
	t.valid=true
	return ""
}

pk_start_replay :: proc(t:^RT_Tape,g:^Game) {
	p:=t.pack
	if p==nil || !pk_identity_ok(p.layout,p.index) { g^=Game{mode=.Over}; return }
	if p.playback==nil { p.playback=new(Pack_Session) }
	s:=p.playback
	s^={}
	s.layout=p.layout^
	// Only to select the encoded room inside a private playback context.
	for i in 0..<p.index { s.cleared[i]=true }
	g^=Game{difficulty=Difficulty(t.mode)}
	if !pack_launch_room(g,s,p.index,false) { g^=Game{mode=.Over} }
}

pk_final_matches :: proc(t:^RT_Tape,g:^Game) -> bool {
	p:=t.pack
	s:=g.pack
	return s!=nil && p.playback==s && s.index==p.index && s.layout.identity==p.layout.identity &&
		!s.allow_saves && !s.practice && s.portal && s.last.reached && s.last.ticks==t.n
}

pk_write_replay :: proc(t:^RT_Tape,path:string) -> bool {
	if t==nil || !t.valid || t.pack==nil || t.n<1 || t.n>RT_LIMIT || len(t.data)<t.n { return false }
	h:=pk_header(t)
	f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
	if e!=nil { return false }
	a,e1:=os.write(f,h[:])
	b,e2:=os.write(f,t.data[:t.n])
	e3,e4:=os.sync(f),os.close(f)
	if a!=PK_HEAD || b!=t.n || e1!=nil || e2!=nil || e3!=nil || e4!=nil {
		os.remove(path)
		return false
	}
	return true
}

pack_replay_entry :: proc(args:[]string,visual:bool) {
	if len(args)!=4 {
		fmt.eprintln("Usage: ghost_ledger --pack-replay TAPE PACK (or --verify-pack-replay TAPE PACK; use --sample for the bundled pack)")
		os.exit(2)
	}
	// Native simulation may consult camera-only preferences. This explicit
	// view never reads or writes a real profile, including bookmark settings.
	ui_settings_state=ui_default_settings()
	ui_settings_loaded=true
	layout:=new(Pack_Layout)
	defer free(layout)
	if args[3]=="--sample" { sample_pack(layout) }
	else if !pack_read_file(args[3],layout) { fmt.eprintln("Pack replay rejected: invalid pack file"); os.exit(2) }
	p:=PK_Tape_Context{layout=layout}
	defer pk_context_close(&p)
	t:=new(RT_Tape)
	defer free(t)
	defer delete(t.data)
	if visual {
		h:PK_Header
		if problem:=pk_probe(args[2],t,&p,&h); problem!="" {
			fmt.eprintln("Pack replay rejected:",problem); os.exit(2)
		}
		rt_view(t,args[2],nil,&h)
		return
	}
	if problem:=pk_load(args[2],t,&p); problem!="" { fmt.eprintln("Pack replay rejected:",problem); os.exit(2) }
	final:=new(Game)
	defer free(final)
	if !rt_run(t,nil,final) { fmt.eprintln("Pack replay rejected: exact room result does not reconstruct"); os.exit(2) }
	key:=pk_hex(layout.identity)
	fmt.printf("Verified local pack %s / room %d / %d inputs / optional goals %s / no profile changes\nREPLAY_DIGEST %016x\n",
		string(key[:]),p.index+1,t.n,"met" if final.pack.last.passed else "missed",t.verify)
}
