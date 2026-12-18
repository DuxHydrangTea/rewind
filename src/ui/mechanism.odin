package ui

import rl "vendor:raylib"

// Same shape vocabulary in a room cover and in the focused action prompt.
// Static monochrome silhouettes are useful without a modulated tint or audio.
Mechanism_Icon :: enum {Wind, Water, Valve, Rhythm, Cable, Belt, Switch, Brake, Plate, Trace}

Draw_Mechanism :: proc(kind:Mechanism_Icon,p:rl.Vector2,r:f32,c:rl.Color) {
	x,y:=p.x,p.y
	t:=max(1.3,r*0.14)
	switch kind {
	case .Wind:
		line(x-r,y-r*0.37,x+r*0.74,y-r*0.37,t,c)
		line(x+r*0.74,y-r*0.37,x+r*0.30,y-r*0.75,t,c)
		line(x+r*0.74,y-r*0.37,x+r*0.30,y-r*0.01,t,c)
		line(x-r*0.68,y+r*0.42,x+r*0.94,y+r*0.42,t,c)
		line(x+r*0.94,y+r*0.42,x+r*0.52,y+r*0.04,t,c)
		line(x+r*0.94,y+r*0.42,x+r*0.52,y+r*0.79,t,c)
	case .Water:
		for v in ([2]f32{-0.39,0.38}) {
			a:=y+r*v
			line(x-r,a,x-r*0.55,a-r*0.24,t,c)
			line(x-r*0.55,a-r*0.24,x,a+r*0.22,t,c)
			line(x,a+r*0.22,x+r*0.54,a-r*0.20,t,c)
			line(x+r*0.54,a-r*0.20,x+r,a,t,c)
		}
	case .Valve:
		rl.DrawRing(p,r*0.69,r*0.84,0,360,24,c)
		line(x-r*0.69,y,x+r*0.69,y,t,c)
		line(x,y-r*0.68,x,y+r*0.66,t,c)
		rl.DrawCircleV(p,r*0.18,c)
	case .Rhythm:
		rl.DrawRing(p,r*0.72,r*0.87,0,360,22,c)
		line(x,y-r*0.45,x,y,t,c)
		line(x,y,x+r*0.39,y+r*0.20,t,c)
		for d in ([2]f32{-1,1}) { block(x-r*0.09,y+d*r*0.66,r*0.18,r*0.16,c) }
	case .Cable:
		line(x-r,y-r*0.72,x+r,y-r*0.15,t,c)
		rl.DrawRing({x-r*0.25,y-r*0.47},r*0.17,r*0.34,0,360,16,c)
		line(x-r*0.25,y-r*0.22,x-r*0.25,y+r*0.38,t,c)
		line(x-r*0.25,y+r*0.38,x+r*0.27,y+r*0.38,t,c)
		line(x+r*0.27,y+r*0.38,x+r*0.27,y+r*0.11,t,c)
	case .Belt:
		rl.DrawRectangleRoundedLinesEx({x-r,y-r*0.50,2*r,r},0.38,6,t,c)
		line(x-r*0.55,y,x+r*0.58,y,t,c)
		line(x+r*0.58,y,x+r*0.28,y-r*0.27,t,c)
		line(x+r*0.58,y,x+r*0.28,y+r*0.27,t,c)
	case .Switch:
		line(x-r*0.81,y+r*0.57,x+r*0.81,y+r*0.57,t,c)
		line(x,y+r*0.57,x+r*0.54,y-r*0.51,t*1.36,c)
		rl.DrawCircleV({x+r*0.54,y-r*0.51},r*0.22,c)
		line(x-r*0.58,y+r*0.57,x-r*0.58,y+r*0.78,t,c)
		line(x+r*0.58,y+r*0.57,x+r*0.58,y+r*0.78,t,c)
	case .Brake:
		rl.DrawRing(p,r*0.69,r*0.84,0,360,25,c)
		block(x-r*0.40,y-r*0.39,r*0.25,r*0.78,c)
		block(x+r*0.15,y-r*0.39,r*0.25,r*0.78,c)
	case .Trace:
		// Projector aperture with separated dots, not a cable, valve or channel circle.
		line(x-r*0.73,y-r*0.61,x-r*0.73,y+r*0.54,t,c)
		line(x-r*0.73,y-r*0.61,x-r*0.06,y-r*0.61,t,c)
		line(x-r*0.73,y+r*0.54,x-r*0.06,y+r*0.54,t,c)
		line(x-r*0.06,y-r*0.61,x+r*0.13,y-r*0.28,t,c)
		line(x-r*0.06,y+r*0.54,x+r*0.13,y+r*0.22,t,c)
		for k in 0..<3 { rl.DrawCircleV({x+r*(0.30+f32(k)*0.26),y-r*f32(1-k)*0.26},max(1.2,r*0.15),c) }
	case .Plate:
		line(x-r,y+r*0.43,x+r,y+r*0.43,t,c)
		line(x-r*0.69,y+r*0.73,x+r*0.69,y+r*0.73,t,c)
		line(x,y-r*0.72,x,y+r*0.03,t,c)
		line(x,y+r*0.03,x-r*0.32,y-r*0.28,t,c)
		line(x,y+r*0.03,x+r*0.32,y-r*0.28,t,c)
	}
}
