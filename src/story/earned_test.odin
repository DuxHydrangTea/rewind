package story

import "core:testing"

@(test)
archive_only_materializes_contiguously_earned_scenes :: proc(t:^testing.T) {
	none: [5]bool
	extras:=[5]bool{false,true,false,true,false}
	for cleared in 0..=5 {
		for chapter in -1..=7 {
			entries,n:=Earned_Scenes(chapter,cleared,none)
			if chapter<1 || chapter>cleared {
				testing.expect(t,n==0)
				for e in entries { testing.expect(t,e=={}) }
				continue
			}
			expected:=3 if chapter==1 else 2
			testing.expect_value(t,n,expected)
			last:=entries[n-1]
			testing.expect_value(t,last.kind,.Finale if chapter==5 else .Exit)
			testing.expect(t,last.beat!=.Finale || (chapter==5 && cleared==5))
			for row in 0..<n { testing.expect(t,entries[row].kind!=.Optional) }
		}
	}

	e2,n2:=Earned_Scenes(2,5,extras)
	e4,n4:=Earned_Scenes(4,5,extras)
	testing.expect(t,n2==3 && e2[0]=={.Extra_2,.Optional} && e2[1]=={.Contact_2,.Contact})
	testing.expect(t,n4==3 && e4[0]=={.Extra_4,.Optional} && e4[2]=={.Clear_4,.Exit})
	for bad_count in ([3]int{-1,6,max(int)}) {
		_,n:=Earned_Scenes(1,bad_count,none)
		testing.expect(t,n==0)
	}
	extras[0]=true // chapter one has no optional actor even if a caller claims one
	_,n:=Earned_Scenes(1,5,extras)
	testing.expect(t,n==0)
	extras[0]=false
	_,n=Earned_Scenes(2,2,extras) // future optional claim never supplies a scene
	testing.expect(t,n==0)
}

@(test)
archive_readback_is_canonical_and_spoiler_safe_in_both_languages :: proc(t:^testing.T) {
	rows:=[5][3]Beat{
		{.Prologue,.Contact_1,.Clear_1},
		{.Extra_2,.Contact_2,.Clear_2},
		{.Contact_3,.Clear_3,.Prologue},
		{.Extra_4,.Contact_4,.Clear_4},
		{.Contact_5,.Finale,.Prologue},
	}
	flags:=[5]bool{false,true,false,true,false}
	for chapter in 1..=5 {
		row_count:=2 if chapter==3 || chapter==5 else 3
		for row in 0..<row_count {
			canonical:=Lines(rows[chapter-1][row])
			for line,i in canonical {
				read,count,ok:=Earned_Line(chapter,5,flags,row,i)
				testing.expect(t,ok && count==len(canonical) && read.speaker==line.speaker &&
					       read.vi==line.vi && read.en==line.en)
				// This is a value, not a mutable view of canonical text.
				read.vi="changed copy"
				testing.expect(t,Lines(rows[chapter-1][row])[i].vi!=read.vi)
			}
			for page in ([3]int{-1,len(canonical),max(int)}) {
				l,n,ok:=Earned_Line(chapter,5,flags,row,page)
				testing.expect(t,!ok && n==0 && l.vi=="" && l.en=="")
			}
		}
		for row in ([3]int{-1,row_count,max(int)}) {
			l,n,ok:=Earned_Line(chapter,5,flags,row,0)
			testing.expect(t,!ok && n==0 && l.vi=="" && l.en=="")
		}
	}
	for chapter in 1..=5 {
		l,n,ok:=Earned_Line(chapter,chapter-1,{},0,0)
		testing.expect(t,!ok && n==0 && l.vi=="" && l.en=="")
	}
}
