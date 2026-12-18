package game

import "core:math"
import rl "vendor:raylib"

Hero_Pose :: enum {Idle,Run,Rise,Fall,Land,Skid,Ride}

hero_pose :: proc(p:Player,moving:bool) -> Hero_Pose {
	if p.ground<0 { return .Rise if p.vy < -55 else .Fall }
	if p.squash>0.08 { return .Land }
	return .Run if moving else .Idle
}

Hero_Elastic :: struct {width,height:f32}

hero_elastic :: proc(p:Player,reduced:bool) -> Hero_Elastic {
	if reduced { return {1,1} }
	if p.ground>=0 {
		u:=clamp(p.squash/0.23,0,1)
		return {1+0.13*u,1-0.17*u}
	}
	if p.vy>=0 { return {1,1} }
	u:=clamp(-p.squash/0.16,0,1)
	return {1-0.075*u,1+0.10*u}
}

HERO_TURN_TICKS :: 12

hero_turn_curve :: proc(p:Player,age:int,reduced:bool) -> f32 {
	if reduced || p.ground<0 || p.face==0 || age<0 || age>=HERO_TURN_TICKS { return 0 }
	t:=f32(age)/HERO_TURN_TICKS
	m:=0.37+t*2.52 if t<0.25 else (1-t)/0.75
	return m if p.face>0 else -m
}

hero_turn_live :: proc(g:^Game) -> f32 {
	if ui_reduce_motion() || g.hero.ground<0 || (g.mode!=.Play && g.mode!=.Pause) { return 0 }
	for i in 0..<min(g.history_count,HERO_TURN_TICKS) {
		f:=past_frame(g,i)
		age:=g.ticks-f.tick-1
		if f.player.ground<0 || age<0 || age>=HERO_TURN_TICKS { break }
		if f.player.face*g.hero.face<0 { return hero_turn_curve(g.hero,age,false) }
	}
	return 0
}

hero_rest_breath :: proc(p:Player,clock:f32,moving,at_beacon,reduced:bool) -> f32 {
	if reduced || moving || !at_beacon || hero_pose(p,false)!=.Idle { return 0 }
	return 0.5+0.5*math.sin(clock*2.05)
}

Hero_Silhouette :: struct {
	center,head,collar,hips,gait,coat_width,tilt:f32,
	face:f32,
	hand_front,hand_rear,foot_front,foot_rear,knee_front,knee_rear:Vec,
	grounded:bool,
}

