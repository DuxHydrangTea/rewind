package ui

import rl "vendor:raylib"

Action_Icon :: enum {Save,Continue,Back,Warning}

// A recognizable outline rather than a color-only badge. Icons share one
// optical size with text, never replace the action label or hit rectangle.
Draw_Icon :: proc(kind:Action_Icon,p:rl.Vector2,unit:f32,c:rl.Color) {
	x,y:=p.x,p.y
	a:=max(1.25,unit*0.17)
	switch kind {
	case .Save:
		line(x-unit,y+unit*0.22,x-unit,y+unit*0.83,a,c)
		line(x-unit,y+unit*0.83,x+unit,y+unit*0.83,a,c)
		line(x+unit,y+unit*0.83,x+unit,y+unit*0.22,a,c)
		line(x,y-unit*0.86,x,y+unit*0.35,a,c)
		line(x-unit*0.48,y-unit*0.10,x,y+unit*0.35,a,c)
		line(x+unit*0.48,y-unit*0.10,x,y+unit*0.35,a,c)
	case .Continue:
		rl.DrawRing(p,unit*0.81,unit,0,360,24,c)
		line(x-unit*0.26,y-unit*0.49,x+unit*0.45,y,a,c)
		line(x+unit*0.45,y,x-unit*0.26,y+unit*0.49,a,c)
		line(x-unit*0.26,y+unit*0.49,x-unit*0.26,y-unit*0.49,a,c)
	case .Back:
		line(x-unit*0.80,y,x+unit*0.25,y,a,c)
		line(x+unit*0.25,y,x+unit*0.72,y+unit*0.35,a,c)
		line(x+unit*0.72,y+unit*0.35,x+unit*0.72,y+unit*0.78,a,c)
		line(x-unit*0.80,y,x-unit*0.23,y-unit*0.48,a,c)
		line(x-unit*0.80,y,x-unit*0.23,y+unit*0.48,a,c)
	case .Warning:
		line(x,y-unit,x-unit,y+unit*0.75,a,c)
		line(x-unit,y+unit*0.75,x+unit,y+unit*0.75,a,c)
		line(x+unit,y+unit*0.75,x,y-unit,a,c)
		line(x,y-unit*0.37,x,y+unit*0.17,a,c)
		rl.DrawCircleV({x,y+unit*0.45},max(1.02,unit*0.12),c)
	}
}

// The Continue artwork is a schematic mark, not a miniature capture or a
// proxy for the saved actor position. Its caller gates it on native preflight.
Draw_Resume_Thumbnail :: proc(r:rl.Rectangle,c,ink:rl.Color) {
	x,y:=r.x,r.y
	block(x,y,r.width,r.height,ink)
	line(x+3,y+r.height-7,x+r.width-3,y+r.height-7,1.4,alpha(c,150))
	p:=rl.Vector2{x+23,y+20}
	rl.DrawRing(p,10,12,180,360,22,c)
	line(p.x-11,p.y,p.x-11,y+r.height-8,2,c)
	line(p.x+11,p.y,p.x+11,y+r.height-8,2,c)
	line(p.x-5,p.y+8,p.x+5,p.y+8,1.5,c)
	rl.DrawCircleV({x+51,y+18},4.2,c)
	block(x+48,y+24,6,9,c)
	line(x+49,y+32,x+46,y+r.height-8,1.8,c)
	line(x+53,y+32,x+58,y+r.height-8,1.8,c)
	line(x+48,y+25,x+44,y+29,1.3,c)
	line(x+54,y+25,x+58,y+28,1.3,c)
	block(x+62,y+r.height-12,10,3,alpha(c,190))
	line(x+64,y+r.height-10,x+64,y+r.height-7,1.3,c)
}

// A fixed double-tone corner cue marks selection even when a hover and the
// active card happen to share a hue. It draws inside the caller's bounds.
Draw_Focus :: proc(r:rl.Rectangle,light,ink:rl.Color) {
	p:=rl.Vector2{r.x+6,r.y+6}
	q:=rl.Vector2{r.x+r.width-6,r.y+r.height-6}
	for i in 0..<4 {
		x:=p.x if i%2==0 else q.x
		y:=p.y if i<2 else q.y
		dx:=f32(13) if i%2==0 else -13
		dy:=f32(13) if i<2 else -13
		line(x,y,x+dx,y,5,ink)
		line(x,y,x,y+dy,5,ink)
		line(x,y,x+dx,y,2.2,light)
		line(x,y,x,y+dy,2.2,light)
	}
}

Draw_Lock :: proc(p:rl.Vector2,r:f32,light,ink:rl.Color) {
	bow:=rl.Vector2{p.x,p.y-r*0.24}
	rl.DrawRing(bow,r*0.45,r*0.70,180,360,21,ink)
	rl.DrawRing(bow,r*0.48,r*0.64,180,360,21,light)
	rc:=rl.Rectangle{p.x-r*0.76,p.y-r*0.29,r*1.52,r*1.16}
	rl.DrawRectangleRounded(rc,0.24,5,ink)
	rl.DrawRectangleRoundedLinesEx(rc,0.24,5,max(1.25,r*0.15),light)
	rl.DrawCircleV({p.x,p.y+r*0.16},r*0.15,light)
	line(p.x,p.y+r*0.14,p.x,p.y+r*0.50,max(1.2,r*0.13),light)
}
