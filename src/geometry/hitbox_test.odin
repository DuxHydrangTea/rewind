package geometry

import "core:testing"

@(test)
test_contact :: proc(t:^testing.T) {
	a:=Box{10,10,10,10}
	b:=Box{16,15,12,10}
	testing.expect(t,Overlap(a,b) && X_Candidate(a,b) && Y_Candidate(a,b))
	testing.expect_value(t,Resolve_X(a,b,1),f32(6))
	testing.expect_value(t,Resolve_X(a,b,-1),f32(28))
	y,side:=Resolve_Y(a,b,1)
	testing.expect(t,y==5 && side==.Top)
	y,side=Resolve_Y(a,b,-1)
	testing.expect(t,y==25 && side==.Bottom)
	y,side=Resolve_Y(a,b,0)
	testing.expect(t,y==10 && side==.Interior)
	testing.expect(t,!Overlap(a,{20,10,10,10}) && !Overlap(a,{11,11,0,10}))
}
