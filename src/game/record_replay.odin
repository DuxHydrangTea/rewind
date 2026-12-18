package game

import rp "../replay"

import "core:fmt"
import "core:hash"
import "core:os"
import rl "vendor:raylib"

// Explicit, bounded packet: fixed 40-byte little-endian header, then one byte
// per simulated Play tick. No paths, code, image assets or raw structs in it.
RT_HEAD :: rp.NATIVE_HEAD
RT_LIMIT :: rp.MAX_WORDS
RT_LAN1_HASH :: u64(0x173879cad38ddc62)
RT_LAN2_HASH :: u64(0x498fce164051bb27)
RT_LAN3_HASH :: u64(0x849d28f3790f7245)
RT_LAN3_STATION_SEED :: u64(0x9173ff9cc6c1dff6)
RT_LAN4_HASH :: u64(0xb691a986922fd596)
RT_LAN4_STATION_SEED :: u64(0x77c53f416762c9e1)
RT_LAN4_CHALLENGE_HASH :: u64(0xc2510fa69dfa97e6)
RT_LAN6_HASH :: u64(0x49cba8bf1e8667ec) // lan-5/lan-6 exact shared engine
RT_LAN6_STATION_SEED :: u64(0x36d979246e8b8813)
RT_LAN6_CHALLENGE_HASH :: u64(0xe4af694ca77519b2)
RT_LAN7_HASH :: u64(0x4053aa119b975402)
RT_LAN7_WIND_SEED :: u64(0x2cd62f5cf58cc835)
RT_LAN7_CHALLENGE_HASH :: u64(0xb28dc3caf3fe3224)
RT_LAN7_TIDE_SEED :: u64(0x4ef8d85058d4b4be)
RT_LAN8_HASH :: u64(0x2887852a10997f9c)
RT_LAN8_WIND_SEED :: u64(0x0fa7d14eeee5fa03)
RT_LAN8_CHALLENGE_HASH :: u64(0xb3c7f09791436b0a)
RT_LAN8_TIDE_SEED :: u64(0xf201e5e9372a5098)
RT_LAN8_PACK_HASH :: u64(0xf1244f970806d12b)
RT_LAN10_HASH :: u64(0x3b584e60640f7b57) // exact shared by lan-9/lan-10
RT_LAN10_WIND_SEED :: u64(0xeb53b0e56a086b13)
RT_LAN10_CHALLENGE_HASH :: u64(0x8787a81ea6746e46)
RT_LAN10_TIDE_SEED :: u64(0xe0d85a78d8623a8b)
RT_LAN10_RHYTHM_SEED :: u64(0x05de10790112b956)
RT_LAN10_PACK_HASH :: u64(0x522f6167de608d41)
RT_MAGIC :: rp.MAGIC_CAMPAIGN
RT_ABI :: rp.ABI
RT_CUE_RESET :: rp.CUE_RESET
RT_Tape :: struct {
	n, active: int,
	stage, mode, wind_id, water_id, rhythm_id, cable_id, trace_id, momentum_id, ferry_id: u8,
	cable_meta:[RL_META]byte,
	trace_meta:[RD_META]byte,
	momentum_meta:[RM_META]byte,
	ferry_meta:[RF_META]byte,
	rhythm_meta:[RR_META]byte,
	start:f32,
	verify,version:u64,
	valid, overflow, practice:bool,
	data:[]u8,
	challenge:RCH_Stamp,
	pack:^PK_Tape_Context,
}

// Local aliases also serve other game-only codecs (suspend, Workshop).
rt_u32 :: rp.put_u32
rt_u64 :: rp.put_u64
rt_get32 :: rp.get_u32
rt_get64 :: rp.get_u64
rec_valid_word :: rp.valid_word

rec_encode :: proc(c:Controls) -> u8 {
	return rp.encode_word(c.axis,c.jump,c.held,c.push,c.action)
}

rec_decode :: proc(b:u8) -> Controls {
	c:=rp.decode_word(b)
	return {c.axis,c.jump,c.held,c.push,c.action,0}
}

