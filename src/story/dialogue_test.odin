package story

import "core:strings"
import "core:testing"
import "core:unicode/utf8"

@(test)
lines_are_bounded_bilingual :: proc(t:^testing.T) {
    for n in int(Beat.Prologue)..=int(Beat.Extra_4) {
        lines:=Lines(Beat(n))
        testing.expect(t,len(lines)>=2 && len(lines)<=5)
        for line in lines {
            for s in ([2]string{line.vi,line.en}) {
                runes:=0
                for c in s {
                    testing.expect(t,c>=' ' && c!=0x7f)
                    runes+=1
                }
                testing.expect(t,utf8.valid_string(s) && runes>=4 && runes<=140)
            }
        }
    }
    for stage in 0..<5 {
        testing.expect(t,Chapter(stage,true)!="" && Chapter(stage,false)!="")
    }
    testing.expect(t,Chapter(-1,true)=="" && Chapter(5,false)=="")
}

@(test)
names_reveal_and_end_are_stable :: proc(t:^testing.T) {
    testing.expect(t,int(Beat.Prologue)==0 && int(Beat.Contact_1)==1)
    testing.expect(t,int(Beat.Contact_5)==9 && int(Beat.Finale)==10 && int(Beat.Extra_4)==12)
    testing.expect_value(t,Title(true),"Năm giây còn lại")
    testing.expect_value(t,Title(false),"The Last Five Seconds")
    a,z:=Lines(.Prologue),Lines(.Finale)
    testing.expect(t,a[0].speaker==.Mai && strings.contains(a[0].vi,"nghe rõ không"))
    testing.expect(t,z[len(z)-1].speaker==.Linh && z[len(z)-1].vi=="Chúng tôi nghe rõ.")
    testing.expect(t,strings.contains(Lines(.Clear_3)[0].vi,"tôi ký"))
    testing.expect(t,strings.contains(Lines(.Contact_5)[1].vi,"tay quay"))
}
