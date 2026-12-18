package game

import "core:fmt"
import ui "../ui"
import rl "vendor:raylib"

verify_ferry_desk_visual :: proc() {
	assert(ferry_desk_at({845,663})==.Clear)
	assert(ferry_desk_at({1077,663})==.Back)
	assert(ferry_desk_at({735,663})==.None)
	assert(!rl.CheckCollisionRecs(FERRY_DESK_LINK,DISPATCH_BACK))
	s:=ui_default_settings()
	k:[32]u8
	assert(ferry_desk_runner_key(&s,.Right,k[:])=="D / RIGHT")
	assert(ui_bind_key(&s,.Right,.J))
	assert(ferry_desk_runner_key(&s,.Right,k[:])=="J")
	assert(ui_bind_key(&s,.Jump,.TWO))
	assert(ferry_desk_runner_key(&s,.Jump,k[:])=="2")
	for docks in 2..=3 {
		for i in 0..<3 {
			for en in ([2]bool{true,false}) {
				r,key:=ferry_desk_expected(i,docks,en)
				assert(key==i+1 if i<2 else key==docks)
				assert(ui.Measure(r,2.34)<444)
			}
		}
	}
	for axis in -1..=1 {
		p,moving:=ferry_desk_preview(axis,false)
		assert(p.body==Rect{489,287,28,44} && p.ground==0 && moving==(axis!=0))
		assert(p.face==(-1 if axis<0 else 1))
	}
	fmt.println("PASS LAN24 desk visual: distinct roles, supported berth rows, live remapped keys and net-only preview")
}