// Source bytes are embedded in the binary, never read from user files at
// playback. Any change in implemented levels or simulation rejects old tapes.
rec_sim_checksum :: proc() -> u64 { return replay_identity(.Campaign) }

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
	if g.wind_id>0 { h=rt_wind_finish_hash(g,h) }
	if g.water_id>0 { h=rt_tide_finish_hash(g,h) }
	if g.rhythm_id>0 { h=rt_rhythm_finish_hash(g,h) }
	if g.cable_id>0 || g.cable.event_seq>0 { h=rt_cable_finish_hash(g,h) }
	if g.trace_id>0 { h=rd_finish_hash(g,h) }
	if g.momentum_id>0 { h=rm_motion_hash(g,h) }
	if g.ferry_id>0 { h=rf_game_hash(g,h) }
	if g.pack!=nil { h=pk_terminal_hash(g,h) }
	return rch_challenge_hash(g,h) if g.challenge.id>0 else h
}

record_input :: proc(r:^Run_Recorder,g:^Game,c:Controls) {
	if r==nil || g.mode!=.Play || g.rhythm_practice || g.cable_practice || g.trace_practice { return }
	if g.ferry_id>0 {
		if !g.ferry_practice && r.tape.ferry_id==u8(rf_room_index(g.ferry_id)) { rt_record_word(&r.tape,c) }
		return
	}
	if g.momentum_id>0 {
		if !g.momentum_practice && r.tape.momentum_id==u8(rm_room_index(g.momentum_id)) { rt_record_word(&r.tape,c) }
		return
	}
	if g.rhythm_id>0 { rr_capture(&r.rhythm_proof,g) }
	if g.pack!=nil {
		if r.tape.pack!=nil && !g.pack.practice { rt_record_word(&r.tape,c) }
		return
	}
	if g.challenge.id==0 {
		rn_input(r,g)
		if rec_station_scope(r) { rec_sample(&r.current,g.hero) }
	}
	rt_record_word(&r.tape,c)
}

rt_record_word :: proc(t:^RT_Tape,c:Controls) {
	t.active+=1
	if t.data==nil { t.data=make([]u8,RT_LIMIT) }
	if t.n>=len(t.data) { t.overflow=true; return }
	word:=rec_encode(c)
	if t.ferry_id>0 {
		if c.dock>3 { t.overflow=true; return }
		word|=c.dock<<6
		if !rp.ferry_word(word,t.mode,t.ferry_meta[36]) { t.overflow=true; return }
	}
	t.data[t.n]=word
	t.n+=1
}

record_practice_reset :: proc(r:^Run_Recorder,g:^Game) {
	if r==nil || !rt_has_reset(&r.tape) || g.mode!=.Play { return }
	t:=&r.tape
	if t.data==nil { t.data=make([]u8,RT_LIMIT) }
	if t.n>=len(t.data) { t.overflow=true; return }
	t.data[t.n]=RT_CUE_RESET
	t.n+=1
}

rt_begin :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	t.pack=nil
	t.challenge.id=0
	t.challenge.board_n,t.challenge.board_hash=0,0
	t.n,t.stage,t.mode,t.start,t.wind_id,t.water_id,t.rhythm_id,t.cable_id=0,u8(g.stage),u8(g.difficulty),g.time,
		u8(g.wind_id),u8(g.water_id),u8(g.rhythm_id),u8(g.cable_id)
	t.valid,t.overflow,t.practice,t.active=false,false,g.practice,0
	t.trace_id=u8(g.trace_id)
	t.momentum_id,t.ferry_id=0,0
	t.rhythm_meta,t.cable_meta,t.trace_meta,t.momentum_meta,t.ferry_meta={},{},{},{},{}
	if rf_room_ok(g.ferry_id) {
		t.ferry_id=u8(rf_room_index(g.ferry_id))
		t.mode=u8(g.ferry_mode)
		t.ferry_meta=rf_initial_meta(g)
		t.version=rt_ferry_hash()
		return
	}
	if rm_room_ok(g.momentum_id) {
		t.momentum_id=u8(rm_room_index(g.momentum_id))
		t.momentum_meta=rm_initial_meta(g)
		t.version=rt_momentum_hash(g.momentum_id)
		return
	}
	if g.rhythm_id>0 { t.rhythm_meta=rr_meta(g) }
	if g.cable_id>0 { t.cable_meta=rl_initial_meta(g) }
	if g.trace_id>0 { t.trace_meta=rd_initial_meta(g) }
	t.version=rt_trace_hash(g.trace_id) if g.trace_id>0 else rt_cable_hash(g.cable_id) if g.cable_id>0 else rt_rhythm_hash(g.rhythm_id) if g.rhythm_id>0 else rt_tide_hash(g.water_id) if g.water_id>0 else rt_station_hash(g.wind_id) if g.wind_id>0 else rec_sim_checksum()
}