// Only pose geometry. The foot line and center derive from the existing
// body; no collision, input, speed or rewind samples are written.
hero_silhouette :: proc(p:Player,pose:Hero_Pose,reduced:bool=false,turn:f32=0,rest:f32=0,skid:f32=0) -> Hero_Silhouette {
	f:=f32(1) if p.face>=0 else -1
	if pose==.Skid { f=1 if skid>0 else -1 }
	x,y:=p.body.x+p.body.width*0.5,p.body.y+p.body.height
	shape:=hero_elastic(p,reduced)
	tilt:=0 if reduced || p.ground<0 else clamp(turn,-1,1)
	if pose==.Skid { tilt=-f*(0.85 if reduced else 0.85+0.49*clamp(abs(skid),0,1)) }
	v:=Hero_Silhouette{center=x,face=f,head=y-38,collar=y-26,hips=y-16,grounded=p.ground>=0,coat_width=shape.width,tilt=tilt}
	lead,trail:=Vec{8,0},Vec{-7,0}
	hand1,hand2:=Vec{9,-21},Vec{-10,-21}
	switch pose {
	case .Idle:
		v.gait=0
	case .Run:
		s:=math.sin(p.stride)
		lift:=math.cos(p.stride)
		v.gait=s
		v.head+=1+abs(s)
		lead={5+8*s,-max(0,2*lift)}
		trail={-5-7*s,-max(0,-4*lift)}
		hand1={10-4*s,-20+4*s}
		hand2={-9+5*s,-22-4*s}
	case .Rise:
		v.head-=1.5
		lead={11,-8}
		trail={-9,-2}
		hand1={12,-29}
		hand2={-10,-24}
	case .Fall:
		v.head-=1.5
		lead={8,-1}
		trail={-9,-4}
		hand1={15,-23}
		hand2={-14,-26}
	case .Skid:
		// Wide heel plant and bent trailing knee. Both boot soles stay on
		// the simulated floor throughout the reversal, including low motion.
		v.head+=3
		v.collar+=3
		v.hips+=2
		lead={13,0}
		trail={-10,0}
		hand1={11,-17}
		hand2={-13,-19}
	case .Ride:
		// Boots remain on the original deck line; the lowered hips and wide
		// elbows read as balancing even in a fully motionless frame.
		v.head+=2
		v.collar+=3
		v.hips+=3
		lead={11,0}
		trail={-11,0}
		hand1={15,-25}
		hand2={-14,-26}
	case .Land:
		// The same fixed boot positions as standing. Only the upper
		// silhouette compresses and settles over the existing floor line.
	}
	v.head=y+(v.head-y)*shape.height
	v.collar=y+(v.collar-y)*shape.height
	v.hips=y+(v.hips-y)*shape.height
	if !reduced && pose==.Idle && p.ground>=0 {
		breath:=clamp(rest,0,1)
		v.collar-=1.05*breath
		v.coat_width+=0.06*breath
	}
	hand1={hand1.x*shape.width,hand1.y*shape.height}
	hand2={hand2.x*shape.width,hand2.y*shape.height}
	if p.ground<0 { lead.y*=shape.height; trail.y*=shape.height }
	v.foot_front={x+f*lead.x,y+lead.y}
	v.foot_rear={x+f*trail.x,y+trail.y}
	v.knee_front={(x+v.foot_front.x)*0.5+f*1.5,(v.hips+v.foot_front.y)*0.5}
	v.knee_rear={(x+v.foot_rear.x)*0.5-f*2,(v.hips+v.foot_rear.y)*0.5}
	v.hand_front={x+f*hand1.x+tilt*3,y+hand1.y}
	v.hand_rear={x+f*hand2.x+tilt*3,y+hand2.y}
	return v
}

HERO_OUTLINE :: rl.Color{6,13,24,255}
HERO_SHADOW :: rl.Color{109,136,145,255}
HERO_SCARF_DARK :: rl.Color{122,69,43,255}

hero_segment :: proc(a,b:Vec,s:f32,c:rl.Color) {
	rl.DrawLineEx(a,b,s,c)
	rl.DrawCircleV(a,s*0.5,c)
	rl.DrawCircleV(b,s*0.5,c)
}

hero_leg :: proc(hip,knee,foot:Vec,f:f32,near:bool) {
	ankle:=foot-Vec{0,4}
	c:=LIGHT if near else HERO_SHADOW
	hero_segment(hip,knee,9,HERO_OUTLINE)
	hero_segment(knee,ankle,9,HERO_OUTLINE)
	hero_segment(hip,knee,6,c)
	hero_segment(knee,ankle,6,c)
	x:=foot.x-5+f*1.5
	rl.DrawRectangleRounded({x-1,foot.y-7,13,7},0.35,4,HERO_OUTLINE)
	block(x+1,foot.y-6,10,4,c)
	block(x+1,foot.y-2,9,1,alpha(GOLD,150) if near else HERO_SHADOW)
}

