package ui

import rl "vendor:raylib"

// Channel identity is geometry, never hue. The two authored channels are
// circle and square; Workshop's third/fourth stay distinguishable too.
Draw_Trace_Channel :: proc(channel:int,p:rl.Vector2,r:f32,c:rl.Color,marked:bool=false) {
	x,y:=p.x,p.y
	w:=max(1.7,r*0.19)
	switch channel {
	case 0:
		rl.DrawRing(p,max(f32(0),r-w),r,0,360,36,c)
	case 1:
		rl.DrawRectangleLinesEx({x-r*0.78,y-r*0.78,r*1.56,r*1.56},w,c)
	case 2:
		line(x,y-r,x-r,y+r*0.69,w,c)
		line(x-r,y+r*0.69,x+r,y+r*0.69,w,c)
		line(x+r,y+r*0.69,x,y-r,w,c)
	case:
		line(x,y-r,x+r,y,w,c)
		line(x+r,y,x,y+r,w,c)
		line(x,y+r,x-r,y,w,c)
		line(x-r,y,x,y-r,w,c)
	}
	if marked { rl.DrawCircleV(p,max(f32(1.3),r*0.23),c) }
}

// Draws only an open, split line silhouette. It deliberately has no flat
// crown or horizontal footstroke that could be mistaken for collision.
Draw_Trace_Pose :: proc(p:rl.Vector2,height,facing:f32,light,dark:rl.Color,isolated:bool=false) {
	s:=height/48
	x,y:=p.x,p.y
	f:=f32(1) if facing>=0 else -1
	pose:= [8][2]rl.Vector2{
		{{x-6*f*s,y+8*s},{x,y+4*s}},
		{{x,y+4*s},{x+7*f*s,y+10*s}},
		{{x+7*f*s,y+10*s},{x+3*f*s,y+14*s}},
		{{x-5*f*s,y+15*s},{x-8*f*s,y+23*s}},
		{{x-8*f*s,y+23*s},{x+2*f*s,y+30*s}},
		{{x+5*f*s,y+19*s},{x+10*f*s,y+24*s}},
		{{x+1*f*s,y+34*s},{x+8*f*s,y+42*s}},
		{{x-3*f*s,y+33*s},{x-9*f*s,y+39*s}},
	}
	halo:=f32(7.6) if isolated else 5
	for pair in pose { rl.DrawLineEx(pair[0],pair[1],max(f32(2.8),s*halo),dark) }
	for pair in pose { rl.DrawLineEx(pair[0],pair[1],max(f32(1.5),s*2.25),light) }
	// Floating dots form a dashed trail even when the pose itself is frozen.
	for i in 0..<3 {
		q:=rl.Vector2{x-f*f32(13+i*4)*s,y+f32(28-i*3)*s}
		rl.DrawCircleV(q,max(f32(1.8),s*(3.2 if isolated else 2.4)),dark)
		rl.DrawCircleV(q,max(f32(1),s*1.3),light)
	}
}
