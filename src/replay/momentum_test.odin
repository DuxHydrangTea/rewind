package replay

import "core:testing"

@(test)
momentum_native_record_has_exact_bounded_metadata :: proc(t:^testing.T) {
	// RWM1 is a separate native scope. The 64 bytes introducing room,
	// order, material and result identity may never look like inputs.
	magic:=u32(0x314d5752)
	size:=i64(NATIVE_HEAD+NATIVE_META+27)
	testing.expect(t,native_header_length(size,27,magic),"RWM1 must require its material metadata")
	testing.expect(t,!native_header_length(size-NATIVE_META,27,magic),"legacy framing cannot omit material metadata")
	testing.expect(t,!native_payload_length(size+1,27,magic,1),"momentum tapes never carry an embedded board")
	testing.expect(t,!native_payload_length(size-1,27,magic,0),"exact bounded tape length")
}