rt_finish :: proc(r:^Run_Recorder,g:^Game) {
	t:=&r.tape
	t.valid=!t.overflow && t.active>0 && t.active==g.ticks && g.mode==.Review
	if g.cable_id>0 { rl_finish_meta(t,g) }
	if g.trace_id>0 { rd_finish_meta(t,g) }
	if g.momentum_id>0 { rt_u64(t.momentum_meta[:],32,rm_terminal_stamp(g)) }
	if g.ferry_id>0 { rt_u64(t.ferry_meta[:],16,rf_terminal_stamp(g)) }
	t.verify=rt_state_hash(g)
}

rt_header :: proc(t:^RT_Tape) -> [RT_HEAD]u8 {
	if t.challenge.id>0 { return rch_header(t) }
	if t.ferry_id>0 {
		return rp.native_header(RT_FERRY_MAGIC,t.ferry_id,t.mode,t.practice,t.version,t.start,t.verify,
			t.ferry_meta[:],nil,t.data[:t.n])
	}
	if t.momentum_id>0 {
		return rp.native_header(RT_MOMENTUM_MAGIC,t.momentum_id,t.mode,t.practice,t.version,t.start,t.verify,
			t.momentum_meta[:],nil,t.data[:t.n])
	}
	if t.trace_id>0 {
		return rp.native_header(RT_TRACE_MAGIC,t.trace_id,t.mode,t.practice,t.version,t.start,t.verify,
			t.trace_meta[:],nil,t.data[:t.n])
	}
	magic:=RT_CABLE_MAGIC if t.cable_id>0 else RT_RHYTHM_MAGIC if t.rhythm_id>0 else RT_TIDE_MAGIC if t.water_id>0 else RT_WIND_MAGIC if t.wind_id>0 else RT_MAGIC
	room:=t.cable_id if t.cable_id>0 else t.rhythm_id if t.rhythm_id>0 else t.water_id if t.water_id>0 else t.wind_id if t.wind_id>0 else t.stage
	meta:=t.rhythm_meta[:] if t.rhythm_id>0 else nil
	aux:=t.cable_meta[:] if t.cable_id>0 else nil
	return rp.native_header(magic,room,t.mode,t.practice,t.version if t.version!=0 else rec_sim_checksum(),
		t.start,t.verify,meta,aux,t.data[:t.n])
}

rt_has_reset :: proc(t:^RT_Tape) -> bool {
	return t.practice && t.challenge.id==0 && t.water_id==0 && t.rhythm_id==0 && t.cable_id==0 && t.trace_id==0 && t.momentum_id==0 && t.ferry_id==0 && t.pack==nil
}

rt_scope_room :: proc(t:^RT_Tape) -> int {
	return rt_ferry_scope(t) if t.ferry_id>0 else rt_momentum_scope(t) if t.momentum_id>0 else rt_trace_scope(t) if t.trace_id>0 else rt_cable_scope(t) if t.cable_id>0 else rt_rhythm_scope(t) if t.rhythm_id>0 else rt_tide_scope(t) if t.water_id>0 else rt_station_scope(t) if t.wind_id>0 else int(t.stage)+1
}

