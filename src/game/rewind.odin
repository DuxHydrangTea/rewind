package game

import timing "../timing"

checkpoint_player :: proc(g:^Game) -> Player {
	i:=g.level.checkpoint
	tile:=g.level.tiles[i]
	return {body={beacon(tile)-PW/2,tile.box.y-PH,PW,PH},ground=i,face=1,grace=COYOTE}
}

activate_checkpoint :: proc(g:^Game, i:int) {
	if i<=g.level.checkpoint { return }
	g.level.checkpoint=i
}

add_past :: proc(g:^Game) {
	g.history[g.history_at]={g.hero,g.ticks}
	if cable_station(g) { cable_capture(g) }
	if g.water.layout.basin_count>0 { g.water.air_history[g.history_at]=u16(g.water.air) }
	g.history_at=(g.history_at+1)%PAST_CAP
	g.history_count=min(g.history_count+1,PAST_CAP)
}

past_frame :: proc(g:^Game, sample:int) -> Past_Frame {
	assert(sample>=0 && sample<g.history_count)
	return g.history[timing.Ring_Back(g.history_at,sample,PAST_CAP)]
}

// UI takes an offset in samples. At 120 Hz, one sample lasts one step of Play.
history_ago :: proc(g:^Game, sample:int) -> Player {
	return past_frame(g,clamp(sample,0,g.history_count-1)).player if g.history_count>0 else g.hero
}

past_clear :: proc(g:^Game,p:Player) -> bool {
	b:=p.body
	projected:=b
	if p.ground==GROUND_AIR {
		gravity:=f32(-1) if g.annex_id>0 && annex_inversion_for(g,b) else 1
		projected.y+=clamp(p.vy+GRAVITY*STEP*gravity,-FALL_LIMIT,FALL_LIMIT)*STEP
	}
	if b.x<0 || b.x+b.width>g.level.width || b.y+b.height>=H-12-SPIKE_H ||
	   projected.y+projected.height>=H-12-SPIKE_H { return false }
	for t,i in g.level.tiles[:g.level.count] {
		if p.ground==i && g.devices.layout.crumble_count>0 && !device_tile_live(g,i) { return false }
		if !tile_active(g,i) { continue }
		if overlap(b,t.box) || overlap(b,spike_rect(t)) || overlap(projected,spike_rect(t)) { return false }
	}
	if p.ground>=0 && p.ground<g.level.count && g.level.tiles[p.ground].travel>0 {
		ferry:=g.level.tiles[p.ground].box
		if !(b.x<ferry.x+ferry.width && ferry.x<b.x+b.width && abs(b.y+b.height-ferry.y)<0.55) {
			return false
		}
	}
	if p.ground>=ECHO_BASE && p.ground<ECHO_BASE+g.count {
		e:=g.bodies[p.ground-ECHO_BASE]
		if e.ferry!=-1 && !(b.x<e.box.x+e.box.width && e.box.x<b.x+b.width && abs(b.y+b.height-e.box.y)<0.55) {
			return false
		}
	}
	for e in g.bodies[:g.count] { if overlap(b,e.box) { return false } }
	for box in extra_solids(g) { if overlap(b,box) { return false } }
	if g.annex_id>0 {
		for box in annex_solids(g) { if overlap(b,box) { return false } }
	}
	if g.rhythm.layout.group_count>0 && !rhythm_restore_clear(g,p,projected) { return false }
	if g.trace.layout.gate_count>0 && !trace_restore_clear(g,p,projected) { return false }
	beam:=beam_rect(g)
	return !overlap(b,beam) && !overlap(projected,beam) &&
	       (g.annex_id==0 || (!annex_hazard(g,b) && !annex_hazard(g,projected)))
}

