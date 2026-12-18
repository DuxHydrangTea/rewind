package ui

import rl "vendor:raylib"

Momentum_Mark :: enum {Standard,Slick,Grip}

// Rivets, smooth rails and raised teeth share no contour silhouette. The
// same marks go on the physical floor, picker sample and native HUD.
Draw_Momentum_Mark :: proc(mark:Momentum_Mark,c:rl.Vector2,s:f32,ink:rl.Color) {
	switch mark {
	case .Standard:
		for d in ([3]f32{-0.68,0,0.68}) { rl.DrawCircleV(c+rl.Vector2{d*s,0},s*0.16,ink) }
	case .Slick:
		for d in ([2]f32{-0.26,0.26}) {
			rl.DrawLineEx(c+rl.Vector2{-s,d*s},c+rl.Vector2{s,d*s},s*0.19,ink)
		}
	case .Grip:
		for d in ([3]f32{-0.64,0,0.64}) {
			x:=c.x+d*s
			rl.DrawRectangleRec({x-s*0.16,c.y-s*0.50,s*0.32,s},ink)
		}
	}
}

Draw_Momentum_Direction :: proc(c:rl.Vector2,s:f32,direction:i32,ink:rl.Color) {
	if direction==0 {
		rl.DrawCircleV(c,s*0.24,ink)
		return
	}
	d:=f32(1) if direction>0 else -1
	a,b:=c+rl.Vector2{-d*s,0},c+rl.Vector2{d*s,0}
	rl.DrawLineEx(a,b,s*0.19,ink)
	rl.DrawLineEx(b,c+rl.Vector2{d*s*0.36,-s*0.57},s*0.19,ink)
	rl.DrawLineEx(b,c+rl.Vector2{d*s*0.36,s*0.57},s*0.19,ink)
}
