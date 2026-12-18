package game

import "core:math"
import rl "vendor:raylib"

CABLE_DARK :: rl.Color{11,23,38,255}
CABLE_STEEL :: rl.Color{28,46,61,255}
CABLE_RIB :: rl.Color{43,64,75,255}
CABLE_WEAVE :: rl.Color{53,71,81,255}
CABLE_ROUTE_OFF :: rl.Color{115,135,149,255}
CABLE_GRIP_OFFSET :: Vec{0,-8}
CABLE_POSE_RELEASE_TICKS :: 8

cable_rig_light :: proc(c:rl.Color) -> int {
	return (299*int(c.r)+587*int(c.g)+114*int(c.b))/1000
}

cable_unit :: proc(v:Vec) -> Vec {
	m:=math.sqrt(v.x*v.x+v.y*v.y)
	return v/m if m>0.001 else Vec{1,0}
}
cable_art_end :: proc(r:Cable_Rail,alt:bool)->Vec { return r.alternate if alt && r.group>=0 else r.primary }
cable_route_active :: proc(active_alt,path_alt:bool) -> bool { return active_alt==path_alt }

cable_chevron :: proc(tip,dir:Vec,spread,thick:f32,c:rl.Color) {
	n:=Vec{-dir.y,dir.x}
	rl.DrawLineEx(tip,tip-dir*spread+n*spread*0.61,thick,c)
	rl.DrawLineEx(tip,tip-dir*spread-n*spread*0.61,thick,c)
}
cable_endpoint_icon :: proc(p:Vec,alternate,selected:bool,r:f32,c:rl.Color) {
	thick:=max(1.2,r*0.18)
	if selected { rl.DrawCircleV(p,r+2,INK) }
	if alternate {
		rl.DrawRectangleLinesEx({p.x-r,p.y-r,r*2,r*2},thick,c)
		if selected { rl.DrawRectangleLinesEx({p.x-r-3,p.y-r-3,r*2+6,r*2+6},max(1,thick*0.7),c) }
	} else {
		rl.DrawRing(p,r-thick,r,0,360,20,c)
		if selected { rl.DrawRing(p,r+2,r+3.4,0,360,20,c) }
	}
	if selected { rl.DrawCircleV(p,max(1.4,r*0.23),c) }
}

cable_art_reel :: proc(p:Vec,r:f32,c:rl.Color) {
	rl.DrawCircleV(p,r,INK)
	rl.DrawRing(p,r-3,r,0,360,28,c)
	rl.DrawRing(p,r*0.53,r*0.67,0,360,22,c)
	line(p.x-r*0.64,p.y,p.x+r*0.64,p.y,1.8,c)
	line(p.x,p.y-r*0.64,p.x,p.y+r*0.64,1.8,c)
	rl.DrawCircleV(p,r*0.19,c)
}

// Static skybridge structure: beamed truss, signal windows and recessed
// pulleys. The playable cables are much brighter than any rear silhouette.
draw_cable_backdrop :: proc(g:^Game) {
	vw:=render_view_at(ui_room_scroll(g))
	left:=i32(math.floor(vw.left))
	rl.DrawRectangleGradientV(left,0,W+10,H,CABLE_DARK,INK)
	block(vw.left,142,W+10,22,CABLE_STEEL)
	block(vw.left,143,W+10,3,CABLE_RIB)
	block(vw.left,222,W+10,11,CABLE_STEEL)
	block(vw.left,652,W+10,8,CABLE_STEEL)
	first:=int(math.floor((vw.left-120)/239))
	for i in first..=first+7 {
		x:=f32(i*239)+107
		block(x-18,165,13,502,CABLE_STEEL)
		block(x+15,165,10,502,CABLE_STEEL)
		block(x-26,223,60,24,CABLE_RIB)
		block(x-12,244,30,386,CABLE_DARK)
		block(x-26,621,60,15,CABLE_RIB)
		for b in 0..<4 {
			y:=257+f32(b*90)
			line(x-4,y,x+17,y+55,5,CABLE_STEEL)
			line(x-4,y+55,x+17,y,5,CABLE_STEEL)
			block(x-4,y+58,21,5,CABLE_WEAVE)
		}
		line(x+24,164,x+112,222,8,CABLE_RIB)
		line(x+112,222,x+218,164,8,CABLE_RIB)
		line(x+112,163,x+112,225,4,CABLE_STEEL)
		if i%2==0 {
			p:=Vec{x+112,281}
			block(p.x-8,221,16,56,CABLE_STEEL)
			cable_art_reel(p,32,CABLE_RIB)
			line(p.x+27,p.y,p.x+68,p.y+154,4,CABLE_STEEL)
		} else {
			for j in 0..<3 { block(x+78+f32(j*26),264,18,30,CABLE_STEEL) }
			block(x+71,300,97,5,CABLE_RIB)
		}
	}
}

