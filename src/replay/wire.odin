package replay

import "core:crypto/sha2"
import "core:hash"

// Stable little-endian wire formats, independent of Game, input devices,
// files on disk, and rendering. Room/version policy belongs to the caller.
NATIVE_HEAD :: 40
NATIVE_META :: 64
MAX_BOARD :: 8192
MAX_WORDS :: 144_000
MAX_PACKET :: NATIVE_HEAD + NATIVE_META + MAX_BOARD + MAX_WORDS
MAGIC_CAMPAIGN :: u32(0x31505752) // RWP1
MAGIC_WIND :: u32(0x31535752) // RWS1
MAGIC_TIDE :: u32(0x31545752) // RWT1
MAGIC_RHYTHM :: u32(0x31525752) // RWR1
MAGIC_CABLE :: u32(0x314c5752) // RWL1
MAGIC_TRACE :: u32(0x31445752) // RWD1
MAGIC_FERRY :: u32(0x31465752) // RWF1
MAGIC_MOMENTUM :: u32(0x314d5752) // RWM1
MAGIC_CHALLENGE :: u32(0x31435752) // RWC1
ABI :: u8(1)
CUE_RESET :: u8(0x40)
PACK_HEAD :: 112
MAGIC_PACK :: u32(0x31525052) // RPR1
PACK_ABI :: u8(1)
SUSPEND_HEAD :: 80
MAGIC_SUSPEND :: u32(0x31435352) // RSC1
SUSPEND_ABI :: u8(1)

Native_Stamp :: struct {
	size:i64,
	h:[NATIVE_HEAD]byte,
	meta:[NATIVE_META]byte,
}
Pack_Header :: [PACK_HEAD]byte

put_u32 :: proc(dst:[]byte,o:int,v:u32) {
	for i in 0..<4 { dst[o+i]=u8(v>>u32(i*8)) }
}

put_u64 :: proc(dst:[]byte,o:int,v:u64) {
	for i in 0..<8 { dst[o+i]=u8(v>>u64(i*8)) }
}

get_u32 :: proc(src:[]byte,o:int) -> (x:u32) {
	for i in 0..<4 { x|=u32(src[o+i])<<u32(i*8) }
	return
}

get_u64 :: proc(src:[]byte,o:int) -> (x:u64) {
	for i in 0..<8 { x|=u64(src[o+i])<<u64(i*8) }
	return
}

Wire_Input :: struct {
	axis:f32,
	jump,held,push,action:bool,
}

encode_word :: proc(axis:f32,jump,held,push,action:bool) -> byte {
	d:=u8(0)
	if axis<0 { d=1 }
	if axis>0 { d=2 }
	return d | (u8(jump)<<2) | (u8(held)<<3) | (u8(push)<<4) | (u8(action)<<5)
}

valid_word :: proc(b:byte) -> bool { return b&0xc0==0 && b&3!=3 }

// High bits are a second local operator channel only in an explicit RWF1.
ferry_word :: proc(b,mode,max_dock:u8) -> bool {
	return mode<=1 && valid_word(b&0x3f) && b>>6<=(max_dock if mode==1 else 0)
}

decode_word :: proc(b:byte) -> Wire_Input {
	axis:=f32(0)
	if b&3==1 { axis=-1 }
	if b&3==2 { axis=1 }
	return {axis,b&4!=0,b&8!=0,b&16!=0,b&32!=0}
}

Word_Status :: enum { Good, Invalid, Empty }
count_words :: proc(words:[]byte,allow_reset:bool) -> (int,Word_Status) {
	if len(words)>MAX_WORDS { return 0,.Invalid }
	active:=0
	for word in words {
		if allow_reset && word==CUE_RESET { continue }
		if !valid_word(word) { return 0,.Invalid }
		active+=1
	}
	return active,.Good if active>0 else .Empty
}

has_meta :: proc(magic:u32) -> bool {
	return magic==MAGIC_RHYTHM || magic==MAGIC_CABLE || magic==MAGIC_TRACE || magic==MAGIC_MOMENTUM || magic==MAGIC_FERRY || magic==MAGIC_CHALLENGE
}

native_header_length :: proc(size:i64,words:u32,magic:u32) -> bool {
	if words==0 || words>MAX_WORDS { return false }
	minimum:=i64(NATIVE_HEAD)+i64(words)
	if has_meta(magic) { minimum+=NATIVE_META }
	if magic==MAGIC_CHALLENGE { return size>=minimum && size<=minimum+MAX_BOARD }
	return size==minimum
}