rt_export :: proc(r:^Run_Recorder) -> string {
	t:=&r.tape
	if !t.valid { return "NO FINISHED REPLAY AVAILABLE" }
	dir:=rec_tape_dir(t)
	defer delete(dir)
	if dir=="" { return "REPLAY EXPORT DISABLED" }
	savedir:=pk_child(dir,"replays")
	defer delete(savedir)
	if savedir=="" { return "REPLAY DIRECTORY NOT WRITABLE" }
	if e:=os.mkdir_all(savedir,{.Read_User,.Write_User,.Execute_User}); e!=nil && e!=.Exist { return "REPLAY DIRECTORY NOT WRITABLE" }
	for i in 1..=99 {
		room:=rt_scope_room(t)
		name:=fmt.tprintf("room-%d-%d-%016x-%02d.rewind",room,t.mode,t.verify,i)
		path:=fmt.aprintf("%s/%s",savedir,name)
		defer delete(path)
		if e:=rt_write_tape(t,path); e!=nil {
			if e==.Exist { continue }
			return "REPLAY FILE NOT WRITABLE"
		}
		fmt.println("Replay saved:",path)
		return "REPLAY SAVED / SEE TERMINAL FOR PATH"
	}
	return "TOO MANY COPIES FOR THIS RUN"
}

// A preview reads at most these fixed bytes. It does not claim a valid body,
// allocate input, or open a simulation. Binding load to this stamp prevents
// switching to another replay after the user saw the preview.
RT_File_Stamp :: rp.Native_Stamp

rt_open_file :: proc(path:string) -> (^os.File,i64,string) {
	return rp.open_bounded(path,RT_HEAD,rp.MAX_PACKET)
}

