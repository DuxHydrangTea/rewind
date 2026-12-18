package game

import "core:math"

Trip_Kind :: enum {None, No_Jump, Departed_Ferry, Slick_Coast, Beam_Shutter}

// Geometry is for a local drawing only; there is no input log, profile,
// timeline, or cross-run retention. The old ferry marker is the actual
// historical foot span, not an invented past ferry rectangle.
Trip_Evidence :: struct {
	kind:Trip_Kind,
	pose:Rect,
	supported:bool,
	support,former_deck,current_deck:Rect,
	distance:f32, // rounded, signed pixels, and only for observed Slick coasting
	jump_edge,late_press,laser:bool,
}

Trip_Sample :: struct {
	valid,neutral_axis,jump_edge,supported,slick:bool,
	tick,serial,ground:int,
	pose,support,beam:Rect,
	vy,vx,grace,buffer:f32,
}

Trip_Observer :: struct {
	departed,jump_edge,late_edge,slick_departed:bool,
	departure_pose,departure_support:Rect,
	slick_distance:f32,
}

trip_feet_on :: proc(p,b:Rect) -> bool {
	return b.width>0 && b.height>0 && p.x<b.x+b.width && b.x<p.x+p.width &&
	       abs(p.y+p.height-b.y)<=0.55
}

trip_support :: proc(g:^Game,p:Player) -> (Rect,bool) {
	if p.ground<0 { return {},false }
	if p.ground<g.level.count {
		b:=g.level.tiles[p.ground].box
		return b,tile_active(g,p.ground) && trip_feet_on(p.body,b)
	}
	boxes:=room_solids(g)
	if p.ground>=len(boxes) { return {},false }
	b:=boxes[p.ground]
	return b,trip_feet_on(p.body,b)
}

// The caller invokes this only on the live object immediately before
// passing a selected attempt's original Controls to the native step.
trip_sample :: proc(g:^Game,neutral_axis:bool,jump_edge:=false) -> Trip_Sample {
	if g.mode!=.Play { return {} }
	p:=g.hero
	b,attached:=trip_support(g,p)
	// The death step appends an echo that can shorten the beam. Capture the
	// exact existing cohort's footprint, not the post-death blocker.
	beam:=beam_footprint(g) if g.stage==4 else Rect{}
	return {valid=true,neutral_axis=neutral_axis,jump_edge=jump_edge,supported=attached,
	        slick=attached && momentum_material_for(g,p)==.Slick,tick=g.ticks,serial=g.serial,
	        ground=p.ground,pose=p.body,support=b,beam=beam,vy=p.vy,vx=p.vx,grace=p.grace,buffer=p.buffer}
}

trip_consumed_jump :: proc(b:Trip_Sample,p:Player) -> bool {
	// A legal buffered jump can hit a flush ceiling in the same tick, so
	// upward displacement and final vy alone cannot prove no impulse.
	return (b.ground>=0 || b.grace>STEP) && (b.jump_edge || b.buffer>STEP) &&
	       p.buffer==0 && p.grace==0
}

trip_observe_air :: proc(o:^Trip_Observer,b:Trip_Sample,p:Player,supported:bool) {
	if supported {
		o.departed,o.jump_edge,o.late_edge=false,false,false
		return
	}
	// These measurements cannot reliably prove every impulse in every
	// device. Upward departure is deliberately ineligible for this cue.
	if p.vy<0 || p.body.y<b.pose.y-0.04 || trip_consumed_jump(b,p) {
		o.departed,o.jump_edge,o.late_edge=false,false,false
		return
	}
	if b.supported && p.ground==GROUND_AIR {
		o.departed=true
		o.departure_pose,o.departure_support=b.pose,b.support
		o.jump_edge,o.late_edge=b.jump_edge,false
	} else if o.departed && b.jump_edge {
		o.jump_edge=true
		// The native step decrements grace before checking the jump buffer.
		if b.ground==GROUND_AIR && b.grace<=STEP && p.ground==GROUND_AIR {
			o.late_edge=true
		}
	}
}

trip_observe_slick :: proc(o:^Trip_Observer,b:Trip_Sample,g:^Game,supported:bool) {
	p:=g.hero
	if !b.neutral_axis || b.jump_edge || p.vy<0 || trip_consumed_jump(b,p) {
		o.slick_distance,o.slick_departed=0,false
		return
	}
	if b.slick && supported && b.ground==p.ground && momentum_material_for(g,p)==.Slick {
		dx:=p.body.x-b.pose.x
		if dx*b.vx<=0 || abs(dx)>SPEED*STEP+0.02 {
			o.slick_distance,o.slick_departed=0,false
			return
		}
		if dx*o.slick_distance<0 { o.slick_distance=0 }
		o.slick_distance=clamp(o.slick_distance+dx,-4096,4096)
		o.slick_departed=false
	} else if b.slick && p.ground==GROUND_AIR && abs(o.slick_distance)>=0.5 {
		o.slick_departed=true
	} else if !o.slick_departed || supported {
		o.slick_distance,o.slick_departed=0,false
	}
}

trip_observe_restore :: proc(g:^Game) -> Trip_Evidence {
	n:=g.rewind_ago
	if g.mode!=.Rewinding || !g.restore_ok || (!g.practice && g.lives<=0) ||
	   n<0 || n>=g.history_count || g.preview_ago==n { return {} }
	p:=past_frame(g,n).player
	if p.ground>=0 && p.ground<g.level.count {
		t:=g.level.tiles[p.ground]
		// Ground is the native, recorded support index, not proximity.
		if t.travel>0 && (!tile_active(g,p.ground) || !trip_feet_on(p.body,t.box)) && !past_clear(g,p) {
			return {kind=.Departed_Ferry,pose=p.body,supported=true,support=t.box,
			        former_deck={p.body.x,p.body.y+p.body.height,p.body.width,4},
			        current_deck=t.box}
		}
	}
	return {}
}

// Updates only a small local aggregate; never writes to Game or changes a tick.
trip_decide :: proc(o:^Trip_Observer,b:Trip_Sample,g:^Game) -> Trip_Evidence {
	if o==nil || !b.valid { return {} }
	if g.ticks!=b.tick+1 || g.serial<b.serial || g.serial>b.serial+1 {
		o^={}
		return {}
	}
	death:=g.serial==b.serial+1 && g.death_seen && g.death_tick==g.ticks
	defer if death { o^={} }
	p:=g.hero
	_,supported:=trip_support(g,p)
	trip_observe_air(o,b,p,supported)
	trip_observe_slick(o,b,g,supported)
	if !death { return {} }
	if g.death_kind==.Laser && g.stage==4 && g.count>0 {
		mark:=g.bodies[g.count-1].box
		if overlap(mark,b.beam) {
			return {kind=.Beam_Shutter,pose=mark,supported=supported,support=b.beam,laser=true}
		}
	}
	if e:=trip_observe_restore(g); e.kind!=.None { return e }
	if g.death_kind!=.Void || g.mode!=.Rewinding { return {} }
	if o.slick_departed {
		return {kind=.Slick_Coast,pose=o.departure_pose,supported=o.departed,
		        support=o.departure_support,distance=math.round(o.slick_distance)}
	}
	if o.departed {
		return {kind=.No_Jump,pose=o.departure_pose,supported=true,support=o.departure_support,
		        jump_edge=o.jump_edge,late_press=o.late_edge}
	}
	return {}
}