draw_hero_avatar :: proc(p:Player,clock:f32,moving,rewinding:bool,turn:f32=0,at_beacon:bool=false,skid:f32=0,riding:bool=false) {
	reduced:=ui_reduce_motion()
	pose:=.Skid if skid!=0 && p.ground>=0 && !rewinding else hero_pose(p,moving)
	if riding && p.ground>=0 && !moving { pose=.Ride }
	rest:=hero_rest_breath(p,clock,moving,at_beacon && !rewinding,reduced)
	v:=hero_silhouette(p,pose,reduced,turn,rest,skid)
	x,f:=v.center,v.face
	if v.grounded { faint_shadow(x,p.body.y+p.body.height+3,22) }

	// High-chroma scarf remains readable without being the only stance cue.
	wave:=0 if reduced || pose==.Ride else (rest-0.5 if at_beacon && pose==.Idle && !rewinding else 2*math.sin(8*clock)+1.8*v.gait)
	tail:=Vec{x-f*29,v.collar+1+wave}
	fold:=Vec{x-f*20,v.collar+4+wave*0.7}
	knot:=Vec{x-f*7+v.tilt*3.8,v.collar+1}
	hero_segment(knot,fold,8,HERO_OUTLINE)
	hero_segment(fold,tail,8,HERO_OUTLINE)
	hero_segment(knot,fold,5,GOLD)
	hero_segment(fold,tail,5,GOLD)
	hero_segment(fold,{tail.x+f*3,tail.y+8},3,HERO_SCARF_DARK)

	shoulder:=Vec{x+v.tilt*3.3,v.collar+3}
	hero_segment(shoulder,v.hand_rear,8,HERO_OUTLINE)
	hero_segment(shoulder,v.hand_rear,5,HERO_SHADOW)
	hero_leg({x-f*4,v.hips},v.knee_rear,v.foot_rear,f,false)
	hero_leg({x+f*4,v.hips},v.knee_front,v.foot_front,f,true)
	coat:=v.coat_width
	if v.tilt==0 {
		rl.DrawRectangleRounded({x-11*coat,v.collar-1,22*coat,v.hips-v.collar+8},0.39,5,HERO_OUTLINE)
		rl.DrawRectangleRounded({x-9*coat,v.collar,18*coat,v.hips-v.collar+7},0.38,5,LIGHT)
	} else {
		// Rotate only the coat at the hip pivot. Pelvis, boots and collider
		// stay on their old coordinates; the scarf tails the true facing.
		h:=v.hips-v.collar
		rl.DrawRectanglePro({x,v.hips,22*coat,h+8},{11*coat,h+1},v.tilt*9,HERO_OUTLINE)
		rl.DrawRectanglePro({x,v.hips,18*coat,h+7},{9*coat,h},v.tilt*9,LIGHT)
	}
	block(x-6*coat,v.hips+1,12*coat,8,LIGHT)
	block(x-9*coat,v.hips-2,18*coat,4,GOLD)
	block(x+f*3-1,v.collar+2,2,max(2,v.hips-v.collar-3),HERO_SHADOW)
	hero_segment(shoulder+Vec{f*7,0},v.hand_front,7,HERO_OUTLINE)
	hero_segment(shoulder+Vec{f*7,0},v.hand_front,4,LIGHT)
	// A compact wrist lantern has no lighting or collision behavior.
	block(v.hand_front.x-2+f,v.hand_front.y-2,4,4,HERO_OUTLINE)
	block(v.hand_front.x-1+2*f,v.hand_front.y-1,2,2,TEAL)

	// Separate jaw, eye and hood outline read as a head, not a visor-sized torso.
	head_x:=x+f*2+v.tilt*4.2
	rl.DrawRectangleRounded({head_x-11,v.head-8,22,20},0.68,6,HERO_OUTLINE)
	rl.DrawRectangleRounded({head_x-9,v.head-7,18,17},0.65,6,LIGHT)
	rl.DrawRectangleRounded({head_x-5+f*3,v.head-2,10,8},0.56,5,HERO_OUTLINE)
	block(head_x+f*5-1,v.head,3,3,LIGHT)
	block(x-7+v.tilt*3.7,v.collar-1,14,3,GOLD)

	if rewinding {
		// Fixed redundant symbol. The limbs and face use actual historic snapshots;
		// this doesn't substitute an invented reverse animation or direction.
		for i in 0..<2 {
			a:=x-6+f32(i*8)
			line(a+4,v.head-13,a,v.head-17,4,HERO_OUTLINE)
			line(a,v.head-17,a+4,v.head-21,4,HERO_OUTLINE)
			line(a+4,v.head-13,a,v.head-17,1.7,TEAL)
			line(a,v.head-17,a+4,v.head-21,1.7,TEAL)
		}
	}
}