beacon_slot :: proc(g:^Game, i:int) -> (Player,bool) {
	t:=g.level.tiles[i]
	p:=checkpoint_player(g)
	p.ground=i
	p.body.y=t.box.y-PH
	if t.travel!=0 || t.box.width<PW || t.box.height<=0 { return p,false }
	left,right:=t.box.x,t.box.x+t.box.width-PW
	anchor:=clamp(beacon(t)-PW/2,left,right)
	p.body.x=anchor
	if past_clear(g,p) && water_restore_clear(g,p,-1) { return p,true }
	best:=p
	distance:=max(f32)
	// Touching a boundary is legal. Check exact obstacle edges, not a grid
	// that can skip the only clear space. No echo has to be removed.
	boxes:=room_solids(g)
	for j in -3..<len(boxes)+g.level.count {
		edge:Rect
		switch j {
		case -3: edge=Rect{left+PW,p.body.y,1,PH}
		case -2: edge=Rect{right-1,p.body.y,1,PH}
		case -1: edge=beam_rect(g)
		case:
			if j<len(boxes) { edge=boxes[j] }
			else { edge=spike_rect(g.level.tiles[j-len(boxes)]) }
		}
		if edge.width<=0 || edge.height<=0 { continue }
		options:=[2]f32{clamp(edge.x-PW,left,right),clamp(edge.x+edge.width,left,right)}
		for x in options {
			d:=abs(x-anchor)
			if d>=distance { continue }
			p.body.x=x
			if past_clear(g,p) && water_restore_clear(g,p,-1) { best,distance=p,d }
		}
	}
	return best,distance<max(f32)
}

// Search current and earlier beacons first. A last-resort valid platform
// never skips forward past the currently lit checkpoint.
safe_beacon :: proc(g:^Game) -> Player {
	for i:=g.level.checkpoint; i>=0; i-=1 {
		if !g.level.tiles[i].flag { continue }
		if p,ok:=beacon_slot(g,i); ok { return p }
	}
	for i:=g.level.checkpoint; i>=0; i-=1 {
		if !tile_active(g,i) || g.level.tiles[i].flag { continue }
		if p,ok:=beacon_slot(g,i); ok { return p }
	}
	return checkpoint_player(g)
}

landing_hint :: proc(g:^Game,p:Player) -> (Rect,bool) {
	if p.ground>=0 { return {},false }
	tmp:=g^
	tmp.hero,tmp.rec,tmp.mode=p,nil,.Play
	for _ in 0..<100 {
		tmp.time+=STEP
		tmp.ticks+=1
		move_ferry(&tmp)
		if tmp.rhythm.layout.group_count>0 { rhythm_step(&tmp,{}) }
		if tmp.devices.layout.crumble_count>0 || tmp.devices.layout.belt_count>0 { device_step(&tmp) }
		if tmp.annex_id>0 { annex_tick(&tmp,{}) }
		if tmp.water.layout.basin_count>0 { water_step(&tmp,{}) }
		advance_player(&tmp,{})
		if tmp.water.layout.basin_count>0 { water_air_step(&tmp) }
		if tmp.mode!=.Play || hazard_kind(&tmp,tmp.hero.body)!=.None { return {},false }
		if tmp.hero.ground>=0 {
			b:=tmp.hero.body
			y:=b.y+b.height if !(tmp.annex_id>0 && annex_inversion_for(&tmp,b)) else b.y
			return {b.x,y,b.width,1},true
		}
	}
	return {},false
}

