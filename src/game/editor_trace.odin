package game

import workshop "../workshop"

ED_TRACE_CAP :: workshop.TRACE_CHANNEL_CAP
ED_TRACE_MIN_TICKS :: workshop.TRACE_RECORD_MIN
ED_TRACE_MAX_TICKS :: workshop.TRACE_RECORD_MAX
ED_TRACE_GATE_MAX :: workshop.TRACE_GATE_MAX
#assert(ED_TRACE_CAP==TRACE_CHANNELS && ED_TRACE_CAP<=TRACE_LINKS && ED_TRACE_CAP<=TRACE_GATES)
#assert(ED_TRACE_MAX_TICKS==TRACE_POSES)
Editor_Trace_Channel :: workshop.Trace_Channel
Editor_Trace_Zone :: workshop.Trace_Zone
editor_trace_present :: workshop.Has_Trace
editor_trace_zone_put :: workshop.Put_Trace_Zone

editor_trace_starter :: proc() -> Editor_Room {
	r:=editor_default()
	row:=ED_COLS*8
	r.cells[row+6]=.Thorns
	_=editor_trace_zone_put(&r,2,row+6,row+7,96)
	r.trace_channels[2].button=u8(row+4+1)
	r.trace_channels[2].sensor=u8(row+5+1)
	r.trace_channels[2].gate=u8(row+12+1)
	return r
}

Editor_Trace_Note :: enum {None,Unlinked,Route,Window,Phase}
editor_trace_message :: proc(n:Editor_Trace_Note) -> (string,string) {
	switch n {
	case .None: return "",""
	case .Unlinked: return "Trace channel needs a record zone, button, sensor and gate.","Kênh Dấu Vọng cần đủ vùng ghi, nút phát, cảm biến và cổng."
	case .Route: return "A trace button may be boxed in while its gate is closed. Playtest the approach.","Nút phát có thể bị chặn khi cổng đóng. Hãy chơi thử lối đến."
	case .Window: return "The sensor may be outside the last recorded steps. Try a longer trace or a nearer sensor.","Cảm biến có thể nằm ngoài đoạn ghi cuối. Hãy tăng thời lượng hoặc đưa cảm biến lại gần."
	case .Phase: return "A moving shutter may block this trace device in another phase. Playtest both phases.","Cửa nhịp có thể chặn thiết bị ở pha khác. Hãy chơi thử cả hai pha."
	}
	return "",""
}

editor_trace_zone_box :: proc(z:Editor_Trace_Zone) -> Rect {
	s:=workshop.Select_Rect(int(z.first)-1,int(z.last)-1)
	return {f32(s.x*ED_WORLD_CELL),f32(s.y*ED_WORLD_CELL),f32(s.w*ED_WORLD_CELL),f32(s.h*ED_WORLD_CELL)}
}

