package game

import "core:fmt"
import rl "vendor:raylib"

verify_echo_links_visual :: proc() {
	assert(!rl.CheckCollisionRecs(ECHO_LINKS_HUB,TRACE_HUB_RECT))
	assert(!rl.CheckCollisionRecs(ECHO_LINKS_HUB,LIEN_KHU_HUB))
	assert(!rl.CheckCollisionRecs(ECHO_LINKS_HUB,profile_help_link_rect(.Menu)))
	for i in 0..<UI_HUB_COUNT { assert(!rl.CheckCollisionRecs(ECHO_LINKS_HUB,ui_hub_card_rect(i))) }
	b:=Rect{89,408,36,48}
	g:=new(Game)
	defer free(g)
	g.mixed.enabled=true
	g.cable.layout.rail_count=1
	g.cable.layout.rails[0]={{67,435},{233,435},{},90,-1}
	assert(echo_links_cable_crossing(g,b))
	assert(!echo_links_cable_crossing(g,{b.x,b.y+34,b.width,b.height}))
	assert(!echo_links_cable_crossing(g,{b.x-149,b.y,b.width,b.height}))
	g.mixed.enabled=false
	assert(!echo_links_cable_crossing(g,b))
	copy:=lien_khu_action_copy(.Trace_Console)
	assert(copy.en=="Play trace" && copy.vi=="Phát dấu vọng" && copy.icon==.Trace)
	board:=editor_mixed_template(.Trace_Cable)
	icons:=echo_links_devices(&board)
	assert(icons.n==2 && icons.kinds[0]==.Trace && icons.kinds[1]==.Cable)
	fmt.println("PASS R17 visual geometry: isolated cable crossing, unique optical E copy and schematic-only signed device glyphs")
}
