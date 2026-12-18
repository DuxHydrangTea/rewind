package game

import "core:testing"

@(test)
story_journal_cannot_materialize_a_locked_scene :: proc(_:^testing.T) {
	j:=Story_Journal{chapter=2,reading=true,receipts={status=.Corrupt,cleared=1}}
	v:=story_journal_model(&j)
	assert(!v.can_read && !v.can_rehearse && !v.line_ok && v.scene_count==0)
	assert(v.can_continue && v.next_chapter==2)
	j.chapter=1
	v=story_journal_model(&j)
	assert(v.can_read && v.can_rehearse && v.line_ok && v.scene_count==3)
	j.chapter,j.receipts=5,{status=.Ready,cleared=5}
	v=story_journal_model(&j)
	assert(!v.can_continue && v.can_rehearse)
}
