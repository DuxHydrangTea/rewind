package game

import "core:fmt"
import "core:strings"
import story "../story"
import ui "../ui"
import rl "vendor:raylib"

verify_story_journal_visual :: proc() {
	assert(!rl.CheckCollisionRecs(STATION_LOG_HUB,STORY_HUB_RECT))
	assert(!rl.CheckCollisionRecs(STATION_LOG_HUB,TRACE_HUB_RECT))
	assert(!rl.CheckCollisionRecs(STATION_LOG_HUB,ECHO_LINKS_HUB))
	assert(!rl.CheckCollisionRecs(STATION_LOG_HUB,LIEN_KHU_HUB))
	assert(!rl.CheckCollisionRecs(STATION_LOG_HUB,profile_help_link_rect(.Menu)))
	assert(!rl.CheckCollisionRecs(STATION_LOG_BACK,STATION_LOG_REHEARSE))
	assert(ui.Measure("BACKSPACE / Back to log",ui.Dense_Scale(1.72,0.625,9.5))<=STATION_LOG_BACK.width-50)
	for i in 0..<UI_HUB_COUNT { assert(!rl.CheckCollisionRecs(STATION_LOG_HUB,ui_hub_card_rect(i))) }
	j:=Story_Journal{receipts={status=.Ready,cleared=1},chapter=1}
	v:=story_journal_model(&j)
	a,i:=story_journal_at(v,{149,191})
	assert(a==.Chapter && i==1)
	a,i=story_journal_at(v,{524,246})
	assert(a==.Scene && i==0)
	a,_=story_journal_at(v,{522,520}); assert(a==.Read)
	a,_=story_journal_at(v,{185,649}); assert(a==.Continue)
	j.reading=true
	v=story_journal_model(&j)
	a,_=story_journal_at(v,{185,649}); assert(a==.None)
	a,_=story_journal_at(v,{580,652}); assert(a==.None)
	a,_=story_journal_at(v,{529,247}); assert(a==.None) // quote/portrait region is not an invisible scene button
	a,_=story_journal_at(v,{994,528}); assert(a==.Next)
	j.chapter=5
	v=story_journal_model(&j)
	assert(!v.line_ok && !v.can_rehearse && !v.can_read && v.scene_count==0)
	voices:=station_log_voices(v)
	for actor in story.Speaker { assert(!voices[actor]) }
	a,_=story_journal_at(v,{522,520}); assert(a==.None)

	held:=[5]bool{false,true,false,true,false}
	n:=0
	for chapter in 1..=ROOM_COUNT {
		_,count:=story.Earned_Scenes(chapter,ROOM_COUNT,held)
		for idx in 0..<count {
			_,total,ok:=story.Earned_Line(chapter,ROOM_COUNT,held,idx,0)
			assert(ok)
			for pg in 0..<total {
				ln,_,visible:=story.Earned_Line(chapter,ROOM_COUNT,held,idx,pg)
				assert(visible)
				for raw in ([2]string{ln.vi,ln.en}) {
					paragraph:=ui.Wrap_Story(raw,ui.Dense_Scale(2.32,0.625,10.3),STATION_LOG_CAPTION_W)
					assert(!paragraph.overflow && paragraph.n>=1)
					words:=strings.split(raw," ",context.temp_allocator)
					at:=0
					for l in 0..<paragraph.n {
						assert(ui.Measure(paragraph.lines[l],2.32)<=STATION_LOG_CAPTION_W+0.01)
						row:=strings.split(paragraph.lines[l]," ",context.temp_allocator)
						for word in row { assert(at<len(words) && word==words[at]); at+=1 }
					}
					assert(at==len(words))
					n+=1
				}
			}
		}
	}
	assert(n==88)
	for status in Story_Receipt_Status {
		a,b:=station_log_status_words(status)
		assert(a!="" && b!="")
		for label in ([2]string{a,b}) {
			t:=ui.Wrap_Two(label,ui.Dense_Scale(1.63,0.625,9.7),347)
			assert(!t.clipped)
		}
	}
	fmt.println("PASS LAN23 visual: spoiler-free locked hits/no portraits, 88 verbatim captions at 800px, guarded read-only controls and scoped save-state labels")
}