rt_parse_stamp :: proc(p:^RT_File_Stamp,t:^RT_Tape,known_version:^bool=nil,known_layout:^bool=nil) -> string {
	t.valid,t.active=false,0
	t.pack=nil
	t.rhythm_id,t.cable_id,t.trace_id,t.momentum_id,t.ferry_id=0,0,0,0,0
	t.challenge.id,t.challenge.board_n,t.challenge.board_hash=0,0,0
	if known_layout!=nil { known_layout^=true }
	size:=p.size
	h:=p.h[:]
	magic:=rt_get32(h,0)
	if magic==PK_REPLAY_MAGIC { return "pack replay needs --pack-replay TAPE PACK" }
	supported:=h[6]==RT_ABI
	if !supported && known_version==nil { return "unknown replay format" }
	wind:=magic==RT_WIND_MAGIC
	tide:=magic==RT_TIDE_MAGIC
	rhythm:=magic==RT_RHYTHM_MAGIC
	cable:=magic==RT_CABLE_MAGIC
	trace:=magic==RT_TRACE_MAGIC
	momentum:=magic==RT_MOMENTUM_MAGIC
	ferry:=magic==RT_FERRY_MAGIC
	is_challenge:=magic==RCH_MAGIC
	if (!wind && !tide && !rhythm && !cable && !trace && !momentum && !ferry && !is_challenge && magic!=RT_MAGIC) || h[7]>1 { return "unknown replay format" }
	if h[5]>=3 { return "unknown scope, room or difficulty" }
	words:=rt_get32(h,20)
	n:=int(words)
	start:=transmute(f32)rt_get32(h,16)
	v:=rt_get64(h,8)
	if n<=0 || n>RT_LIMIT || !(start>=0 && start<=86400*7) { return "invalid replay bounds" }
	if is_challenge {
		id:=200+int(h[4])
		if h[7]!=1 || rt_get32(h,16)!=0 || !rch_id_ok(id) ||
		   !rp.native_header_length(size,words,magic) {
			return "invalid challenge ID or input bounds"
		}
		supported=supported && (v==rch_engine() || v==RT_LAN4_CHALLENGE_HASH || v==RT_LAN6_CHALLENGE_HASH || v==RT_LAN7_CHALLENGE_HASH || v==RT_LAN8_CHALLENGE_HASH || v==RT_LAN10_CHALLENGE_HASH)
		if !supported && known_version==nil { return "unsupported challenge simulation version" }
		z:=&t.challenge
		if !rch_decode_meta(z,p.meta[:],id) || !rp.native_payload_length(size,words,magic,u32(z.board_n)) {
			return "invalid challenge layout, rules, result or size"
		}
		if z.outcome.ticks!=n { return "claimed challenge time conflicts with inputs" }
		t.stage,t.wind_id,t.water_id=0,0,0
	} else if ferry {
		if !rp.native_header_length(size,words,magic) || h[7]!=0 || rt_get32(h,16)!=0 ||
		   !rf_meta_shape(p.meta[:],h[4],h[5]) { return "invalid ferry replay scope, metadata or size" }
		id:=FERRY_FIRST+int(h[4])-1
		supported=supported && v==rt_ferry_hash()
		if !supported && known_version==nil { return "different ferry simulation version" }
		if supported {
			layout_ok:=rf_layout_matches(id,h[5],&p.meta)
			if known_layout!=nil { known_layout^=layout_ok }
			else if !layout_ok { return "ferry dock order, layout or mode does not match" }
		}
		t.stage,t.wind_id,t.water_id,t.ferry_id=0,0,0,h[4]
		t.ferry_meta=p.meta
	} else if momentum {
		if !rp.native_header_length(size,words,magic) || h[7]!=0 || h[5]!=u8(Difficulty.Standard) || rt_get32(h,16)!=0 ||
		   !rm_meta_shape(p.meta[:],int(h[4]),n) { return "invalid momentum scope, replay metadata or size" }
		id:=MOMENTUM_FIRST+int(h[4])-1
		supported=supported && v==rt_momentum_hash(id)
		if !supported && known_version==nil { return "different momentum simulation version" }
		if supported {
			layout_ok:=rm_layout_matches(id,h[5],&p.meta)
			if known_layout!=nil { known_layout^=layout_ok }
			else if !layout_ok { return "different momentum materials or room geometry" }
		}
		t.stage,t.wind_id,t.water_id,t.momentum_id=0,0,0,h[4]
		t.momentum_meta=p.meta
	} else if trace {
		if !rp.native_header_length(size,words,magic) || h[7]!=1 || rt_get32(h,16)!=0 ||
		   !rd_meta_shape(p.meta[:],int(h[4]),n) { return "invalid trace scope, replay metadata or size" }
		supported=supported && v==rt_trace_hash(int(h[4]))
		if !supported && known_version==nil { return "different trace simulation version" }
		if supported {
			layout_ok:=rd_layout_matches(int(h[4]),&p.meta)
			if known_layout!=nil { known_layout^=layout_ok }
			else if !layout_ok { return "different trace room or geometry" }
		}
		t.stage,t.wind_id,t.water_id,t.rhythm_id,t.cable_id,t.trace_id,t.momentum_id=0,0,0,0,0,h[4],0
		t.trace_meta=p.meta
	} else if cable {
		if !rp.native_header_length(size,words,magic) || h[7]!=1 || start!=0 ||
		   !rl_meta_shape(p.meta[:],int(h[4]),n) { return "invalid cable scope, replay metadata or size" }
		supported=supported && v==rt_cable_hash(int(h[4]))
		if !supported && known_version==nil { return "different cable simulation version" }
		if supported {
			layout_ok:=rl_layout_matches(int(h[4]),&p.meta)
			if known_layout!=nil { known_layout^=layout_ok }
			else if !layout_ok { return "different cable room or geometry" }
		}
		t.stage,t.wind_id,t.water_id,t.rhythm_id,t.cable_id=0,0,0,0,h[4]
		t.cable_meta=p.meta
	} else if rhythm {
		if !rp.native_header_length(size,words,magic) || h[4]==0 || h[4]>RT_RHYTHM_COUNT ||
		   h[7]!=1 || start!=0 || !rr_meta_shape(p.meta[:]) { return "invalid rhythm scope, period bounds or size" }
		supported=supported && rt_rhythm_version_ok(int(h[4]),v)
		if !supported && known_version==nil { return "different rhythm simulation version" }
		if supported {
			layout_ok:=rr_layout_matches(int(h[4]),&p.meta)
			if known_layout!=nil { known_layout^=layout_ok }
			else if !layout_ok { return "different rhythm room or period snapshot" }
		}
		t.stage,t.wind_id,t.water_id,t.rhythm_id=0,0,0,h[4]
		t.rhythm_meta=p.meta
	} else {
		if !rp.native_header_length(size,words,magic) { return "invalid replay bounds" }
		if tide {
			if h[4]==0 || h[4]>RT_TIDE_COUNT || h[7]!=1 || start!=0 { return "invalid tide scope or start time" }
			k:=[2]u8{RT_TIDE_REV,h[4]}
			supported=supported && (v==rt_tide_hash(int(h[4])) || v==hash.fnv64a(k[:],RT_LAN7_TIDE_SEED) || v==hash.fnv64a(k[:],RT_LAN8_TIDE_SEED) || v==hash.fnv64a(k[:],RT_LAN10_TIDE_SEED))
			if !supported && known_version==nil { return "different tide layout or simulation version" }
		} else if wind {
			if h[4]==0 || h[4]>RT_WIND_COUNT || h[7]!=1 || start!=0 { return "invalid station scope or start time" }
			k:=[2]u8{RT_WIND_REV,h[4]}
			supported=supported && (v==rt_station_hash(int(h[4])) || v==hash.fnv64a(k[:],RT_LAN3_STATION_SEED) ||
				v==hash.fnv64a(k[:],RT_LAN4_STATION_SEED) || v==hash.fnv64a(k[:],RT_LAN6_STATION_SEED) || v==hash.fnv64a(k[:],RT_LAN7_WIND_SEED) || v==hash.fnv64a(k[:],RT_LAN8_WIND_SEED) || v==hash.fnv64a(k[:],RT_LAN10_WIND_SEED))
			if !supported && known_version==nil { return "different station layout or simulation version" }
		} else {
			if h[4]>=ROOM_COUNT { return "unknown scope, room or difficulty" }
			supported=supported && (v==rec_sim_checksum() || v==RT_LAN1_HASH || v==RT_LAN2_HASH || v==RT_LAN3_HASH || v==RT_LAN4_HASH || v==RT_LAN6_HASH || v==RT_LAN7_HASH || v==RT_LAN8_HASH || v==RT_LAN10_HASH)
			if !supported && known_version==nil { return "different room or simulation version" }
		}
		t.wind_id=h[4] if wind else 0
		t.water_id=h[4] if tide else 0
		t.stage=0 if wind || tide else h[4]
	}
	t.n,t.mode,t.start,t.practice,t.version,t.verify=n,h[5],start,h[7]==1,v,rt_get64(h,24)
	// Active time for non-challenge practice requires reading reset words.
	if !rt_has_reset(t) { t.active=n }
	if known_version!=nil { known_version^=supported }
	return ""
}

