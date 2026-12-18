package replay

import "core:testing"

// Golden RWP1 header (independent LE/FNV encoding). The pose digest and
// version are data here; this package cannot consult either simulation.
@(test)
native_header_and_word_bounds :: proc(t:^testing.T) {
	input := [?]byte{2,4,8,0}
	h:=native_header(MAGIC_CAMPAIGN,3,0,false,0x5a225038711e05c6,1.375,0x3375884b20cb62ab,nil,nil,input[:])
	golden := [NATIVE_HEAD]byte{
		0x52,0x57,0x50,0x31,0x03,0x00,0x01,0x00,0xc6,0x05,0x1e,0x71,0x38,0x50,0x22,0x5a,
		0x00,0x00,0xb0,0x3f,0x04,0x00,0x00,0x00,0xab,0x62,0xcb,0x20,0x4b,0x88,0x75,0x33,
		0xd1,0x66,0x10,0xb9,0x0e,0x22,0x7a,0xe7,
	}
	testing.expect_value(t,h,golden)
	words,status:=count_words(input[:],false)
	testing.expect(t,words==4 && status==.Good)
	testing.expect(t,encode_word(-0.7,true,false,true,false)==0x15)
	testing.expect(t,decode_word(0x2a)==Wire_Input{1,false,true,false,true})
	with_reset := [?]byte{CUE_RESET, 8, CUE_RESET, 2}
	words,status=count_words(with_reset[:],true)
	testing.expect(t,words==2 && status==.Good)
	_,status=count_words(with_reset[:],false)
	testing.expect_value(t,status,Word_Status.Invalid)
	_,status=count_words(with_reset[:1],true)
	testing.expect_value(t,status,Word_Status.Empty)
	_,status=count_words(with_reset[3:3],false)
	testing.expect_value(t,status,Word_Status.Empty)
	bad := [?]byte{0x83}
	_,status=count_words(bad[:],true)
	testing.expect_value(t,status,Word_Status.Invalid)
}

@(test)
scope_sizes_and_mutations :: proc(t:^testing.T) {
	p:[NATIVE_HEAD+NATIVE_META+3+1]byte
	words := [?]byte{2}
	variant := [?]u32{MAGIC_CAMPAIGN,MAGIC_WIND,MAGIC_TIDE,MAGIC_RHYTHM,MAGIC_CABLE,MAGIC_TRACE,MAGIC_CHALLENGE}
	for magic in variant {
		meta,board:=p[:0],p[:0]
		if has_meta(magic) { meta=p[NATIVE_HEAD:NATIVE_HEAD+NATIVE_META] }
		if magic==MAGIC_CHALLENGE {
			board=p[NATIVE_HEAD+NATIVE_META:len(p)-1]
			put_u32(meta,16,u32(len(board)))
			board[0]=0x41
		}
		h:=native_header(magic,1,0,magic!=MAGIC_CAMPAIGN,5,0,7,meta,board,words[:])
		copy(p[:NATIVE_HEAD],h[:])
		n:=NATIVE_HEAD+len(meta)+len(board)+1
		p[n-1]=words[0]
		s,offset,ok:=stamp_bytes(p[:n])
		testing.expect(t,ok && offset==NATIVE_HEAD+len(meta))
		testing.expect(t,native_header_length(s.size,get_u32(s.h[:],20),magic))
		testing.expect(t,native_payload_length(s.size,get_u32(s.h[:],20),magic,u32(len(board))))
		testing.expect(t,native_checksum(h[:],meta,board,words[:])==get_u64(h[:],32))
		p[n-1]~=1
		testing.expect(t,native_checksum(h[:],meta,board,p[n-1:n])!=get_u64(h[:],32))
		if magic==MAGIC_CHALLENGE {
			testing.expect(t,!native_payload_length(s.size,1,magic,4))
			testing.expect(t,!native_payload_length(s.size,1,magic,2))
			testing.expect(t,!native_payload_length(s.size,1,magic,MAX_BOARD+1))
		}
	}
	_,_,ok:=stamp_bytes(p[:NATIVE_HEAD+NATIVE_META-1])
	testing.expect(t,!ok) // scoped tag, truncated metadata
	testing.expect(t,!native_header_length(NATIVE_HEAD+1,0,MAGIC_CAMPAIGN))
	testing.expect(t,!native_header_length(NATIVE_HEAD+1,MAX_WORDS+1,MAGIC_CAMPAIGN))
	testing.expect(t,!native_header_length(NATIVE_HEAD+2,1,MAGIC_CAMPAIGN))
}

@(test)
pack_and_suspend_framing :: proc(t:^testing.T) {
	words := [?]byte{2,4,8,0}
	h:Pack_Header
	d:=pack_checksum(h[:],words[:])
	testing.expect_value(t,d,[32]byte{
		0x3e,0xcf,0xcd,0x35,0x70,0x8c,0x0d,0x2a,0xc9,0x0a,0xfa,0xd8,0x65,0xd2,0x4e,0xfd,
		0xd3,0x7e,0x95,0x2c,0x37,0xa4,0xf7,0x70,0xe2,0x6d,0xe0,0xe9,0x9e,0x12,0x03,0xbc,
	})
	put_u32(h[:],0,MAGIC_PACK)
	h[4],h[5],h[6],h[7]=PACK_ABI,2,3,1
	put_u32(h[:],64,u32(len(words)))
	testing.expect(t,pack_header_shape(h[:]) && pack_length(PACK_HEAD+4,h[:]))
	testing.expect(t,!pack_length(PACK_HEAD+3,h[:]))
	h[68]=1
	testing.expect(t,!pack_header_shape(h[:]))
	p:[SUSPEND_HEAD+1]byte
	put_u32(p[:],0,MAGIC_SUSPEND)
	p[4]=SUSPEND_ABI
	put_u32(p[:],8,1)
	put_u64(p[:],72,suspend_checksum(p[:]))
	testing.expect(t,suspend_envelope(p[:]))
	p[SUSPEND_HEAD]=2
	testing.expect(t,!suspend_envelope(p[:]))
}
