package chapters

import "core:testing"

@(test)
test_catalog :: proc(t:^testing.T) {
	testing.expect_value(t,Subchapter_Title(Wind_Titles,0),"WIND SIGNS")
	testing.expect_value(t,Subchapter_Title(Cable_Titles,9),"LAST CONNECTION")
	testing.expect_value(t,Subchapter_Title(Water_Titles,4),"FLOATING STEP")
	testing.expect_value(t,Campaign_Goal(4),"FINAL / KEEP YOUR ECHOES")
}
