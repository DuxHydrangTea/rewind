package main

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import "core:strconv"
import "core:strings"

RPA_MAX :: RT_HEAD + RCH_META + RCH_BOARD_CAP + RT_LIMIT
RPA_Status :: enum { VERIFIED, STRUCTURE_ONLY, MALFORMED, UNSUPPORTED_VERSION, HASH_OR_LAYOUT_MISMATCH, UNAVAILABLE }

// The byte-only verification path cannot open a user-supplied path. Packet
// integrity is checked even when physics/ABI is unsupported, before making
// that classification. Unknown physics is never used in simulation.
rpa_replay :: proc(src:[]byte, expected:string) -> RPA_Status {
	if len(src)<=RT_HEAD || len(src)>RPA_MAX { return .MALFORMED }
	p:=RT_File_Stamp{size=i64(len(src))}
	copy(p.h[:],src[:RT_HEAD])
	pos:=RT_HEAD
	magic:=rt_get32(p.h[:],0)
	if magic==RCH_MAGIC || magic==RT_RHYTHM_MAGIC || magic==RT_CABLE_MAGIC {
		if len(src)<RT_HEAD+len(p.meta) { return .MALFORMED }
		copy(p.meta[:],src[RT_HEAD:RT_HEAD+len(p.meta)])
		pos+=len(p.meta)
	}
	t:RT_Tape
	known,layout:bool
	if rt_parse_stamp(&p,&t,&known,&layout)!="" { return .MALFORMED }
	if t.challenge.board_n>0 {
		n:=t.challenge.board_n
		copy(t.challenge.board[:n],src[pos:pos+n])
		pos+=n
	}
	fingerprint:=hash.fnv64a(p.h[:32])
	if t.rhythm_id>0 || t.cable_id>0 { fingerprint=hash.fnv64a(p.meta[:],fingerprint) }
	if t.challenge.id>0 {
		fingerprint=hash.fnv64a(p.meta[:],fingerprint)
		fingerprint=hash.fnv64a(t.challenge.board[:t.challenge.board_n],fingerprint)
	}
	t.data=src[pos:]
	if len(t.data)!=t.n { return .MALFORMED }
	if hash.fnv64a(t.data,fingerprint)!=rt_get64(p.h[:],32) { return .HASH_OR_LAYOUT_MISMATCH }
	t.active=0
	for word in t.data {
		if rt_has_reset(&t) && word==RT_CUE_RESET { continue }
		if !rec_valid_word(word) { return .MALFORMED }
		t.active+=1
	}
	if t.active==0 { return .MALFORMED }
	route,matched:=rpa_scope(&t,expected)
	if !matched { return .HASH_OR_LAYOUT_MISMATCH }
	if !known { return .UNSUPPORTED_VERSION }
	if !layout { return .HASH_OR_LAYOUT_MISMATCH }
	if t.challenge.id>0 {
		g:Game
		if !rch_launch(&t,&g) { return .HASH_OR_LAYOUT_MISMATCH }
	}
	t.valid=true
	final:Game
	return .VERIFIED if rt_run(&t,nil,&final) && (route<0 || int(final.route_high)==route) else .HASH_OR_LAYOUT_MISMATCH
}

// Managed names encode destination scope/room plus file identity. A genuine
// room 4 tape renamed as Station, another route, or another digest is not a
// matching managed artifact even if its original input proof still passes.
rpa_scope :: proc(t:^RT_Tape,expected:string) -> (int,bool) {
	if expected=="0" { return -1,true }
	s:=expected
	slots:[6]string
	for i in 0..<len(slots) {
		v,ok:=strings.split_iterator(&s,":")
		if !ok { return -1,false }
		slots[i]=v
	}
	if len(s)>0 { return -1,false }
	scope,room:="c",int(t.stage)+1
	if t.practice { scope="p" }
	if t.wind_id>0 { scope,room="s",rt_station_scope(t) }
	if t.water_id>0 { scope,room="t",rt_tide_scope(t) }
	if t.rhythm_id>0 { scope,room="r",rt_rhythm_scope(t) }
	if t.cable_id>0 { scope,room="l",rt_cable_scope(t) }
	if t.challenge.id>0 { scope,room="h",t.challenge.id }
	id,ok:=strconv.parse_int(slots[1])
	if !ok || id!=room || slots[0]!=scope { return -1,false }
	if slots[2]!="-" {
		mode,valid:=strconv.parse_int(slots[2])
		if !valid || mode!=int(t.mode) { return -1,false }
	}
	for x,i in ([2]u64{t.verify,t.version}) {
		field:=slots[3+i]
		if field=="-" { continue }
		got,valid:=strconv.parse_u64(field,16)
		if !valid || got!=x { return -1,false }
	}
	if slots[5]=="-" { return -1,true }
	c,valid:=strconv.parse_int(slots[5])
	return c,valid && (c==0 || c==1)
}