rt_read_header :: proc(f:^os.File,size:i64,t:^RT_Tape,p:^RT_File_Stamp) -> string {
	t.valid=false
	if why:=rp.read_native_stamp(f,size,p); why!="" { return why }
	return rt_parse_stamp(p,t)
}

rt_probe :: proc(path:string,t:^RT_Tape,p:^RT_File_Stamp) -> string {
	t.valid=false
	f,size,err:=rt_open_file(path)
	if err!="" { return err }
	defer os.close(f)
	return rt_read_header(f,size,t,p)
}

rt_load :: proc(path:string,t:^RT_Tape,expected:^RT_File_Stamp=nil) -> string {
	t.valid=false
	f,size,err:=rt_open_file(path)
	if err!="" { return err }
	defer os.close(f)
	p:RT_File_Stamp
	if err=rt_read_header(f,size,t,&p); err!="" { return err }
	if expected!=nil && p!=expected^ { return "selected replay changed; preview it again" }
	meta,board:[]byte
	if rp.has_meta(rt_get32(p.h[:],0)) { meta=p.meta[:] }
	if t.challenge.board_n>0 {
		z:=&t.challenge
		board=z.board[:z.board_n]
		if !rp.read_exact(f,board) { return "truncated workshop layout" }
	}
	// Read straight into the playback backing. There is no blob-to-tape copy.
	if len(t.data)<t.n { delete(t.data); t.data=make([]u8,t.n) }
	body:=t.data[:t.n]
	if !rp.read_exact(f,body) || rp.native_checksum(p.h[:],meta,board,body)!=rt_get64(p.h[:],32) {
		return "replay integrity check failed"
	}
	same,size_err:=rp.same_size(f,size)
	if size_err!=nil { return "cannot read replay metadata" }
	if !same { return "file size changed while reading" }
	active,shape:=rt_count_words(t,body)
	if shape==.Invalid { return "invalid input word" }
	if shape==.Empty { return "no play frames in replay" }
	t.active=active
	if t.challenge.id>0 {
		g:=new(Game)
		defer free(g)
		if !rch_launch(t,g) { return "challenge room layout or rules do not match" }
	}
	t.valid=true
	return ""
}