choose_past :: proc(g:^Game) -> (Player,int,bool) {
	best_sample:=-1
	best_distance:=max(int)
	exact_sample:=-1
	last_in_window:=-1
	for sample in 0..<g.history_count {
		f:=past_frame(g,sample)
		age:=g.ticks-f.tick
		if (g.water.layout.basin_count>0 || cable_station(g) || g.momentum_id>0 || g.ferry_id>0) && age>REWIND_TICKS { break }
		distance:=abs(REWIND_TICKS-age)
		last_in_window=sample
		if distance==0 { exact_sample=sample }
		if distance<best_distance && past_clear(g,f.player) && water_restore_clear(g,f.player,sample) &&
		   (!cable_station(g) || cable_restore_clear(g,f.player,sample)) &&
		   (g.momentum_id==0 || momentum_restore_clear(g,f.player)) {
			best_sample,best_distance=sample,distance
		}
	}
	if best_sample<0 { return safe_beacon(g),-1,false }
	p:=history_ago(g,best_sample)
	// A retained real target carries its actual velocity. If the nominal
	// oldest target was unsafe and selected a different pose, regain grip at
	// that valid pose instead of preserving drift into the abandoned path.
	if g.momentum_id>0 && best_sample!=last_in_window { p.vx,p.inertia=0,false }
	return p,best_sample,best_sample==exact_sample
}

// Playback answers "where did the actor travel?", independent of the
// safe restore address. Even unsafe old snapshots remain visible on the way.
rewind_path_end :: proc(g:^Game) -> int {
	oldest:=-1
	for sample in 0..<g.history_count {
		if g.ticks-past_frame(g,sample).tick>REWIND_TICKS { break }
		oldest=sample
	}
	return oldest
}

same_place :: proc(a,b:Player) -> bool {
	return a.body.x==b.body.x && a.body.y==b.body.y
}

rewind_frame :: proc(g:^Game,i:int) -> Player {
	sample:=g.rewind_route[i]
	return g.hero if sample<0 else history_ago(g,int(sample))
}

build_rewind_route :: proc(g:^Game) {
	g.rewind_route[0]=-1
	g.rewind_count=1
	last:=g.hero
	for sample in 0..=g.rewind_ago {
		p:=history_ago(g,sample)
		// Repeated identical positions (e.g. waiting at the beacon) add no
		// segment. Collapse them visually, without changing the chosen tick.
		if same_place(last,p) { continue }
		g.rewind_route[g.rewind_count]=i16(sample)
		g.rewind_count+=1
		last=p
	}
}

terminal_rewind :: proc(g:^Game) -> bool {
	return (!g.practice && g.lives<=0) || !g.restore_ok
}

rewind_transfer :: proc(g:^Game) -> f32 {
	if terminal_rewind(g) || g.rewind_count<=1 { return 0 }
	return 0 if same_place(rewind_frame(g,g.rewind_count-1),g.preview) else REWIND_TRANSFER
}

rewind_duration :: proc(g:^Game) -> f32 {
	return 0.30+(REWIND_TIME-0.30)*clamp(f32(g.rewind_count-1)/90.0,0,1)
}

start_rewind :: proc(g:^Game) {
	p,sample,exact:=choose_past(g)
	g.preview,g.preview_ago,g.preview_exact=p,sample,exact
	g.rewind_ago=rewind_path_end(g)
	build_rewind_route(g)
	cache_rewind_trail(g)
	g.restore_ok=past_clear(g,p) && water_restore_clear(g,p,sample) &&
		(!cable_station(g) || cable_restore_clear(g,p,sample))
	g.rewinds+=1
	if sample<0 { g.beacon_returns+=1 }
	if g.rewind_count<=1 {
		// Nothing to retrace. Do not show a rewind progress bar without a route.
		finish_rewind(g)
		if g.mode==.Play { g.beacon_notice=1.15 }
		return
	}
	g.timer,g.mode=rewind_duration(g)+rewind_transfer(g),.Rewinding
}

rewind_progress :: proc(g:^Game) -> f32 {
	return clamp(1-(g.timer-rewind_transfer(g))/rewind_duration(g),0,1)
}

rewind_arriving :: proc(g:^Game) -> bool {
	transfer:=rewind_transfer(g)
	return transfer>0 && g.timer<transfer*0.5
}

