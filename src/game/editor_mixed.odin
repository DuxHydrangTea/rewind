package game

import workshop "../workshop"

Editor_Template :: enum {Blank, Ferry, Basin_Cable, Wind_Shutter, Trace_Cable, Trace_Valve}
editor_mixed_template :: proc(kind:Editor_Template) -> Editor_Room {
	r:=editor_default()
	r.mix=true
	switch kind {
	case .Basin_Cable:
		// Walk through a tide pool, then cross a gap on the cable. Sparse
		// authored IDs make the separate basin and branch links visible.
		r.checkpoint=ED_COLS*8+15
		for x in 8..<14 { r.cells[ED_COLS*9+x]=.Empty }
		_=editor_tide_paint(&r,2,ED_COLS*8+4,ED_COLS*8+6,0x05)
		_=editor_tide_valve(&r,2,ED_COLS*8+3,1)
		r.cable_rails[0]={u8(ED_COLS*8+8),u8(ED_COLS*8+15),u8(ED_COLS*8+17),4,120}
		r.cable_switch[3]=u8(ED_COLS*8+6)
	case .Wind_Shutter:
		// Crosswind pushes toward the doorway; its dark (open) half is
		// long enough to pass from a stop. The far restart is in dry air.
		r.checkpoint=ED_COLS*8+12
		for x in 6..=8 { editor_place(&r,.Wind,ED_COLS*8+x,5) }
		_=editor_beat_put(&r,.Shutter,ED_COLS*8+9,1,false,240,40)
	case .Trace_Cable:
		r=editor_trace_starter()
		r.mix=true
		row:=ED_COLS*8
		r.checkpoint=row+9
		// The closed optical gate crosses the cable's only route.
		for x in 11..<16 { r.cells[row+ED_COLS+x]=.Empty }
		r.cable_rails[0]={u8(row+10+1),u8(row+16+1),0,0,96}
	case .Trace_Valve:
		r=editor_trace_starter()
		r.mix=true
		row:=ED_COLS*8
		_=editor_tide_paint(&r,1,row+8,row+11,0x05)
		_=editor_tide_valve(&r,1,row+9,2)
	case .Blank: return editor_default()
	case .Ferry: return editor_template()
	}
	return r
}

Editor_Action_Target :: struct {box:Rect,region:workshop.Action_Region}
ED_MIX_TARGETS :: 1+2*ED_TIDE_CAP+ED_BEAT_BRAKES+ED_CABLE_RAILS+2*ED_CABLE_GROUPS+MAX_BELTS+ED_TRACE_CAP
editor_action_region :: proc(b:Rect,dx:f32=0,dy:f32=0) -> workshop.Action_Region {
	return {b.x-dx,b.x+b.width+dx,b.y-dy,b.y+b.height+dy,0}
}
editor_water_max_box :: proc(r:^Editor_Room,i:int) -> Rect {
	z:=r.tide[i]
	if z.first==0 { return {} }
	b:=editor_tide_box(z)
	preset:=(z.tune>>4)&3
	if r.valves[i].cell!=0 { preset=max(preset,r.valves[i].depth) }
	d:=editor_tide_depth(preset,b)
	return {b.x,b.y+b.height-d,b.width,d}
}
// Ground-dependent actions use exact spatial ranges but no reachability
// claim: a floor, phase, closed gate or remount cooldown can still hide one.
editor_mixed_check :: proc(r:^Editor_Room,report:^Editor_Check) {
	targets:[ED_MIX_TARGETS]Editor_Action_Target
	n:=0
	if r.switch_cell>=0 {
		b:=report.level.editor_switch
		targets[n]={b,editor_action_region(b,PW/2,PH/2)}; n+=1
	}
	for v in report.water.valves[:report.water.valve_count] {
		a:=editor_action_region(v.box)
		a.radius=48
		targets[n]={v.box,a}; n+=1
	}
	for z,i in r.tide {
		if z.tune&64==0 { continue }
		b:=editor_water_max_box(r,i)
		if b.height<=0 { continue }
		a:=editor_action_region(b,PW/2-4,0)
		a.top-=PH/2-10; a.bottom-=PH/2-13
		targets[n]={b,a}; n+=1
	}
	for v in report.rhythm.brakes[:report.rhythm.brake_count] {
		b:=v.box
		a:=editor_action_region(b,PW/2-6,0)
		a.top,a.bottom=b.y-PH/2-8,b.y-PH/2+8
		targets[n]={b,a}; n+=1
	}
	for v in report.cable.rails[:report.cable.rail_count] {
		p:=v.start
		b:=cable_box(p)
		targets[n]={b,{p.x-42,p.x+42,p.y+PH/2-26,p.y+PH/2+26,0}}; n+=1
	}
	for v in report.cable.switches[:report.cable.switch_count] {
		b:=v.box
		targets[n]={b,editor_action_region(b,PW/2+10,PH/2)}; n+=1
	}
	for v in report.cable.selectors[:report.cable.selector_count] {
		b:=v.box
		a:=editor_action_region(b,PW/2-6,0)
		y:=b.y+b.height/2-PH/2
		a.top,a.bottom=y-9,y+9
		targets[n]={b,a}; n+=1
	}
	for v in report.devices.belts[:report.devices.belt_count] {
		if !v.carry { continue }
		b:=report.level.tiles[v.tile].box
		a:=editor_action_region(b,PW/2,0)
		a.top,a.bottom=b.y-PH/2,b.y-PH/2
		targets[n]={b,a}; n+=1
	}
	trace_first:=n
	for v in report.trace.buttons[:report.trace.button_count] {
		a:=editor_action_region(v.box)
		a.radius=48 // Ready affects eligibility, not this static reach advisory.
		targets[n]={v.box,a}; n+=1
	}
	for a,i in targets[:n] {
		for b in targets[:i] {
			if !workshop.Action_Regions_Overlap(a.region,b.region) { continue }
			report.mixed_action_warning=true
			report.mixed_trace_action_warning=report.mixed_trace_action_warning || i>=trace_first
			editor_mark_box(report,a.box)
			editor_mark_box(report,b.box)
		}
	}
	editor_mixed_restart_check(r,report)
}

editor_mixed_restart_check :: proc(r:^Editor_Room,report:^Editor_Check) {
	for marker in ([2]int{r.spawn,r.checkpoint}) {
		if !editor_cell_valid(marker) { continue }
		b:=editor_actor_box(marker)
		// Include roughly one neighbor step without asserting a precise
		// future trajectory. Check both phase halves and legal valve ends.
		b.x-=24; b.width+=48; b.y-=12; b.height+=19
		wet,wind,beat:Rect
		for _,i in r.tide {
			p:=editor_water_max_box(r,i)
			if p.height>0 && overlap(b,p) { wet=p; break }
		}
		for v in report.devices.winds[:report.devices.wind_count] {
			if overlap(b,v.box) { wind=v.box; break }
		}
		for parts in ([2][]Rhythm_Block{report.rhythm.shutters[:report.rhythm.shutter_count],
				report.rhythm.platforms[:report.rhythm.platform_count]}) {
			for v in parts { if overlap(b,v.box) { beat=v.box; break } }
		}
		if int(wet.width>0)+int(wind.width>0)+int(beat.width>0)<2 { continue }
		report.mixed_restart_warning=true
		editor_mark(report,marker)
		for p in ([3]Rect{wet,wind,beat}) { editor_mark_box(report,p) }
	}
}
