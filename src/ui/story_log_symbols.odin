package ui

import rl "vendor:raylib"

// An open station log holds a radio check on the right and ruled paper
// on the left. Neither page contains a chapter number, portrait or quote.
Draw_Station_Log_Cover :: proc(r:rl.Rectangle,ink,shade,accent:rl.Color) {
	x,y,w,h:=r.x,r.y,r.width,r.height
	p:=[8]rl.Vector2{
		{x,y+h*0.16},{x+w*0.43,y+h*0.16},{x+w*0.5,y+h*0.29},
		{x+w*0.57,y+h*0.16},{x+w,y+h*0.16},{x+w,y+h*0.79},
		{x+w*0.5,y+h*0.94},{x,y+h*0.79},
	}
	block(x,y+h*0.24,w,h*0.55,shade)
	for i in 0..<len(p) { rl.DrawLineEx(p[i],p[(i+1)%len(p)],max(1.4,h*0.029),ink) }
	rl.DrawLineEx(p[2],p[6],2,ink)
	for i in 0..<3 {
		d:=f32(i)*h*0.16
		line(x+w*0.08,y+h*0.40+d,x+w*(0.37-f32(i)*0.03),y+h*0.40+d,2,accent)
	}
	Draw_Story_Identity(.Radio,{x+w*0.75,y+h*0.47},min(w*0.105,h*0.28),ink,shade)
}

Draw_Station_Log_Page :: proc(p:rl.Vector2,s:f32,earned:bool,ink:rl.Color) {
	if !earned { Draw_Lock(p,s,ink,rl.Color{10,20,36,255}); return }
	x,y:=p.x,p.y
	a,b,c,d,e:=rl.Vector2{x-s*0.72,y-s},rl.Vector2{x+s*0.30,y-s},rl.Vector2{x+s*0.75,y-s*0.51},rl.Vector2{x+s*0.75,y+s},rl.Vector2{x-s*0.72,y+s}
	for u,i in ([5]rl.Vector2{a,b,c,d,e}) {
		p:=[5]rl.Vector2{a,b,c,d,e}
		rl.DrawLineEx(u,p[(i+1)%len(p)],1.7,ink)
	}
	line(x+s*0.30,y-s,x+s*0.30,y-s*0.51,1.6,ink)
	line(x+s*0.30,y-s*0.51,c.x,c.y,1.6,ink)
	line(x-s*0.36,y+s*0.05,x+s*0.29,y+s*0.05,1.7,ink)
	line(x-s*0.36,y+s*0.45,x+s*0.18,y+s*0.45,1.7,ink)
}