// Draw the actual player along the recorded route. The death position is
// the first point, followed by newest-to-oldest snapshots. Interpolate only
// between adjacent recorded frames, never across the endpoints of a jump.
rewind_actor :: proc(g:^Game, progress:f32) -> Player {
	if g.rewind_count<=1 { return g.hero }
	length:=g.rewind_count-1
	at:=clamp(progress,0,1)*f32(length)
	i:=min(int(at),length)
	if i==length { return rewind_frame(g,i) }
	a,b:=rewind_frame(g,i),rewind_frame(g,i+1)
	t:=at-f32(i)
	p:=b if t>=0.5 else a
	p.body.x=a.body.x+(b.body.x-a.body.x)*t
	p.body.y=a.body.y+(b.body.y-a.body.y)*t
	p.vy=a.vy+(b.vy-a.vy)*t
	if g.momentum_id>0 { p.vx=a.vx+(b.vx-a.vx)*t }
	p.squash=a.squash+(b.squash-a.squash)*t
	p.stride=a.stride+(b.stride-a.stride)*t
	return p
}

REWIND_DRAW_POINTS :: 30
cache_rewind_trail :: proc(g:^Game) {
	g.rewind_trail_count=min(REWIND_DRAW_POINTS,g.rewind_count)
	if g.rewind_ago<0 { g.rewind_trail_count=0 }
	for i in 0..<g.rewind_trail_count {
		at:=f32(i)/f32(max(1,g.rewind_trail_count-1))
		g.rewind_trail[i]=rw_box_center(rewind_actor(g,at).body)
	}
}

rewind_pose :: proc(g:^Game) -> Player {
	if rewind_arriving(g) { return g.preview }
	return rewind_actor(g,rewind_progress(g))
}

finish_rewind :: proc(g:^Game) {
	g.timer=0
	if terminal_rewind(g) {
		g.mode=.Over
		return
	}
	// The world clock and all preexisting corpses stay where they are.
	// Falling/vertical velocity is retained. Reacquire actual support rather
	// than inheriting a departed ferry, old corpse index or stale coyote window.
	p:=g.preview
	old_ground:=p.ground
	p.ground=GROUND_AIR
	test:=p.body
	test.y+=-0.5 if g.annex_id>0 && annex_inversion_for(g,p.body) else 0.5
	for t,i in g.level.tiles[:g.level.count] {
		if tile_active(g,i) && overlap(test,t.box) { p.ground=i; break }
	}
	if p.ground<0 {
		for e,i in g.bodies[:g.count] {
			if overlap(test,e.box) { p.ground=ECHO_BASE+i; break }
		}
	}
	if p.ground<0 {
		for b,i in extra_solids(g) {
			if overlap(test,b) { p.ground=AUX_BASE+i; break }
		}
	}
	if p.ground<0 && g.annex_id>0 {
		for b,i in annex_solids(g) { if overlap(test,b) { p.ground=ANNEX_BASE+i; break } }
	}
	if p.ground<0 && g.rhythm.layout.group_count>0 {
		for b,i in rhythm_solid_boxes(g) { if overlap(test,b) { p.ground=RHYTHM_BASE+i; break } }
	}
	if p.ground<0 && g.trace.layout.gate_count>0 {
		for b,i in trace_solid_boxes(g) { if overlap(test,b) { p.ground=TRACE_BASE+i; break } }
	}
	if p.ground<0 && old_ground>=0 { p.grace=0 }
	g.hero,g.mode=p,.Play
	water_restore_air(g)
	if cable_station(g) { cable_restore(g) }
	g.return_landing_time=0.85 if p.ground==GROUND_AIR else 0
	g.return_timer=RETURN_HINT if g.return_axis!=0 else 0
	if p.body.x<g.scroll || p.body.x+p.body.width>g.scroll+W {
		g.scroll=clamp(p.body.x-420,0,g.level.width-W)
	}
	// Start a continuous new track. A second rewind must not draw a phantom
	// jump across the timeline abandoned by the first rewind.
	g.history_at,g.history_count=0,0
}
