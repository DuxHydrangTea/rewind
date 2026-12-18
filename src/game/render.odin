package game

import "core:math"
import rl "vendor:raylib"

alpha :: proc(c:rl.Color, a:f32) -> rl.Color {
	res:=c
	res.a=u8(clamp(a,0,255))
	return res
}

block :: proc(x,y,w,h:f32, color:rl.Color) {
	rl.DrawRectangleRec({x,y,w,h},color)
}

line :: proc(ax,ay,bx,by,thickness:f32,color:rl.Color) {
	rl.DrawLineEx({ax,ay},{bx,by},thickness,color)
}

Render_Geometry :: struct {
	shadow:[7]f32,
	shatter:[32]Vec,
	ready:bool,
}
render_geometry:Render_Geometry
render_geometry_init :: proc() {
	if render_geometry.ready { return }
	for i in -3..=3 { render_geometry.shadow[i+3]=math.sqrt(1-f32(i*i)*0.072) }
	for &d,i in render_geometry.shatter {
		a:=f32(i)*2.4
		v:=f32(i*73%170)+80
		d={v*math.cos(a),v*math.sin(a)}
	}
	render_geometry.ready=true
}

faint_shadow :: proc(x,y,width:f32) {
	render_geometry_init()
	for i in -3..=3 {
		radius:=render_geometry.shadow[i+3] if !perf_reference_render else math.sqrt(1-f32(i*i)*0.072)
		half := width * radius
		block(x-half,y+f32(i),half*2,1,alpha(INK,125))
	}
}

actor :: proc(p:Player,clock:f32,moving:bool=true,rewinding:bool=false,turn:f32=0,at_beacon:bool=false) {
	draw_hero_avatar(p,clock,moving,rewinding,turn,at_beacon)
}

spike_belt :: proc(x,y,w:f32) {
	if w<=0 { return }
	count:=max(1,int(w/18))
	step_x:=w/f32(count)
	block(x,y-3,w,5,alpha(HOT,160))
	for i in 0..<count {
		left:=x+f32(i)*step_x
		tip:=left+step_x/2
		rl.DrawTriangle({left,y},{left+step_x,y},{tip,y-SPIKE_H},HOT)
		rl.DrawTriangle({left,y},{tip,y-1},{tip,y-SPIKE_H},alpha(INK,85))
		line(left,y,tip,y-SPIKE_H,1.3,alpha(LIGHT,185))
	}
}

cliff :: proc(t:Tile) {
	r:=t.box
	x,y,w:=r.x,r.y,r.width
	rl.DrawRectangleGradientV(i32(x),i32(y),i32(w),i32(r.height),SLATE,INK)
	// Chipped basalt columns. Pattern anchored to the tile, not camera pixels.
	for i in 0..<int(w/49) {
		a:=x+f32(i*49)
		d:=f32((i*53+int(x))%92)
		block(a+1,y+13,47,r.height-14,alpha(INK,48+d))
		line(a+1,y+18,a+1,y+62+d,2,alpha(INK,130))
		block(a+8,y+21+d,3,7+d*0.2,alpha(TEAL,47))
		if i%3==0 {
			line(a+7,y+7,a+27,y+31,2,alpha(LIGHT,38))
			line(a+27,y+31,a+27,y+48,2,alpha(LIGHT,38))
		}
	}
	block(x,y,w,11,SLATE)
	block(x,y,w,3,alpha(LIGHT,201))
	block(x+3,y+12,w-6,3,alpha(INK,170))
	for i in 0..<int(w/24) {
		a:=x+f32(i*24)
		block(a+4,y+6,12,2,alpha(TEAL,66))
	}
	for i in 0..<2 {
		a:=x+3+f32(i)*(w-9)
		block(a,y+5,6,8,LIGHT)
		block(a+1,y+16,4,24,alpha(TEAL,85))
	}
	spike_belt(x+w-t.spikes,y,t.spikes)
}

