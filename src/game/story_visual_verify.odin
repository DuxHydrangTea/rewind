package game

import "core:fmt"
import narrative "../story"
import ui "../ui"
import rl "vendor:raylib"

verify_story_visual_layout :: proc() {
	n,longest_rows:=0,0
	longest_width:f32
	for beat in narrative.Beat {
		for line in narrative.Lines(beat) {
			for text in ([2]string{line.vi,line.en}) {
				for large in ([2]bool{false,true}) {
					layout,s:=story_caption_wrap(text,large)
					assert(!layout.overflow && layout.n>=1 && layout.n<=4)
					longest_rows=max(longest_rows,layout.n)
					for row in layout.lines[:layout.n] {
						w:=ui.Measure(row,s)
						assert(w<=878.1)
						longest_width=max(longest_width,w*800/f32(W))
					}
					assert(s*8*800/f32(W)>10) // physical glyph cap at the smallest supported test width
				}
				n+=1
			}
		}
	}
	assert(!rl.CheckCollisionRecs(STORY_NEXT,STORY_SKIP))
	end:=story_shift_rect(STORY_CARD_RECT,STORY_FINAL_OFFSET)
	assert(end.y>300 && end.y+end.height<H)
	assert(!rl.CheckCollisionRecs(STORY_HUB_RECT,ECHO_LINKS_HUB) && !rl.CheckCollisionRecs(STORY_HUB_RECT,TRACE_HUB_RECT))
	for i in 0..<UI_HUB_COUNT { assert(!rl.CheckCollisionRecs(STORY_HUB_RECT,ui_hub_card_rect(i))) }
	_,a,_,kind_r:=story_speaker_look(.Kha,false)
	_,b,_,kind_k:=story_speaker_look(.Kha,true)
	assert(a!=b && kind_r==.Radio && kind_k==.Kha)
	fmt.printf("PASS R19 presentation: %d localized captions fit 548.75px interior at 800px, max %d lines / %.2f px, distinct radio/gate identity, nonoverlapping hits\n",n,longest_rows,longest_width)
}
