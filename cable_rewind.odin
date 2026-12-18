package main

cable_capture :: proc(g:^Game) {
	c:=&g.cable
	j:=c.trip
	c.history[g.history_at]={c.x_drift,u16(j.progress),u8(j.rail),
		u8(j.active) | u8(j.alternate)<<1,u8(c.drift_ticks),u8(c.remount)}
}
cable_past :: proc(g:^Game,sample:int) -> Cable_Sample {
	if sample<0 || sample>=g.history_count { return {} }
	return g.cable.history[(g.history_at-1-sample+PAST_CAP)%PAST_CAP]
}
cable_sample_trip :: proc(s:Cable_Sample) -> Cable_Trip {
	return {int(s.rail),int(s.progress),s.flags&2!=0,s.flags&1!=0}
}
cable_rewind_trip :: proc(g:^Game) -> Cable_Trip {
	if g.mode!=.Rewinding || g.rewind_count<=0 { return {} }
	if rewind_arriving(g) {
		j:=cable_sample_trip(cable_past(g,g.preview_ago))
		return j if cable_resume_grip(g,g.preview,j) else Cable_Trip{}
	}
	i:=clamp(int(rewind_progress(g)*f32(g.rewind_count-1)+0.5),0,g.rewind_count-1)
	k:=g.rewind_route[i]
	if k<0 { return g.cable.trip }
	return cable_sample_trip(cable_past(g,int(k)))
}
cable_release_trip :: proc(g:^Game) -> (Cable_Trip,int) {
	if g.mode!=.Play || g.hero.ground>=0 || cable_rider(g) { return {},0 }
	for i in 0..<min(8,g.history_count) {
		j:=cable_sample_trip(cable_past(g,i))
		if j.active { return j,i+1 }
	}
	return {},0
}

cable_resume_grip :: proc(g:^Game,p:Player,j:Cable_Trip) -> bool {
	if !j.active || j.rail<0 || j.rail>=g.cable.layout.rail_count { return false }
	r:=g.cable.layout.rails[j.rail]
	if j.progress<0 || j.progress>=r.ticks || j.alternate!=cable_branch(g,r.group) { return false }
	b:=cable_box(cable_point(r,j.progress,j.alternate))
	if abs(b.x-p.body.x)>0.02 || abs(b.y-p.body.y)>0.02 { return false }
	_,ok,_:=cable_sweep(g,b,cable_box(cable_point(r,j.progress+1,j.alternate)))
	return ok
}

cable_safe_detach :: proc(g:^Game,body:Rect) -> bool {
	// If a saved grip is invalid, release onto a real static support below.
	// Do not choose an arbitrary old suspended location over an open void,
	// nor leap forward to a point the actor never reached.
	feet:=body.y+body.height
	below:=f32(140)
	bank:=false
	for t,i in g.level.tiles[:g.level.count] {
		b:=t.box
		if t.travel!=0 || !tile_active(g,i) || b.width<PW || b.y<feet ||
		   body.x+2<b.x || body.x+body.width-2>b.x+b.width { continue }
		if b.y-feet<=below { below,bank=b.y-feet,true }
	}
	if !bank { return false }
	q:=body
	q.y+=below
	_,safe,_:=cable_sweep(g,body,q)
	return safe
}

cable_restore_clear :: proc(g:^Game,p:Player,sample:int) -> bool {
	j:=cable_sample_trip(cable_past(g,sample))
	if !j.active { return true }
	return cable_resume_grip(g,p,j) || cable_safe_detach(g,p.body)
}
cable_restore :: proc(g:^Game) {
	c:=&g.cable
	s:=cable_past(g,g.preview_ago)
	j:=cable_sample_trip(s)
	c.trip={}
	c.x_drift,c.drift_ticks,c.remount=s.x_drift,int(s.drift_ticks),int(s.remount)
	if cable_resume_grip(g,g.hero,j) {
		c.trip=j
		g.hero.ground,g.hero.vy,g.hero.grace,g.hero.buffer=GROUND_AIR,0,0,0
		g.return_timer,g.return_landing_time=0,0
	} else if j.active {
		c.remount=10
		c.x_drift,c.drift_ticks=0,0
		g.hero.vy,g.hero.grace,g.hero.buffer=0,0,0
	}
}
