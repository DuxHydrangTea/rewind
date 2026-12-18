package ui

import rl "vendor:raylib"

Version_Status_Mark :: enum {Verified,Missing,Mismatch,Unknown}

// Four independent monochrome silhouettes: circle/check, square/minus,
// triangle/cross, diamond/question. The application always prints labels.
Draw_Version_Status :: proc(kind:Version_Status_Mark,p:rl.Vector2,r:f32,c:rl.Color) {
	x,y:=p.x,p.y
	t:=max(f32(1.8),r*0.14)
	switch kind {
	case .Verified:
		rl.DrawRing(p,r-t,r,0,360,32,c)
		line(x-r*0.49,y,x-r*0.12,y+r*0.38,t,c)
		line(x-r*0.12,y+r*0.38,x+r*0.53,y-r*0.36,t,c)
	case .Missing:
		rl.DrawRectangleLinesEx({x-r*0.80,y-r*0.80,r*1.60,r*1.60},t,c)
		line(x-r*0.44,y,x+r*0.44,y,t,c)
	case .Mismatch:
		line(x,y-r,x+r,y+r*0.78,t,c)
		line(x+r,y+r*0.78,x-r,y+r*0.78,t,c)
		line(x-r,y+r*0.78,x,y-r,t,c)
		line(x-r*0.27,y-r*0.01,x+r*0.27,y+r*0.49,t,c)
		line(x+r*0.27,y-r*0.01,x-r*0.27,y+r*0.49,t,c)
	case .Unknown:
		line(x,y-r,x+r,y,t,c)
		line(x+r,y,x,y+r,t,c)
		line(x,y+r,x-r,y,t,c)
		line(x-r,y,x,y-r,t,c)
		line(x-r*0.28,y-r*0.24,x+r*0.11,y-r*0.28,t,c)
		line(x+r*0.11,y-r*0.28,x+r*0.26,y-r*0.05,t,c)
		line(x+r*0.26,y-r*0.05,x,y+r*0.12,t,c)
		rl.DrawCircleV({x,y+r*0.37},max(f32(1.15),r*0.08),c)
	}
}
