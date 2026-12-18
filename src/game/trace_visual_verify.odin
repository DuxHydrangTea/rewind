package game

import "core:fmt"
import rl "vendor:raylib"

// UI tests use the same per-gate observable as the actual world drawer;
// synthetic ticks must not turn a held or latched gate into a countdown.
verify_trace_visual :: proc() {
	assert(!rl.CheckCollisionRecs(TRACE_HUB_RECT,profile_help_link_rect(.Menu)))
	assert(!rl.CheckCollisionRecs(TRACE_HUB_RECT,LIEN_KHU_HUB))
	for i in 0..<UI_HUB_COUNT { assert(!rl.CheckCollisionRecs(TRACE_HUB_RECT,ui_hub_card_rect(i))) }
	for i in 1..=TRACE_PICKER_COUNT {
		r:=trace_picker_rect(i)
		assert(trace_picker_hit({r.x+2,r.y+2})==i)
		assert(trace_picker_hit({r.x+2,r.y+r.height+3})==0)
	}
	assert(trace_picker_move(1,{up=true})==7 && trace_picker_move(7,{down=true})==1)
	assert(trace_picker_move(3,{left=true})==2 && trace_picker_move(2,{right=true})==3)
	assert(trace_picker_hit({TRACE_PICKER_BACK.x+2,TRACE_PICKER_BACK.y+2})==0)
	assert(trace_tenths(0)==0 && trace_tenths(1)==1 && trace_tenths(12)==1 && trace_tenths(13)==2)
	g:=new(Game)
	defer free(g)
	g.trace.layout.gate_count=2
	g.trace.layout.gates[0].channel=1
	g.trace.layout.gates[1].channel=0
	g.ticks=91
	g.trace.until[0],g.trace.until[1]=103,700
	g.trace.open[0]=true
	st,ticks:=trace_gate_visual(g,0)
	assert(st==.Timed && ticks==12) // gate index; swapped channel cannot borrow 700
	g.ticks=102
	st,ticks=trace_gate_visual(g,0)
	assert(st==.Timed && ticks==1)
	g.ticks=103
	g.trace.held[0]=true
	st,ticks=trace_gate_visual(g,0)
	assert(st==.Held && ticks==0)
	g.trace.open[1],g.trace.latched[1]=true,true
	st,ticks=trace_gate_visual(g,1)
	assert(st==.Latched && ticks==0)
	g.trace.open[0]=false
	st,ticks=trace_gate_visual(g,0)
	assert(st==.Closed && ticks==0)
	fmt.println("PASS R16 trace UI: seven non-overlapping hit targets, mapped picker navigation, exact per-gate countdown, held/latched shapes")
}
