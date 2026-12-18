package ui

import rl "vendor:raylib"

Dispatch_Signal :: enum {Settled,Moving,Parked,Conflict}

// Circle, square and diamond identify routes independently of their hue.
Draw_Dispatch_Dock :: proc(dock:int,p:rl.Vector2,s:f32,c:rl.Color) {
	switch dock%3 {
	case 0: rl.DrawRing(p,s*0.56,s,0,360,20,c)
	case 1: rl.DrawRectangleLinesEx({p.x-s*0.83,p.y-s*0.83,s*1.66,s*1.66},s*0.32,c)
	case 2:
		a,b,q,r:=p+rl.Vector2{0,-s},p+rl.Vector2{s,0},p+rl.Vector2{0,s},p+rl.Vector2{-s,0}
		rl.DrawLineEx(a,b,s*0.29,c)
		rl.DrawLineEx(b,q,s*0.29,c)
		rl.DrawLineEx(q,r,s*0.29,c)
		rl.DrawLineEx(r,a,s*0.29,c)
	}
}

// Solid disc is physically settled; arrow has a world direction; square
// buffers are parked, while crossed bars say inputs disagree, not stopped.
Draw_Dispatch_Signal :: proc(sig:Dispatch_Signal,p:rl.Vector2,s:f32,dir:i32,ink:rl.Color) {
	switch sig {
	case .Settled:
		rl.DrawCircleV(p,s*0.50,ink)
	case .Moving:
		Draw_Momentum_Direction(p,s,dir,ink)
	case .Parked:
		for sign in ([2]f32{-1,1}) {
			v:=p+rl.Vector2{sign*s*0.62,0}
			rl.DrawRectangleRec({v.x-s*0.17,v.y-s*0.7,s*0.34,s*1.4},ink)
		}
	case .Conflict:
		d:=rl.Vector2{s*0.63,s*0.63}
		rl.DrawLineEx(p-d,p+d,s*0.26,ink)
		d.y=-d.y
		rl.DrawLineEx(p-d,p+d,s*0.26,ink)
	}
}

// In cross-section the white top is the only standing edge. The cut-off
// corners, row of cabin windows and lower ribs never suggest extra terrain.
Draw_Dispatch_Ferry :: proc(r:rl.Rectangle,paper,metal,glass,ink:rl.Color) {
	if r.width<12 || r.height<6 { return }
	x,y,w,h:=r.x,r.y,r.width,r.height
	bevel:=min(w*0.14,h*0.53)
	a,b:=rl.Vector2{x,y},rl.Vector2{x+w,y}
	q,v:=rl.Vector2{x+bevel,y+h},rl.Vector2{x+w-bevel,y+h}
	rl.DrawTriangle(a,q,b,paper)
	rl.DrawTriangle(b,q,v,paper)
	rl.DrawRectangleRec({x+bevel,y+h*0.16,w-2*bevel,h*0.68},metal)
	rl.DrawLineEx(a,q,2,glass)
	rl.DrawLineEx(b,v,2,glass)
	rl.DrawLineEx(q,v,2,glass)
	rl.DrawRectangleRec({x,y,w,min(3,h*0.2)},ink)
	if h<12 { return }
	cab:=min(w*0.52,h*3.1)
	base:=x+(w-cab)/2
	rl.DrawRectangleRec({base,y+h*0.22,cab,h*0.48},paper)
	for i in 0..<3 {
		window_w:=cab/3
		rl.DrawRectangleRec({base+window_w*f32(i)+2,y+h*0.29,window_w-4,h*0.3},glass)
	}
}
