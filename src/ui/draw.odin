package ui

import rl "vendor:raylib"

@(private="package")
alpha :: proc(c:rl.Color,a:f32) -> rl.Color {
	return {c.r,c.g,c.b,u8(clamp(a,0,255))}
}

@(private="package")
line :: proc(x,y,x2,y2,weight:f32,c:rl.Color) {
	rl.DrawLineEx({x,y},{x2,y2},weight,c)
}

@(private="package")
block :: proc(x,y,w,h:f32,c:rl.Color) {
	rl.DrawRectangleRec({x,y,w,h},c)
}
