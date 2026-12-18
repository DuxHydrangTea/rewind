package chapters

import "core:testing"

@(test)
momentum_title_selection :: proc(t:^testing.T) {
	testing.expect_value(t,len(Momentum_Titles),5)
	testing.expect_value(t,Momentum_Title(1,true),"Vạch Hãm")
	testing.expect_value(t,Momentum_Title(4,true),"Bậc Đổi Hướng")
	testing.expect_value(t,Momentum_Title(5),"Workshop Flow")
	testing.expect_value(t,Momentum_Title(0),Momentum_Title(1))
	names:=Momentum_Titles
	for name,i in names {
		for previous in names[:i] { testing.expect(t,name!=previous) }
	}
}