ferry :: proc(t:Tile, clock:f32) {
	r:=t.box
	for i in 0..<int((t.travel+r.width)/16) {
		block(t.base+f32(i*16),r.y+12,6,2,alpha(TEAL,180))
	}
	rl.DrawRectangleRounded(r,0.4,4,INK)
	block(r.x+4,r.y,r.width-8,4,TEAL)
	for i in 0..<3 {
		a:=r.x+r.width/2+f32(i-1)*38
		block(a-12,r.y+12,24,4,SLATE)
		block(a-8,r.y+23,16,2,alpha(TEAL,165+90*math.sin(clock*5)))
	}
}

flag :: proc(t:Tile,active:bool,clock:f32) {
	x,y:=beacon(t),t.box.y
	col:=TEAL if active else LIGHT
	faint_shadow(x,y+3,15)
	block(x-1,y-75,3,75,alpha(col,190))
	rl.DrawCircleGradient({x,y-72},27,alpha(col,65),alpha(col,0))
	rl.DrawTriangle({x,y-74},{x,y-55},{x+28,y-64+2*math.sin(clock*5)},col)
}

gateway :: proc(pos:Vec, clock:f32) {
	a:=clock*65
	pulse:=math.sin(clock*3) if ui_flash_enabled() else 0
	rl.DrawCircleGradient(pos,92+8*pulse,alpha(GOLD,108),alpha(GOLD,0))
	rl.DrawCircleGradient(pos,36,alpha(INK,220),alpha(GOLD,12))
	for i in 0..<3 {
		start:=a+f32(i*120)
		rl.DrawRing(pos,31+pulse,34+pulse,start,start+95,32,GOLD)
		rl.DrawRing(pos,40,41,100-start,130-start,20,LIGHT)
	}
	rl.DrawRing(pos,25,26,0,360,48,alpha(LIGHT,190))
	d:=pos.y+pulse*3
	line(pos.x-5,d-11,pos.x+6,d,4,LIGHT)
	line(pos.x+6,d,pos.x-5,d+11,4,LIGHT)
	block(pos.x-32,pos.y+50,64,5,GOLD)
}

shatter :: proc(g:^Game,vw:Render_View) {
	render_geometry_init()
	b:=g.hero.body
	elapsed:=rewind_progress(g)*0.5
	count:=perf_particles(32)
	for i in 0..<count {
		d:=render_geometry.shatter[i]
		if perf_reference_render {
			a:=f32(i)*2.4
			v:=f32(i*73%170)+80
			d={v*math.cos(a),v*math.sin(a)}
		}
		dx:=d.x*elapsed
		dy:=(d.y-150)*elapsed+350*elapsed*elapsed
		size:=f32(4+i%7)*(1-0.5*elapsed)
		x,y:=b.x+PW/2+dx,b.y+PH/2+dy
		if !render_rect_seen(vw,{x,y,size,size}) { continue }
		col:=LIGHT if i%3==0 else TEAL
		block(x,y,size,size,alpha(col,max(0,130-260*elapsed)))
	}
}