rt_count_words :: proc(t:^RT_Tape,body:[]u8) -> (int,rp.Word_Status) {
	if t.ferry_id==0 { return rp.count_words(body,rt_has_reset(t)) }
	if len(body)<=0 || len(body)>RT_LIMIT { return 0,.Invalid }
	for b in body {
		if !rp.ferry_word(b,t.mode,t.ferry_meta[36]) { return 0,.Invalid }
	}
	return len(body),.Good
}

rt_start_room :: proc(t:^RT_Tape,g:^Game) {
	if t.pack!=nil { pk_start_replay(t,g); return }
	if t.challenge.id>0 {
		if !rch_launch(t,g) { g^=Game{mode=.Over} }
		return
	}
	g^=Game{time=t.start,difficulty=Difficulty(t.mode),practice=t.practice}
	if t.ferry_id>0 { launch_ferry(g,rt_ferry_scope(t),Ferry_Play_Mode(t.mode),false) }
	else if t.momentum_id>0 { launch_momentum(g,rt_momentum_scope(t),false) }
	else if t.trace_id>0 { launch_trace(g,int(t.trace_id),false) }
	else if t.cable_id>0 { launch_cable(g,int(t.cable_id),false) }
	else if t.rhythm_id>0 { launch_rhythm(g,int(t.rhythm_id),false) }
	else if t.water_id>0 { launch_water(g,int(t.water_id)) }
	else if t.wind_id>0 { launch_wind(g,int(t.wind_id)) }
	else { load_room(g,int(t.stage)) }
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
		if !rec_station_scope(r) && r.stage==3 { rc_compare_open(r) }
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
	if visual {
		preview:RT_File_Stamp
		if err:=rt_probe(args[2],t,&preview); err!="" { fmt.eprintln("Replay rejected:",err); os.exit(2) }
		rt_view(t,args[2],&preview)
		return
	}
	if err:=rt_load(args[2],t); err!="" { fmt.eprintln("Replay rejected:",err); os.exit(2) }
	if !rt_replay_verify(t) { fmt.eprintln("Replay rejected: simulation does not reach its stated finish"); os.exit(2) }
	if t.ferry_id>0 {
		fmt.println("Verified Switching Station replay / room",rt_ferry_scope(t),"/",Ferry_Play_Mode(t.mode),"/",t.active,"active ticks / no profile changes")
		fmt.printf("REPLAY_FERRY %d %d %d\n",rt_ferry_scope(t),t.mode,t.active)
	} else if t.momentum_id>0 { fmt.println("Verified Momentum Works replay / room",rt_momentum_scope(t),"/",t.active,"active ticks / no profile changes") }
	else if t.trace_id>0 { fmt.println("Verified Dau Vong replay / Station",rt_trace_scope(t),"/",t.n,"frames /",t.active,"active ticks / no profile changes") }
	else if t.challenge.id>0 { fmt.println("Reconstructed local challenge",t.challenge.id,"/ room",t.challenge.room,"/ passed",t.challenge.outcome.passed,"/ no profile changes") }
	else if t.cable_id>0 { fmt.println("Verified Ga Cap replay / Station",rt_cable_scope(t),"/",t.n,"frames /",t.active,"active ticks / no profile changes") }
	else if t.rhythm_id>0 { fmt.println("Verified Dai Nhip replay / Station",rt_rhythm_scope(t),"/",t.n,"frames /",t.active,"active ticks / no profile changes") }
	else if t.water_id>0 { fmt.println("Verified Thuy Trieu replay / Station",rt_tide_scope(t),"/",t.n,"frames /",t.active,"active ticks / no profile changes") }
	else if t.wind_id>0 { fmt.println("Verified Ga Gio replay / Station",rt_station_scope(t),"/",t.n,"frames /",t.active,"active ticks / no profile changes") }
	else { fmt.println("Verified replay / room",t.stage+1,"/",t.n,"frames /",t.active,"active ticks / no profile changes") }
	fmt.printf("REPLAY_DIGEST %016x\n",t.verify)
}
