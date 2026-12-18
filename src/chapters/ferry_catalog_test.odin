package chapters

import "core:testing"

@(test)
ferry_title_selection :: proc(t:^testing.T) {
	testing.expect_value(t,Ferry_Title(1,true),"Gọi Bến")
	testing.expect_value(t,Ferry_Title(2,true),"Đổi Tầng")
	testing.expect_value(t,Ferry_Title(3,true),"Bến Còn Nhớ")
	testing.expect_value(t,Ferry_Title(4,true),"Hai Cách Cập")
	testing.expect_value(t,Ferry_Title(4),"Two Landings")
	testing.expect_value(t,Ferry_Title(0),"")
	testing.expect_value(t,Ferry_Title(5),"")
}