editor_trace_check :: proc(r:^Editor_Room,report:^Editor_Check) -> bool {
	if !editor_trace_present(r) { return true }
	l:=&report.trace
	seen:[ED_SIZE]bool
	for channel,id in r.trace_channels {
		if channel==(Editor_Trace_Channel{}) { continue }
		zone:=channel.zone
		if !workshop.Valid_Trace_Channel(channel) {
			report.problem="Trace IDs, record zone, or duration fall outside their limits."
			editor_mark(report,int(zone.first)-1,int(zone.last)-1,int(channel.button)-1,int(channel.sensor)-1,int(channel.gate)-1)
			return false
		}
		if !workshop.Complete_Trace_Channel(channel) {
			report.trace_note=.Unlinked
			report.problem,_=editor_trace_message(.Unlinked)
			editor_mark(report,int(zone.first)-1,int(zone.last)-1,int(channel.button)-1,int(channel.sensor)-1,int(channel.gate)-1)
			return false
		}
		button,sensor,gate:=int(channel.button)-1,int(channel.sensor)-1,int(channel.gate)-1
		for cell in ([3]int{button,sensor,gate}) {
			if seen[cell] || cell==r.spawn || cell==r.checkpoint || cell==r.exit || cell==r.switch_cell || cell==r.gate_cell {
				report.problem="Trace devices require distinct cells separate from room markers."
				editor_mark(report,cell)
				return false
			}
			seen[cell]=true
		}
		z:=editor_trace_zone_box(zone)
		for prior in l.zones[:l.zone_count] {
			if overlap(z,prior.box) {
				report.problem="Trace record zones cannot overlap another channel."
				editor_mark_box(report,z); editor_mark_box(report,prior.box)
				return false
			}
		}
		b,s,g:=editor_actor_box(button),editor_actor_box(sensor),editor_gate_box(gate)
		if !editor_marker_clear(&report.level,button) || !editor_marker_clear(&report.level,sensor) {
			report.problem="Trace button and sensor need safe space; keep them clear of solid terrain and spikes."
			editor_mark(report,button,sensor)
			return false
		}
		for marker in ([6]int{button,sensor,r.spawn,r.checkpoint,r.exit,r.switch_cell}) {
			if editor_cell_valid(marker) && overlap(editor_actor_box(marker),g) {
				report.problem="Trace gate would cover a control, restart, or exit."
				editor_mark(report,gate,marker)
				return false
			}
		}
		if overlap(g,report.level.editor_gate) {
			report.problem="Trace gate overlaps an ordinary closed gate."
			editor_mark(report,gate,r.gate_cell)
			return false
		}
		for tile in report.level.tiles[:report.level.count] {
			// A ferry crossing is a timing concern, not a permanent wall.
			if tile.travel==0 && (overlap(g,tile.box) || overlap(g,spike_rect(tile))) {
				report.problem="Trace gate overlaps fixed terrain or spikes."
				editor_mark_box(report,g); editor_mark_box(report,tile.box)
				return false
			}
		}
		for v in l.gates[:l.gate_count] {
			if overlap(g,v.box) {
				report.problem="Trace gates cannot cover the same area."
				editor_mark_box(report,g); editor_mark_box(report,v.box)
				return false
			}
			if overlap(b,v.box) || overlap(s,v.box) {
				report.problem="Trace gate overlaps a different channel's control."
				editor_mark_box(report,v.box); editor_mark(report,button,sensor)
				return false
			}
		}
		for i in 0..<l.zone_count {
			if overlap(l.buttons[i].box,g) || overlap(l.sensors[i].box,g) {
				report.problem="Trace gate overlaps a different channel's control."
				editor_mark_box(report,g); editor_mark_box(report,l.buttons[i].box); editor_mark_box(report,l.sensors[i].box)
				return false
			}
		}
		i:=l.zone_count
		l.zones[i],l.buttons[i],l.sensors[i],l.gates[i]={z,id},{b,id},{s,id},{g,id,int(channel.gate_ticks),channel.gate_ticks==0}
		l.zone_ticks[i]=int(zone.record_ticks)
		l.zone_count+=1; l.button_count+=1; l.sensor_count+=1; l.gate_count+=1
	}
	if !trace_layout_ok(&report.level,l) {
		report.problem="Trace devices do not fit this room."
		return false
	}
	return true
}

editor_trace_warn :: proc(r:^Editor_Room,report:^Editor_Check) {
	for c in r.trace_channels {
		if !workshop.Complete_Trace_Channel(c) { continue }
		button,sensor,gate:=int(c.button)-1,int(c.sensor)-1,int(c.gate)-1
		z,b,s,g:=editor_trace_zone_box(c.zone),editor_actor_box(button),editor_actor_box(sensor),editor_gate_box(gate)
		if !editor_open_route(r,&report.level,button,r.gate_cell>=0,g) {
			if report.trace_note==.None { report.trace_note=.Route }
			editor_mark(report,button,gate)
		}
		// Use a loose horizontal envelope. A cable/current may beat it;
		// an apparent route says nothing about being able to survive it.
		x:=editor_x(sensor)
		if max(z.x-x,x-(z.x+z.width))>f32(c.zone.record_ticks)*STEP*SPEED+ED_WORLD_CELL {
			if report.trace_note==.None { report.trace_note=.Window }
			editor_mark(report,sensor,int(c.zone.first)-1,int(c.zone.last)-1)
		}
		for items in ([2][]Rhythm_Block{report.rhythm.shutters[:report.rhythm.shutter_count],report.rhythm.platforms[:report.rhythm.platform_count]}) {
			for part in items {
				if overlap(part.box,b) || overlap(part.box,s) || overlap(part.box,g) {
					if report.trace_note==.None { report.trace_note=.Phase }
					editor_mark(report,button,sensor,gate)
					editor_mark_box(report,part.box)
				}
			}
		}
	}
}
