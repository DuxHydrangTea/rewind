package timing

import "core:testing"

@(test)
test_fixed_boundaries :: proc(t:^testing.T) {
	testing.expect(t,Rewind_Ticks==600 && History_Capacity==720 && Step==f32(1.0/120))
	testing.expect_value(t,Ring_Back(0,0,720),719)
	testing.expect_value(t,Ring_Back(1,1,720),719)
	testing.expect_value(t,Ring_Back(0,719,720),0)
	f:Frame_Recovery
	testing.expect(t,!Discard_Frame(&f,1280,720,false,false))
	testing.expect(t,Discard_Frame(&f,960,680,false,false))
	testing.expect(t,Discard_Frame(&f,960,680,false,false))
	testing.expect(t,!Discard_Frame(&f,960,680,false,false))
}