world :: proc(g:^Game,t:^Training=nil,low_detail:bool=false) {
	scroll:=ui_room_scroll(g)
	vw:=render_view_at(scroll)
	rl.BeginMode2D({target={scroll,0},zoom=1})
	defer rl.EndMode2D()
	if g.water_id>0 { draw_water_backdrop(g) }
	if g.rhythm_id>0 { draw_rhythm_backdrop(g) }
	if g.cable_id>0 && g.mode!=.Cable_Menu { draw_cable_backdrop(g) }
	if g.trace_id>0 && g.mode!=.Trace_Menu { draw_trace_backdrop(g) }
	if g.momentum_id>0 { draw_momentum_backdrop(g) }
	if g.ferry_id>0 { draw_dispatch_backdrop(g) }
	if g.pack!=nil && g.mode!=.Pack_Menu {
		if g.pack.echo_links { draw_echo_links_backdrop(g) }
		else if g.pack.district { draw_lien_khu_backdrop(g) }
		else { draw_pack_room_backdrop(g) }
	}
	has_crumble:=g.devices.layout.crumble_count>0
	rest_index:=beacon_rest_index(g)
	for t,i in g.level.tiles[:g.level.count] {
		if story_gate_tile(g,i) || (g.ferry_id>0 && i==g.ferry.gate_tile) { continue }
		if g.ferry_id>0 && i==g.ferry.layout.tile {
			if !low_detail { draw_dispatch_ferry(g) }
			continue
		}
		if has_crumble && !device_tile_live(g,i) { continue }
		if custom_physics(g) && t.box.height==0 && t.spikes>0 {
			if render_x_seen(vw,t.box.x,t.box.x+t.spikes) { spike_belt(t.box.x,t.box.y,t.spikes) }
			continue
		}
		if t.travel>0 {
			if !tile_active(g,i) || !render_tile_seen(vw,t) { continue }
			ferry(t,g.time)
			if g.level.high_ferry==i { center_text("HIGH ROUTE",t.box.x+t.box.width/2,t.box.y+29,1.25,GOLD) }
			continue
		}
		if i>0 && !custom_physics(g) && g.annex_id==0 && g.water_id==0 && g.momentum_id==0 && g.ferry_id==0 {
			k:=i-1
			for k>=0 && g.level.tiles[k].travel>0 { k-=1 }
			if k>=0 {
				prev:=g.level.tiles[k].box
				x:=prev.x+prev.width
				if render_x_seen(vw,x,t.box.x) { spike_belt(x,H-12,t.box.x-x) }
			}
		}
		if render_tile_seen(vw,t) { cliff(t) }
		if t.flag {
			x:=beacon(t)
			if i==rest_index {
				side:=f32(1) if x+42<=t.box.x+t.box.width else (-1 if x-42>=t.box.x else 0)
				if render_x_seen(vw,x-42,x+42) { draw_rest_beacon(x,t.box.y,true,side) }
			} else if render_x_seen(vw,x-30,x+30) { flag(t,i<=g.level.checkpoint,g.time) }
		}
	}
	if !low_detail && g.momentum_id>0 { draw_momentum_surfaces(g) }
	if !low_detail && g.ferry_id>0 { draw_dispatch_pads(g); draw_dispatch_interlock(g) }
	if g.water.layout.basin_count>0 { draw_water_volumes(g) }
	if g.rhythm.layout.group_count>0 { draw_rhythm_world(g) }
	if cable_station(g) { draw_cable_devices(g) }
	if g.trace.layout.zone_count>0 { draw_trace_devices(g,low_detail) }
	if g.level.portal.x>=0 && render_x_seen(vw,g.level.portal.x-104,g.level.portal.x+104) { gateway(g.level.portal,g.time) }
	if t!=nil { training_draw_marks(g,t) }
	if custom_physics(g) { editor_mechanism_draw(g) }
	if g.annex_id>0 { annex_draw(g) }
	else if g.remix_id==0 && !custom_physics(g) && g.wind_id==0 && g.water_id==0 && g.rhythm_id==0 && g.cable_id==0 && g.trace_id==0 && g.momentum_id==0 && g.ferry_id==0 {
		draw_mechanisms(g)
		if t==nil || t.kind==.None || t.kind==.Echo { draw_clue(g) }
		draw_etchings(g)
	}
	if story_live(g) { draw_story_world(g) }
	draw_trap_bounds(g)
	if g.devices.layout.wind_count>0 || g.devices.layout.crumble_count>0 || g.devices.layout.belt_count>0 { draw_station_devices(g) }
	if g.rec!=nil && g.ghost_enabled { draw_best_ghost(g.rec,g) }
	if g.mode==.Rewinding { draw_past(g) }
	if g.fade>0 && render_echo_seen(vw,g.fading) { draw_echo(g.fading,g.time,g.fade/0.48) }
	holder:=plate_holder(g)
	for e,i in g.bodies[:g.count] {
		if !render_echo_seen(vw,e) { continue }
		draw_echo(e,g.time,1)
		draw_echo_top(e.box,1)
		if ui_high_contrast() { ui_high_rail(e.box,true) }
		if i==holder { center_text("PLATE",e.box.x+PW/2,e.box.y-48,1.25,GOLD) }
		if e.pulse_due>0 { center_text("CHARGING",e.box.x+PW/2,e.box.y-47,1.25,GOLD) }
	}
	ui_assist_world(g)
	if g.mode==.Rewinding {
		if ui_flash_enabled() && !ui_reduce_motion() && rewind_progress(g)<0.40 { shatter(g,vw) }
		if ui_flash_enabled() && rewind_transfer(g)>0 && g.timer<REWIND_TRANSFER {
			p:=rewind_pose(g)
			center:=Vec{p.body.x+PW/2,p.body.y+PH/2}
			strength:=1-abs(g.timer/REWIND_TRANSFER-0.5)*2
			rl.DrawCircleGradient(center,48,alpha(TEAL,140*strength),alpha(TEAL,0))
		}
		if !low_detail { draw_world_actor(g,rest_index) }
		x:=g.hero.body.x+PW/2
		if x<g.scroll+35 || x>g.scroll+W-35 {
			mark:=clamp(x,g.scroll+62,g.scroll+W-62)
			center_text("LAST ECHO",mark,H-98,1.25,TEAL)
			rewind_icon(mark-12,H-111,8,TEAL)
		}
	} else if !low_detail { draw_world_actor(g,rest_index) }
}