rpa_check :: proc(kind,slot_text:string,src:[]byte) -> RPA_Status {
	switch kind {
	case "replay": return rpa_replay(src,slot_text)
	case "pack-replay": return rpa_pack_replay(src,slot_text)
	case "track":
		slot,ok:=strconv.parse_int(slot_text)
		if !ok || slot<0 || slot>=ROOM_COUNT*3 || len(src)!=size_of(Rec_Track) { return .MALFORMED }
		v:Rec_Track
		copy(mem.ptr_to_bytes(&v),src)
		if v.magic!=REC_MAGIC { return .MALFORMED }
		if v.checksum!=rec_digest(&v) || v.slot!=u8(slot) { return .HASH_OR_LAYOUT_MISMATCH }
		return .VERIFIED if rs_valid(src,slot,.Track) else .MALFORMED
	case "notes":
		slot,ok:=strconv.parse_int(slot_text)
		if !ok || slot<0 || slot>=ROOM_COUNT*3 || len(src)!=size_of(Rec_Journal) { return .MALFORMED }
		j:Rec_Journal
		copy(mem.ptr_to_bytes(&j),src)
		if j.magic!=RN_MAGIC { return .MALFORMED }
		if j.digest!=rn_digest(&j) || j.slot!=u32(slot) { return .HASH_OR_LAYOUT_MISMATCH }
		return .VERIFIED if rs_valid(src,slot,.Notes) else .MALFORMED
	case "settings":
		opts:UI_Bindings
		switch slot_text {
		case "1":
			d:UI_Data
			if len(src)!=size_of(d) { return .MALFORMED }
			copy(mem.ptr_to_bytes(&d),src)
			if d.magic!=UI_DATA_MAGIC { return .MALFORMED }
			if d.checksum!=ui_data_digest(&d) { return .HASH_OR_LAYOUT_MISMATCH }
			return .VERIFIED if ui_data_decode(&d,&opts) else .MALFORMED
		case "2":
			d:UI_Data2
			if len(src)!=size_of(d) { return .MALFORMED }
			copy(mem.ptr_to_bytes(&d),src)
			if d.magic!=UI_DATA2_MAGIC { return .MALFORMED }
			if d.checksum!=ui_data2_digest(&d) { return .HASH_OR_LAYOUT_MISMATCH }
			return .VERIFIED if ui_data2_decode(&d,&opts) else .MALFORMED
		case "3":
			d:UI_Data3
			if len(src)!=size_of(d) { return .MALFORMED }
			copy(mem.ptr_to_bytes(&d),src)
			if d.magic!=UI_DATA3_MAGIC { return .MALFORMED }
			if d.checksum!=ui_data3_digest(&d) { return .HASH_OR_LAYOUT_MISMATCH }
			return .VERIFIED if ui_data3_decode(&d,&opts) else .MALFORMED
		}
		return .MALFORMED
	case "journey":
		d:Journey_Data
		if len(src)!=size_of(d) { return .MALFORMED }
		copy(mem.ptr_to_bytes(&d),src)
		if d.magic!=JOURNEY_MAGIC { return .MALFORMED }
		if d.check!=journey_digest(&d) { return .HASH_OR_LAYOUT_MISMATCH }
		return .VERIFIED if journey_data_valid(&d) else .MALFORMED
	case "bookmark":
		v:RB_File
		k,ok:=strconv.parse_u64(slot_text,16)
		if !ok || len(src)!=size_of(v) { return .MALFORMED }
		copy(mem.ptr_to_bytes(&v),src)
		if v.magic!=RB_MAGIC || v.n>RB_CAP { return .MALFORMED }
		if v.digest!=rb_digest(&v) || v.key!=k { return .HASH_OR_LAYOUT_MISMATCH }
		for i in 0..<v.n {
			m:=&v.marks[i]
			if m.frame>RT_LIMIT || m.n>RB_LABEL_CAP || !rb_valid_label(rb_label(m)) ||
			   (i>0 && m.frame<=v.marks[i-1].frame) { return .MALFORMED }
		}
		// The exact referenced replay is not required to be archived.
		return .STRUCTURE_ONLY
	case "challenge":
		d:RCH_Disk
		k,ok:=strconv.parse_u64(slot_text,16)
		if !ok || len(src)!=size_of(d) { return .MALFORMED }
		copy(mem.ptr_to_bytes(&d),src)
		if d.magic!=RCH_BUS_MAGIC || d.completed>d.attempts || d.attempts==0 ||
		   d.recent_next>=RCH_ATTEMPT_CAP || d.recent_count!=min(d.attempts,RCH_ATTEMPT_CAP) { return .MALFORMED }
		if d.key!=k || d.checksum!=hash.fnv32a(mem.ptr_to_bytes(&d)[:offset_of(RCH_Disk,checksum)]) {
			return .HASH_OR_LAYOUT_MISMATCH
		}
		if (d.completed==0 && d.best!=(RCH_Disk_Score{})) ||
		   (d.completed>0 && d.best.flags&3!=3) { return .MALFORMED }
		for s in d.recent[:d.recent_count] {
			if !rpa_score_shape(s) { return .MALFORMED }
		}
		if !rpa_score_shape(d.last) || !rpa_score_shape(d.best) { return .MALFORMED }
		// This file contains outcome counters, not the underlying rules/board.
		return .STRUCTURE_ONLY
	}
	return .MALFORMED
}

