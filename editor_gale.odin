package main

ED_BELT_SPEED :: f32(96)
editor_crumble_durations :: [3]int{48,96,144}

editor_device_tune_valid :: proc(cell:Editor_Cell,tune:int) -> bool {
	if tune<0 { return false }
	#partial switch cell {
	case .Wind: return tune<=7
	case .Crumble: return tune<=2
	case .Belt: return tune<=1
	case: return tune==0
	}
}
editor_wind_dir :: proc(t:u8) -> Device_Direction {
	switch t&3 {
	case 0: return .Left
	case 1: return .Right
	case 2: return .Up
	case: return .Down
	}
}
editor_wind_arrow :: proc(t:u8) -> string {
	switch t&3 {
	case 0: return "<"
	case 1: return ">"
	case 2: return "^"
	case: return "v"
	}
}
editor_wind_label :: proc(t:u8) -> string {
	switch t&3 {
	case 0: return "LEFT"
	case 1: return "RIGHT"
	case 2: return "UP"
	case: return "DOWN"
	}
}
editor_add_gale_device :: proc(report:^Editor_Check,cell:Editor_Cell,at:int,b:Rect,tune:u8) -> bool {
	dev:=&report.devices
	#partial switch cell {
	case .Wind:
		if dev.wind_count>=len(dev.winds) {
			report.problem="Too many separate wind zones. Join nearby wind cells."
			editor_mark(report,at)
			return false
		}
		dev.winds[dev.wind_count]={box=b,dir=editor_wind_dir(tune),strong=tune&4!=0}
		dev.wind_count+=1
	case .Crumble:
		if dev.crumble_count>=len(dev.crumbles) {
			report.problem="Too many crumble platforms. Join adjacent cells with the same timer."
			editor_mark(report,at)
			return false
		}
		durations:=editor_crumble_durations
		dev.crumbles[dev.crumble_count]={tile=report.level.count,duration=durations[tune]}
		dev.crumble_count+=1
	case .Belt:
		if dev.belt_count>=len(dev.belts) {
			report.problem="Too many echo belts. Join adjacent cells facing the same direction."
			editor_mark(report,at)
			return false
		}
		dev.belts[dev.belt_count]={tile=report.level.count,speed=ED_BELT_SPEED if tune==1 else -ED_BELT_SPEED,carry=true}
		dev.belt_count+=1
	}
	return true
}
editor_remap_device_tiles :: proc(dev:^Device_Layout,swapped:int) {
	if swapped==0 { return }
	for &entry in dev.crumbles[:dev.crumble_count] {
		if entry.tile==0 { entry.tile=swapped }
		else if entry.tile==swapped { entry.tile=0 }
	}
	for &entry in dev.belts[:dev.belt_count] {
		if entry.tile==0 { entry.tile=swapped }
		else if entry.tile==swapped { entry.tile=0 }
	}
}
editor_warning_gale_markers :: proc(r:^Editor_Room,result:^Editor_Check) {
	if result.caution!="" { return }
	for marker in ([2]int{r.spawn,r.checkpoint}) {
		if marker<0 { continue }
		b:=editor_actor_box(marker)
		// A thin margin catches wind just outside a marker. This is advisory:
		// it can make the first steps dangerous without making the room invalid.
		b.x-=24; b.width+=48; b.y-=12; b.height+=19
		for wind in result.devices.winds[:result.devices.wind_count] {
			if !overlap(b,wind.box) { continue }
			result.caution="Wind near a restart point. Playtest the first landing."
			editor_mark(result,marker)
			editor_mark_box(result,wind.box)
			return
		}
	}
}
