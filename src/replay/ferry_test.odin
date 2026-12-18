package replay

import "core:testing"

@(test)
ferry_two_lanes_are_bounded_and_solo_has_no_operator_bits :: proc(t:^testing.T) {
	literal_magic:=u32(0x31465752)
	size:=i64(NATIVE_HEAD+NATIVE_META+5)
	testing.expect(t,native_header_length(size,5,literal_magic),"Ferry requires its scope metadata")
	testing.expect(t,!native_header_length(size-NATIVE_META,5,literal_magic),"legacy framing is too short")
	testing.expect(t,!native_payload_length(size+1,5,literal_magic,1),"Ferry never embeds an alternate board")
	testing.expect(t,ferry_word(0x42,1,2) && ferry_word(0x82,1,2))
	testing.expect(t,!ferry_word(0xc2,1,2),"dock three does not exist here")
	testing.expect(t,!ferry_word(0x42,0,3),"operator commands are invalid in Solo")
	testing.expect(t,!ferry_word(0x43,1,3),"conflicting directions are invalid")
	testing.expect(t,!ferry_word(0,3,3),"unknown room mode")
	testing.expect(t,ferry_word(0,0,2) && ferry_word(0x22,0,2))
}
