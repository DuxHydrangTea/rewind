package ui

import rl "vendor:raylib"

// Thin, stationary schematic runner. The heel ends share an exact baseline:
// the caller may place it directly on a lip or show a deliberate air gap.
Draw_Trip_Runner :: proc(sole:rl.Vector2, s:f32, ink:rl.Color) {
	x,y:=sole.x,sole.y
	lw:=max(f32(1.4),s*0.085)
	rl.DrawRing({x,y-s*1.43},s*0.18,s*0.18+lw,0,360,24,ink)
	line(x,y-s*1.17,x,y-s*0.53,lw,ink)
	line(x-s*0.56,y-s*0.69,x,y-s*0.98,lw,ink)
	line(x,y-s*0.98,x+s*0.58,y-s*0.81,lw,ink)
	line(x,y-s*0.53,x-s*0.27,y-s*0.31,lw,ink)
	line(x-s*0.27,y-s*0.31,x-s*0.33,y-lw/2,lw,ink)
	line(x,y-s*0.53,x+s*0.25,y-s*0.29,lw,ink)
	line(x+s*0.25,y-s*0.29,x+s*0.34,y-lw/2,lw,ink)
	line(x-s*0.38,y-lw/2,x-s*0.2,y-lw/2,lw,ink)
	line(x+s*0.30,y-lw/2,x+s*0.48,y-lw/2,lw,ink)
}

Draw_Trip_Solid :: proc(r:rl.Rectangle, ink,shade:rl.Color) {
	block(r.x,r.y,r.width,r.height,shade)
	block(r.x,r.y,r.width,min(3,r.height),ink)
	for i in 0..<int(r.width/15) {
		x:=r.x+5+f32(i*15)
		line(x,r.y+7,x-3,r.y+r.height-2,1.25,ink)
	}
}

// A former ferry is deliberately unfilled, with gaps on every side and no
// single support stripe. This is only ever drawn inside the postcard inset.
Draw_Trip_Absent_Deck :: proc(r:rl.Rectangle,ink:rl.Color) {
	for i in 0..<5 {
		x:=r.x+f32(i)*r.width/5
		line(x,r.y,x+r.width*0.12,r.y,2.2,ink)
		line(x,r.y+r.height,x+r.width*0.12,r.y+r.height,2.2,ink)
	}
	for y in ([2]f32{r.y,r.y+r.height*0.65}) {
		line(r.x,y,r.x,y+r.height*0.30,2.2,ink)
		line(r.x+r.width*0.92,y,r.x+r.width*0.92,y+r.height*0.30,2.2,ink)
	}
}
