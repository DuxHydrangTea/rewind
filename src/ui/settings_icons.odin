package ui

import rl "vendor:raylib"

Setting_Icon :: enum {World, Text}

// A landscape in a frame versus a capital A with size endpoints. Both are
// monochrome geometry with their own labels and share the existing hit box.
Draw_Setting_Icon :: proc(kind:Setting_Icon,p:rl.Vector2,size:f32,c:rl.Color) {
	x,y:=p.x,p.y
	a:=max(1.45,size*0.18)
	switch kind {
	case .World:
		rl.DrawRectangleLinesEx({x-size,y-size*0.75,2*size,1.5*size},a,c)
		line(x-size*0.65,y+size*0.36,x-size*0.27,y-size*0.17,a,c)
		line(x-size*0.27,y-size*0.17,x+size*0.18,y+size*0.40,a,c)
		line(x+size*0.09,y+size*0.29,x+size*0.36,y-size*0.04,a,c)
		line(x+size*0.36,y-size*0.04,x+size*0.65,y+size*0.36,a,c)
		block(x+size*0.35,y-size*0.47,a,a,c)
	case .Text:
		line(x-size*0.71,y+size*0.57,x-size*0.02,y-size*0.72,a,c)
		line(x-size*0.02,y-size*0.72,x+size*0.65,y+size*0.57,a,c)
		line(x-size*0.42,y+size*0.10,x+size*0.35,y+size*0.10,a,c)
		line(x-size*0.82,y+size*0.70,x+size*0.82,y+size*0.70,a,c)
	}
}
