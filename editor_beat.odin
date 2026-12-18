package main

ED_BEAT_GROUPS :: 4
ED_BEAT_BLOCKS :: 6
ED_BEAT_BRAKES :: 4
ED_BEAT_GROUP_FIELDS :: 2*ED_BEAT_GROUPS
ED_BEAT_PART_FIELDS :: 3*(2*ED_BEAT_BLOCKS+ED_BEAT_BRAKES)

// Zero is the absent position. Authored groups keep a stable ID even when
// sparse; the Game receives compact array indices only after validation.
Editor_Beat_Group :: struct {period,offset:u16}
Editor_Beat_Part :: struct {cell,group,half:u8}
editor_beat_period_ok :: proc(period,offset:int) -> bool {
	return period>=24 && period<=1200 && period%2==0 && offset>=0 && offset<period
}
editor_beat_group_ok :: proc(g:Editor_Beat_Group) -> bool {
	return g==(Editor_Beat_Group{}) || editor_beat_period_ok(int(g.period),int(g.offset))
}
editor_beat_part_ok :: proc(p:Editor_Beat_Part,b:Editor_Brush) -> bool {
	if p.cell==0 { return p==(Editor_Beat_Part{}) }
	return editor_cell_valid(int(p.cell)-1) && p.group<ED_BEAT_GROUPS && p.half<=1 && (b!=.Brake || p.half==0)
}
editor_beat_present :: proc(r:^Editor_Room) -> bool {
	return r.beat_groups!=([ED_BEAT_GROUPS]Editor_Beat_Group{}) || r.shutters!=([ED_BEAT_BLOCKS]Editor_Beat_Part{}) ||
	       r.phases!=([ED_BEAT_BLOCKS]Editor_Beat_Part{}) || r.brakes!=([ED_BEAT_BRAKES]Editor_Beat_Part{})
}
editor_beat_parts :: proc(r:^Editor_Room,b:Editor_Brush) -> []Editor_Beat_Part {
	#partial switch b {
	case .Shutter: return r.shutters[:]
	case .Phase: return r.phases[:]
	case .Brake: return r.brakes[:]
	case: return nil
	}
}
editor_beat_find :: proc(r:^Editor_Room,cell:int) -> (Editor_Brush,int,bool) {
	if !editor_cell_valid(cell) { return .Shutter,0,false }
	for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
		for p,i in editor_beat_parts(r,b) {
			if int(p.cell)-1==cell { return b,i,true }
		}
	}
	return .Shutter,0,false
}
editor_beat_prune :: proc(r:^Editor_Room) {
	used:[ED_BEAT_GROUPS]bool
	for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
		for p in editor_beat_parts(r,b) {
			if p.cell!=0 && p.group<ED_BEAT_GROUPS { used[p.group]=true }
		}
	}
	for v,i in used { if !v { r.beat_groups[i]={} } }
}
editor_beat_put :: proc(r:^Editor_Room,b:Editor_Brush,cell,id:int,half:bool,period,offset:int) -> bool {
	if b<.Shutter || b>.Brake || !editor_cell_valid(cell) || id<0 || id>=ED_BEAT_GROUPS ||
	   !editor_beat_period_ok(period,offset) { return false }
	prev,slot,found:=editor_beat_find(r,cell)
	if found && prev!=b { return false }
	parts:=editor_beat_parts(r,b)
	if !found {
		slot=-1
		for p,i in parts { if p.cell==0 { slot=i; break } }
	}
	if slot<0 { return false }
	parts[slot]={u8(cell+1),u8(id),u8(half && b!=.Brake)}
	r.beat_groups[id]={u16(period),u16(offset)}
	editor_beat_prune(r)
	return true
}
editor_beat_erase :: proc(r:^Editor_Room,cell:int) -> bool {
	b,i,ok:=editor_beat_find(r,cell)
	if !ok { return false }
	editor_beat_parts(r,b)[i]={}
	editor_beat_prune(r)
	return true
}
editor_beat_box :: proc(p:Editor_Beat_Part,b:Editor_Brush) -> Rect {
	at:=int(p.cell)-1
	x:=f32((at%ED_COLS)*ED_WORLD_CELL)
	y:=editor_y(at)
	return {x+19,y,26,ED_WORLD_CELL} if b==.Shutter else
	       {x,y+36,ED_WORLD_CELL,16} if b==.Phase else {x+6,y+ED_WORLD_CELL-4,ED_WORLD_CELL-12,8}
}

editor_beat_check :: proc(r:^Editor_Room,report:^Editor_Check) -> bool {
	if !editor_beat_present(r) { return true }
	l:=&report.rhythm
	mapping:[ED_BEAT_GROUPS]int
	for g,i in r.beat_groups {
		if !editor_beat_group_ok(g) {
			report.problem="Rhythm needs an even period 24-1200 and phase smaller than its period."
			return false
		}
		if g.period==0 { mapping[i]=-1; continue }
		mapping[i]=l.group_count
		l.groups[l.group_count]={int(g.period),int(g.offset)}
		l.group_count+=1
	}
	seen:[ED_SIZE]bool
	blocked_group,used_group:[ED_BEAT_GROUPS]bool
	for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
		for p in editor_beat_parts(r,b) {
			at:=int(p.cell)-1
			if !editor_beat_part_ok(p,b) {
				report.problem="A rhythm device has invalid position or group."
				editor_mark(report,at)
				return false
			}
			if p.cell==0 { continue }
			if seen[at] {
				report.problem="Only one rhythm device can use a grid cell."
				editor_mark(report,at)
				return false
			}
			seen[at]=true
			compact:=mapping[p.group]
			if compact<0 || (b==.Brake && !blocked_group[p.group]) {
				report.problem="Rhythm device has no valid group clock or the brake has no linked shutter/platform."
				editor_mark(report,at)
				return false
			}
			used_group[p.group]=true
			box:=editor_beat_box(p,b)
			if b==.Brake {
				l.brakes[l.brake_count]={box,compact}
				l.brake_count+=1
				continue
			}
			period:=l.groups[compact].period
			device:=Rhythm_Block{box,compact,int(p.half)*period/2,period/2}
			blocked_group[p.group]=true
			if b==.Shutter { l.shutters[l.shutter_count]=device; l.shutter_count+=1 }
			else { l.platforms[l.platform_count]=device; l.platform_count+=1 }
		}
	}
	for i in 0..<ED_BEAT_GROUPS {
		if mapping[i]>=0 && !used_group[i] {
			report.problem="A rhythm clock has no device."
			return false
		}
	}
	if !rhythm_check(&report.level,l) {
		report.problem="Rhythm geometry does not fit this room."
		return false
	}
	return true
}

// Potential overlap in any solid half is an advisory, not a route solver.
// The engine can defer re-materializing a device around actors/echoes.
editor_beat_warn_restart :: proc(r:^Editor_Room,report:^Editor_Check) {
	for marker in ([2]int{r.spawn,r.checkpoint}) {
		if !editor_cell_valid(marker) { continue }
		actor:=editor_actor_box(marker)
		for b in ([2]Editor_Brush{.Shutter,.Phase}) {
			for p in editor_beat_parts(r,b) {
				if p.cell==0 { continue }
				if overlap(actor,editor_beat_box(p,b)) {
					report.caution="A rhythm phase can block this restart. Playtest both phases."
					editor_mark(report,marker,int(p.cell)-1)
					return
				}
			}
		}
	}
}