// This is deliberately the same actor pass for the 100% reference and the
// native overlay at lower world resolutions. It never changes pose/state.
draw_world_actor :: proc(g:^Game,rest_index:int) {
	if g.mode==.Rewinding {
		p:=rewind_pose(g)
		duration:=f32(max(0,g.rewind_count-1))*STEP
		prev:=rewind_actor(g,max(0,rewind_progress(g)-0.018))
		j:Cable_Trip
		if cable_station(g) { j=cable_rewind_trip(g) }
		if j.active && j.rail>=0 && j.rail<g.cable.layout.rail_count {
			rail:=g.cable.layout.rails[j.rail]
			if g.mixed.enabled { draw_lien_khu_contour(lien_khu_grip_contour(p,rail,j,0)) }
			draw_cable_rider_pose(p,rail,j,true)
		} else {
			moving:=abs(p.stride-prev.stride)>0.001
			if g.mixed.enabled { draw_lien_khu_contour(lien_khu_hero_contour(p,moving,0,false)) }
			actor(p,g.time-duration*rewind_progress(g),moving,true)
		}
	} else if g.mode!=.Over {
		moving:=g.history_count>0 && abs(g.hero.stride-history_ago(g,0).stride)>0.001
		if cable_rider(g) {
			if g.mixed.enabled {
				j:=g.cable.trip
				draw_lien_khu_contour(lien_khu_grip_contour(g.hero,g.cable.layout.rails[j.rail],j,0))
			}
			draw_cable_avatar(g)
		} else if j,age:=cable_release_trip(g); cable_station(g) && j.active && j.rail>=0 && j.rail<g.cable.layout.rail_count {
			rail:=g.cable.layout.rails[j.rail]
			if g.mixed.enabled { draw_lien_khu_contour(lien_khu_grip_contour(g.hero,rail,j,age)) }
			draw_cable_release_pose(g.hero,rail,j,age)
		} else {
			turn,rest:=hero_turn_live(g),hero_at_rest_beacon(g,rest_index)
			if g.mixed.enabled { draw_lien_khu_contour(lien_khu_hero_contour(g.hero,moving,turn,rest)) }
			if skid:=momentum_skid(g); skid!=0 {
				draw_hero_avatar(g.hero,g.time,moving,false,skid=skid)
			} else if dispatch_riding(g) {
				draw_hero_avatar(g.hero,g.time,moving,false,riding=true)
			} else { actor(g.hero,g.time,moving,turn=turn,at_beacon=rest) }
		}
		if g.mixed.enabled { draw_lien_khu_depth(g,g.hero) }
	}
}

// Optional environmental fragments; toggled with N and never pause motion.
draw_etchings :: proc(g:^Game) {
	if !g.lore_enabled { return }
	stories:=[ROOM_COUNT]string{
		"THE FIRST KEEPER NEVER CLIMBED ALONE",
		"BUILD A BRIDGE FOR THE ONE BEHIND YOU",
		"THE FERRY REMEMBERS EVERY PASSENGER",
		"TWO PATHS. ONE WAY HOME.",
		"THE DARK HAS LEARNED TO COUNT",
	}
	for i in 0..<4 {
		x:=184+f32(i*11)
		line(x,342,x+9,355,1.4,alpha(GOLD,130))
		line(x+9,355,x+5,366,1.4,alpha(GOLD,130))
	}
	label(stories[g.stage],181,382,1.15,alpha(GOLD,205))
}