// Painted foreground. A selected route is solid and chevron-marked, an
// inactive fork is dashed; A (circle) and B (square) survive monochrome.
cable_draw_path :: proc(g:^Game,r:Cable_Rail,alt,selected,locked:bool) {
	a,b:=r.start+CABLE_GRIP_OFFSET,cable_art_end(r,alt)+CABLE_GRIP_OFFSET
	vw:=render_view_at(ui_room_scroll(g))
	if !render_x_seen(vw,min(a.x,b.x)-22,max(a.x,b.x)+22) { return }
	c:=LIGHT if ui_high_contrast() else TEAL
	if locked && selected { c=GOLD }
	d:=cable_unit(b-a)
	if selected {
		rl.DrawLineEx(a,b,8,INK)
		rl.DrawLineEx(a,b,3.3,c)
	} else { c=CABLE_ROUTE_OFF }
	length:=math.sqrt((b.x-a.x)*(b.x-a.x)+(b.y-a.y)*(b.y-a.y))
	spacing:=43 if selected else 17
	n:=max(1,int(length/f32(spacing)))
	for k in 0..<n {
		at:=a+(b-a)*((f32(k)+0.56)/f32(n))
		if !render_x_seen(vw,at.x-12,at.x+12) { continue }
		if selected && k>0 {
			// The steps are decor, not animation. The order stays legible
			// when sound, flashes, and reduced motion settings change.
			t:=at+Vec{0,-10}
			cable_chevron(t,d,9,4,INK)
			cable_chevron(t,d,9,2.1,c)
		} else if !selected {
			rl.DrawLineEx(at-d*4,at+d*4,4,INK)
			rl.DrawLineEx(at-d*4,at+d*4,1.8,c)
		}
	}
	if render_x_seen(vw,b.x-23,b.x+23) {
		cable_endpoint_icon(b,alt,selected,8,c)
		if r.group>=0 { center_text("B" if alt else "A",b.x,b.y-21,1.14,c) }
		if selected && cable_safe_detach(g,cable_box(cable_art_end(r,alt))) {
			// Only mark an actual clear vertical drop. Steering after release
			// still belongs to the player; the drawing predicts no jump arc.
			f:=b+Vec{0,14}
			line(f.x-12,f.y,f.x-12,f.y+12,2,c)
			line(f.x+12,f.y,f.x+12,f.y+12,2,c)
			cable_chevron(f+Vec{0,12},{0,1},6,1.7,c)
		}
	}
}

cable_art_link :: proc(g:^Game,r:Cable_Link,plate:bool) {
	p:=rw_box_center(r.box)
	alt:=cable_branch(g,r.group)
	c:=LIGHT if ui_high_contrast() else (GOLD if alt else TEAL)
	v:=render_view_at(ui_room_scroll(g))
	if !render_x_seen(v,p.x-43,p.x+43) { return }
	if plate {
		held:=g.cable.held[r.group]
		top:=r.box.y+r.box.height-6
		block(r.box.x,top,r.box.width,6,INK)
		block(r.box.x,top+(3 if held else 0),r.box.width,2,c)
		for i in 0..<3 { block(p.x-10+f32(i*10),top-(0 if held else 4),3,4,c) }
		cable_endpoint_icon({p.x,top-20},alt,true,7,c)
		// Square-over-bar plate, rather than a lever stem; held never flashes.
		center_text("B" if alt else "A",p.x,top-42,1.13,c)
	} else {
		base:=Vec{p.x,r.box.y+r.box.height-3}
		block(base.x-13,base.y-2,26,5,INK)
		block(base.x-11,base.y-2,22,2,c)
		line(base.x,base.y,base.x+(11 if g.cable.manual[r.group] else -11),base.y-19,4,c)
		rl.DrawCircleV({base.x+(11 if g.cable.manual[r.group] else -11),base.y-19},4,c)
		cable_endpoint_icon({p.x,base.y-35},alt,true,7,c)
		center_text("B" if alt else "A",p.x,base.y-56,1.13,c)
	}
}

draw_cable_devices :: proc(g:^Game) {
	layout:=&g.cable.layout
	vw:=render_view_at(ui_room_scroll(g))
	near:=cable_attach_index(g) if g.mode==.Play && !g.mixed.enabled && !cable_rider(g) else -1
	trip:=g.cable.trip
	for rail,i in layout.rails[:layout.rail_count] {
		locked:=trip.active && trip.rail==i
		alt:=trip.alternate if locked else cable_branch(g,rail.group)
		// Inactive route first so a crossing never visually erases a solid line.
		if rail.group>=0 { cable_draw_path(g,rail,!alt,false,false) }
		cable_draw_path(g,rail,alt,true,locked)
		a:=rail.start+CABLE_GRIP_OFFSET
		if render_x_seen(vw,a.x-24,a.x+24) {
			c:=LIGHT if ui_high_contrast() || i==near else TEAL
			cable_art_reel(a,9,c)
			if i==near { rw_brackets({a.x-15,a.y-15,30,30},LIGHT) }
		}
	}
	for r in layout.switches[:layout.switch_count] { cable_art_link(g,r,false) }
	for r in layout.selectors[:layout.selector_count] { cable_art_link(g,r,true) }
}