// Backups and scoped audit may recognize a Pack tape by its managed name,
// but never discover/open another file for its manifest. Structural
// verification is deliberately less than --verify-pack-replay TAPE PACK.
rpa_pack_replay :: proc(src:[]byte,hint:string) -> RPA_Status {
	if len(src)<=PK_HEAD || len(src)>PK_HEAD+RT_LIMIT { return .MALFORMED }
	h,inputs:=src[:PK_HEAD],src[PK_HEAD:]
	if rt_get32(h,0)!=PK_REPLAY_MAGIC || h[6]<1 || h[6]>PACK_ROOMS || h[5]>=h[6] ||
	   h[7]>=3 || rt_get32(h,68)!=0 || int(rt_get32(h,64))!=len(inputs) { return .MALFORMED }
	d:=pk_digest(h,inputs)
	for b,i in d { if b!=h[80+i] { return .HASH_OR_LAYOUT_MISMATCH } }
	for word in inputs { if !rec_valid_word(word) { return .MALFORMED } }
	if hint!="0" {
		src_key:[32]byte
		copy(src_key[:],h[8:40])
		key:=pk_hex(src_key)
		s:=hint
		parts:[6]string
		for i in 0..<len(parts) {
			value,ok:=strings.split_iterator(&s,":")
			if !ok { return .MALFORMED }
			parts[i]=value
		}
		if parts[0]!=string(key[:]) || len(s)>0 { return .HASH_OR_LAYOUT_MISMATCH }
		if parts[1]=="end" {
			if h[5]+1!=h[6] { return .HASH_OR_LAYOUT_MISMATCH }
		} else {
			n,ok:=strconv.parse_int(parts[1])
			if !ok || n!=int(h[5])+1 { return .HASH_OR_LAYOUT_MISMATCH }
		}
		for offset,i in ([4]int{40,56,7,72}) {
			if parts[i+2]=="-" { continue }
			if offset==7 {
				mode,ok:=strconv.parse_int(parts[i+2])
				if !ok || mode!=int(h[7]) { return .HASH_OR_LAYOUT_MISMATCH }
			} else {
				v,ok:=strconv.parse_u64(parts[i+2],16)
				if !ok || v!=rt_get64(h,offset) { return .HASH_OR_LAYOUT_MISMATCH }
			}
		}
	}
	if h[4]!=PK_REPLAY_ABI || !pk_version_ok(rt_get64(h,56)) { return .UNSUPPORTED_VERSION }
	return .STRUCTURE_ONLY
}

rpa_score_shape :: proc(s:RCH_Disk_Score) -> bool {
	return s.flags<=63 && s.ticks<=RT_LIMIT && s.echoes<=s.ticks && s.jumps<=s.ticks &&
	       s.beacons<=s.ticks && (s.flags&2==0 || s.flags==63)
}

profile_audit_entry :: proc(args:[]string) {
	if len(args)!=4 || len(args[2])>12 || len(args[3])>150 { fmt.println(RPA_Status.MALFORMED); return }
	buf:=make([]byte,RPA_MAX+1)
	defer delete(buf)
	n,err:=os.read_full(os.stdin,buf)
	if n>RPA_MAX { fmt.println(RPA_Status.MALFORMED); return }
	if err!=nil && err!=.EOF && err!=.Unexpected_EOF { fmt.println(RPA_Status.UNAVAILABLE); return }
	// Physics may consult camera preferences; pin defaults in memory so this
	// mode never calls rec_directory or any settings/profile loader.
	ui_settings_state=ui_default_settings()
	ui_settings_loaded=true
	fmt.println(rpa_check(args[2],args[3],buf[:n]))
}
