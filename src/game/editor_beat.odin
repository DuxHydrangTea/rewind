package game

import workshop "../workshop"

ED_BEAT_GROUPS :: workshop.BEAT_GROUPS
ED_BEAT_BLOCKS :: workshop.BEAT_BLOCKS
ED_BEAT_BRAKES :: workshop.BEAT_BRAKES
ED_BEAT_GROUP_FIELDS :: workshop.BEAT_GROUP_FIELDS
ED_BEAT_PART_FIELDS :: workshop.BEAT_PART_FIELDS
Editor_Beat_Group :: workshop.Beat_Group
Editor_Beat_Part :: workshop.Beat_Part
editor_beat_period_ok :: workshop.Valid_Beat_Period
editor_beat_group_ok :: workshop.Valid_Beat_Group
editor_beat_part_ok :: workshop.Valid_Beat_Part
editor_beat_present :: workshop.Has_Beat
editor_beat_parts :: workshop.Beat_Parts
editor_beat_find :: workshop.Find_Beat
editor_beat_prune :: workshop.Prune_Beats
editor_beat_put :: workshop.Place_Beat
editor_beat_erase :: workshop.Erase_Beat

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