Cable_Art_Pose :: struct {
	hand,elbow,knee,boot:[2]Vec,
	head,coat,hip,scarf:Vec,
	face:f32,
}

// Uses only the live or historically displayed vended Player and Trip.
// World collision still sees p.body; the boot line never extends below it.
cable_art_pose :: proc(p:Player,rail:Cable_Rail,trip:Cable_Trip,release_age:int,reduced:bool) -> Cable_Art_Pose {
	b:=p.body
	x,y:=b.x+b.width/2,b.y
	t:=cable_unit(cable_art_end(rail,trip.alternate)-rail.start)
	f:=f32(1) if abs(t.x)<=0.07 else (1 if t.x>0 else -1)
	if abs(t.x)<=0.07 && p.face<0 { f=-1 }
	lean:=t.y*2.2 if !reduced else 0
	// Raising the knees follows actual initial grip and lift. The steady
	// reduced-motion silhouette still reads hands-up at any cable position.
	start_flex:=0 if reduced else max(0,1-f32(trip.progress)/12)*3
	release:=0 if reduced else clamp(f32(release_age)/CABLE_POSE_RELEASE_TICKS,0,1)
	v:=Cable_Art_Pose{head={x+f*2,y+14},coat={x,y+24},hip={x,y+32},face=f}
	v.scarf={x-f*(23+lean*2),y+22+(t.y*7 if !reduced else 0)+release*6}
	for d in 0..<2 {
		sign:=f32(1) if d==0 else -1
		grip:=Vec{x,y}+CABLE_GRIP_OFFSET + Vec{sign*7,sign*t.y*7}
		v.hand[d]=grip*(1-release)+Vec{x+sign*13+f*3,y+21-sign*6}*release
		v.elbow[d]={x+sign*(13+release*2),y+12+release*9}
		v.knee[d]={x+f*(10-sign*5),y+35-sign*(2.7+start_flex)+release*4}
		v.boot[d]={x-f*(2+sign*5),min(y+b.height-1,y+43-sign*3-start_flex+release*4)}
	}
	return v
}

cable_draw_character :: proc(p:Player,rail:Cable_Rail,trip:Cable_Trip,rewinding:bool,release_age:int) {
	v:=cable_art_pose(p,rail,trip,release_age,ui_reduce_motion())
	x,f:=v.coat.x,v.face
	coat:=LIGHT
	trim:=TEAL if rewinding else GOLD
	for d in 0..<2 {
		h:=v.hand[d]
		start:=v.coat+Vec{(f if d==0 else -f)*7,-3}
		hero_segment(start,v.elbow[d],8,HERO_OUTLINE)
		hero_segment(v.elbow[d],h,7,HERO_OUTLINE)
		hero_segment(start,v.elbow[d],4,coat)
		hero_segment(v.elbow[d],h,3,coat)
		rl.DrawCircleV(h,4,HERO_OUTLINE)
		rl.DrawCircleV(h,2.5,trim)
	}
	hero_segment(v.coat+Vec{-f*6,-4},{x-f*15,v.coat.y-4},7,HERO_OUTLINE)
	hero_segment({x-f*15,v.coat.y-4},v.scarf,6,HERO_OUTLINE)
	hero_segment(v.coat+Vec{-f*6,-4},{x-f*15,v.coat.y-4},4,trim)
	hero_segment({x-f*15,v.coat.y-4},v.scarf,3,trim)
	hero_leg(v.hip+Vec{-f*4,0},v.knee[1],v.boot[1],f,false)
	hero_leg(v.hip+Vec{f*4,0},v.knee[0],v.boot[0],f,true)
	rl.DrawRectangleRounded({x-12,v.coat.y-6,24,19},0.35,5,HERO_OUTLINE)
	rl.DrawRectangleRounded({x-9,v.coat.y-4,18,16},0.33,5,coat)
	block(x-9,v.coat.y+7,18,3,trim)
	rl.DrawRectangleRounded({v.head.x-10,v.head.y-9,20,21},0.64,6,HERO_OUTLINE)
	rl.DrawRectangleRounded({v.head.x-8,v.head.y-7,16,17},0.6,6,coat)
	rl.DrawRectangleRounded({v.head.x-5+f*3,v.head.y-2,10,7},0.55,5,HERO_OUTLINE)
	block(v.head.x+f*4,v.head.y,2,3,coat)
	if rewinding { cable_chevron({x-8,v.head.y-21},{-1,0},7,2,trim) }
}

draw_cable_rider_pose :: proc(p:Player,r:Cable_Rail,trip:Cable_Trip,rewinding:bool=false) {
	cable_draw_character(p,r,trip,rewinding,0)
}
draw_cable_release_pose :: proc(p:Player,r:Cable_Rail,trip:Cable_Trip,age:int) {
	cable_draw_character(p,r,trip,false,age)
}
draw_cable_avatar :: proc(g:^Game) {
	trip:=g.cable.trip
	draw_cable_rider_pose(g.hero,g.cable.layout.rails[trip.rail],trip)
}
