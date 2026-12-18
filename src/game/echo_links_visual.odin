package game

import "core:math"
import rl "vendor:raylib"

ECHO_LINKS_GLASS :: rl.Color{24,48,64,255}
ECHO_LINKS_RIB :: rl.Color{43,70,80,255}
ECHO_LINKS_STEEL :: rl.Color{18,36,51,255}
ECHO_LINKS_MACHINE :: rl.Color{36,56,68,255}

echo_links_active :: proc(g:^Game) -> bool {
	return g.pack!=nil && g.pack.echo_links && g.mode!=.Pack_Menu
}

echo_links_line_crosses :: proc(a,b:Vec,r:Rect) -> bool {
	if rl.CheckCollisionPointRec(a,r) || rl.CheckCollisionPointRec(b,r) { return true }
	p,q,s,t:=Vec{r.x,r.y},Vec{r.x+r.width,r.y},Vec{r.x+r.width,r.y+r.height},Vec{r.x,r.y+r.height}
	hit:Vec
	return rl.CheckCollisionLines(a,b,p,q,&hit) || rl.CheckCollisionLines(a,b,q,s,&hit) ||
		rl.CheckCollisionLines(a,b,s,t,&hit) || rl.CheckCollisionLines(a,b,t,p,&hit)
}

// When the optical line shape intersects a painted rail, strengthen its
// dark separation only. No new geometry outside the pose, no fill, no
// imitation landing edge. Kept native at 50% via the existing trace pass.
echo_links_cable_crossing :: proc(g:^Game,b:Rect) -> bool {
	if !g.mixed.enabled || g.cable.layout.rail_count<=0 { return false }
	cx:=b.x+b.width/2
	ink:=Rect{cx-22,b.y+4,44,b.height-9}
	for r in g.cable.layout.rails[:g.cable.layout.rail_count] {
		a:=r.start+CABLE_GRIP_OFFSET
		if echo_links_line_crosses(a,cable_art_end(r,false)+CABLE_GRIP_OFFSET,ink) { return true }
		if r.group>=0 && echo_links_line_crosses(a,cable_art_end(r,true)+CABLE_GRIP_OFFSET,ink) { return true }
	}
	return false
}

// New pack only: alternating recessed window bays and machine junctions.
// Their subdued contrast and vertical skeleton never read like another floor.
draw_echo_links_backdrop :: proc(g:^Game) {
	if !echo_links_active(g) { return }
	x:=ui_room_scroll(g)
	lo:=max(0,int(math.floor(x/251))-1)
	hi:=min(int(math.ceil((x+W)/251))+1,int(math.ceil(g.level.width/251))+1)
	for i in lo..<hi {
		left:=f32(i*251)+17
		top:=f32(158+i%2*23)
		mid:=left+101
		block(left+16,top+19,177,333,alpha(ECHO_LINKS_STEEL,223))
		line(left+5,top+50,left+54,top+6,5,ECHO_LINKS_RIB)
		line(left+54,top+6,left+154,top+6,5,ECHO_LINKS_RIB)
		line(left+154,top+6,left+204,top+50,5,ECHO_LINKS_RIB)
		line(left+5,top+50,left+5,top+370,6,ECHO_LINKS_RIB)
		line(left+204,top+50,left+204,top+369,6,ECHO_LINKS_RIB)
		line(left+34,top+301,left+161,top+109,6,alpha(ECHO_LINKS_GLASS,175))
		line(left+67,top+324,left+171,top+173,2,alpha(ECHO_LINKS_RIB,116))
		// Static truss and suspended conduit, all behind the actual room.
		line(left+207,top+60,left+244,top+34,5,ECHO_LINKS_MACHINE)
		line(left+244,top+35,left+244,top+396,7,ECHO_LINKS_MACHINE)
		for k in 0..<4 { block(left+241,top+90+f32(k*65),6,13,ECHO_LINKS_RIB) }
		if i%2==1 {
			p:=Vec{mid,top+146}
			rl.DrawRing(p,40,46,0,360,30,ECHO_LINKS_MACHINE)
			rl.DrawRing(p,26,31,0,360,28,ECHO_LINKS_RIB)
			line(p.x-30,p.y+33,p.x-56,p.y+128,5,ECHO_LINKS_MACHINE)
			line(p.x+32,p.y+33,p.x+58,p.y+128,5,ECHO_LINKS_MACHINE)
			for k in 0..<6 {
				a:=f32(k)*1.04719755
				d:=Vec{math.cos(a),math.sin(a)}
				rl.DrawLineEx(p+d*22,p+d*48,3,ECHO_LINKS_MACHINE)
			}
		} else {
			block(mid-22,top+39,44,51,ECHO_LINKS_GLASS)
			for k in 0..<3 { block(mid-15+f32(k*12),top+49,5,32,ECHO_LINKS_RIB) }
			line(mid,top+90,mid,top+268,4,ECHO_LINKS_MACHINE)
		}
	}
}