native_payload_length :: proc(size:i64,words,magic,board:u32) -> bool {
	if board>MAX_BOARD || (board!=0 && magic!=MAGIC_CHALLENGE) { return false }
	extra:=i64(NATIVE_META) if has_meta(magic) else i64(0)
	return words>0 && words<=MAX_WORDS && size==NATIVE_HEAD+extra+i64(words)+i64(board)
}

// Borrowed input for the audit and migration adapters, no body copies.
stamp_bytes :: proc(src:[]byte) -> (s:Native_Stamp,offset:int,ok:bool) {
	if len(src)<=NATIVE_HEAD || len(src)>MAX_PACKET { return }
	s.size=i64(len(src))
	copy(s.h[:],src[:NATIVE_HEAD])
	offset=NATIVE_HEAD
	if has_meta(get_u32(s.h[:],0)) {
		offset+=NATIVE_META
		if len(src)<offset { return }
		copy(s.meta[:],src[NATIVE_HEAD:offset])
	}
	ok=true
	return
}

native_checksum :: proc(h,meta,board,inputs:[]byte) -> u64 {
	k:=hash.fnv64a(h[:32])
	if len(meta)>0 { k=hash.fnv64a(meta,k) }
	if len(board)>0 { k=hash.fnv64a(board,k) }
	return hash.fnv64a(inputs,k)
}

native_header :: proc(magic:u32,room,mode:u8,practice:bool,version:u64,start:f32,verify:u64,meta,board,inputs:[]byte) -> (h:[NATIVE_HEAD]byte) {
	put_u32(h[:],0,magic)
	h[4],h[5],h[6],h[7]=room,mode,ABI,u8(practice)
	put_u64(h[:],8,version)
	put_u32(h[:],16,transmute(u32)start)
	put_u32(h[:],20,u32(len(inputs)))
	put_u64(h[:],24,verify)
	put_u64(h[:],32,native_checksum(h[:],meta,board,inputs))
	return
}

// ABI is checked by the game adapter so it can distinguish structurally
// valid older/unknown input from malformed input, without simulating it.
pack_header_shape :: proc(h:[]byte) -> bool {
	return len(h)==PACK_HEAD && get_u32(h,0)==MAGIC_PACK && h[7]<3 && get_u32(h,68)==0
}
pack_length :: proc(size:i64,h:[]byte) -> bool {
	if len(h)!=PACK_HEAD { return false }
	n:=get_u32(h,64)
	return n>0 && n<=MAX_WORDS && size==PACK_HEAD+i64(n)
}
pack_checksum :: proc(h,inputs:[]byte) -> (d:[32]byte) {
	c:sha2.Context_256
	sha2.init_256(&c)
	sha2.update(&c,h[:80])
	sha2.update(&c,inputs)
	sha2.final(&c,d[:])
	return
}

suspend_checksum :: proc(p:[]byte) -> u64 {
	return hash.fnv64a(p[SUSPEND_HEAD:],hash.fnv64a(p[:72]))
}
suspend_envelope :: proc(p:[]byte) -> bool {
	if len(p)<=SUSPEND_HEAD || len(p)>SUSPEND_HEAD+MAX_WORDS ||
	   get_u32(p,0)!=MAGIC_SUSPEND || p[7]!=0 || get_u32(p,60)!=0 { return false }
	return i64(get_u32(p,8))==i64(len(p)-SUSPEND_HEAD) && get_u64(p,72)==suspend_checksum(p)
}

pack_header :: proc(index,count,mode:u8,key:[32]byte,geometry,rules,version,verify:u64,inputs:[]byte) -> (h:Pack_Header) {
	put_u32(h[:],0,MAGIC_PACK)
	h[4],h[5],h[6],h[7]=PACK_ABI,index,count,mode
	for b,i in key { h[8+i]=b }
	put_u64(h[:],40,geometry)
	put_u64(h[:],48,rules)
	put_u64(h[:],56,version)
	put_u32(h[:],64,u32(len(inputs)))
	put_u64(h[:],72,verify)
	d:=pack_checksum(h[:],inputs)
	copy(h[80:],d[:])
	return
}
