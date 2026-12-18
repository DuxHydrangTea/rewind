package game

import workshop "../workshop"

ED_NOTE_CAP :: workshop.NOTE_CAP
ED_NOTE_LINES :: workshop.NOTE_LINES
Editor_Notes :: workshop.Notes

Editor_Metadata :: struct {notes:Editor_Notes,rules:Challenge_Rules}
Editor_Tag :: enum {Thorns,Ferry,Checkpoint,Switch,Wind,Crumble,Belt,Challenge,Water,Valve,Rhythm,Brake,Cable,Trace}
Editor_Tags :: bit_set[Editor_Tag]
editor_default_metadata :: proc() -> Editor_Metadata { return {rules=CHALLENGE_OPEN} }
editor_notes_text :: workshop.Notes_Text
editor_note_char :: workshop.Valid_Note_Char
editor_notes_add :: workshop.Add_Note_Rune
editor_notes_back :: workshop.Backspace_Note
editor_notes_set :: workshop.Set_Notes
editor_notes_prefix :: workshop.Notes_Prefix

editor_has_challenge :: proc(rules:Challenge_Rules) -> bool {
	return rules.max_echoes>=0 || rules.max_jumps>=0 || rules.max_ticks>=0
}
editor_room_rules_valid :: proc(rules:Challenge_Rules) -> bool {
	return !rules.no_beacon && rules.max_echoes<=ED_PROOF_CAP && rules.max_jumps<=ED_PROOF_CAP &&
	       rules.max_ticks<=ED_PROOF_CAP && challenge_rules_valid(rules)
}
editor_goal_checksum :: proc(r:^Editor_Room,rules:Challenge_Rules) -> u64 {
	if !editor_has_challenge(rules) || !editor_room_rules_valid(rules) { return 0 }
	h:=u64(0xcbf29ce484222325)
	for n in ([3]u64{0x574f524b474f414c,editor_checksum(r),challenge_rules_hash(rules)}) {
		for shift in 0..<8 { h=(h~((n>>u64(8*shift)) & 255))*0x100000001b3 }
	}
	return h
}

editor_room_tags :: proc(r:^Editor_Room,m:Editor_Metadata) -> (tags:Editor_Tags) {
	if r.checkpoint>=0 { tags+={.Checkpoint} }
	if r.switch_cell>=0 || r.gate_cell>=0 { tags+={.Switch} }
	if editor_has_challenge(m.rules) { tags+={.Challenge} }
	if editor_beat_present(r) { tags+={.Rhythm} }
	if editor_cable_present(r) { tags+={.Cable} }
	if editor_trace_present(r) { tags+={.Trace} }
	for b in r.brakes { if b.cell!=0 { tags+={.Brake} } }
	for z,i in r.tide {
		if z.first>0 { tags+={.Water} }
		if r.valves[i].cell>0 { tags+={.Valve} }
	}
	for cell in r.cells {
		#partial switch cell {
		case .Thorns: tags+={.Thorns}
		case .Ferry,.Ferry_Left: tags+={.Ferry}
		case .Wind: tags+={.Wind}
		case .Crumble: tags+={.Crumble}
		case .Belt: tags+={.Belt}
		}
	}
	return
}
editor_tag_text :: proc(tag:Editor_Tag) -> (string,string) {
	switch tag {
	case .Thorns: return "Thorns","gai spikes"
	case .Ferry: return "Ferry","pha moving platform"
	case .Checkpoint: return "Checkpoint","co hoi sinh beacon"
	case .Switch: return "Switch & gate","cau dao cong tac cua gate"
	case .Wind: return "Wind","gio gust"
	case .Crumble: return "Crumble","san ra collapse"
	case .Belt: return "Belt","bang tai conveyor"
	case .Challenge: return "Challenge","thu thach goal"
	case .Water: return "Water","nuoc thuy trieu basin"
	case .Valve: return "Valve","van nuoc control"
	case .Rhythm: return "Rhythm","nhip pha phase shutter"
	case .Brake: return "Echo brake","phanh bong echo"
	case .Cable: return "Cable","cap ray nhanh"
	case .Trace: return "Trace","dau vong thu phat cam bien"
	}
	return "",""
}

editor_goal_caution :: proc(r:^Editor_Room,rules:Challenge_Rules) -> string {
	if !editor_has_challenge(rules) || !editor_cell_valid(r.spawn) || !editor_cell_valid(r.exit) { return "" }
	if rules.max_ticks>=0 {
		// Loose display heuristic, not a route certificate. Even the bias
		// from a carrier or one-way exit trigger is deliberately not a verdict.
		spacing:=max(0,abs(editor_x(r.exit)-editor_x(r.spawn))-44)
		window:=f32(rules.max_ticks)*STEP
		if spacing>window*SPEED {
			return "Tick cap is below a straight floor run; shortcuts or carriers may help."
		}
	}
	if rules.max_jumps==0 && editor_y(r.exit)<editor_y(r.spawn) {
		return "Raised exit with zero jumps; check wind or ferry support in a real run."
	}
	if rules.max_echoes==0 {
		for c in r.cells {
			if c==.Belt { return "Zero echoes removes marked-belt routes. The player can still ride a belt." }
		}
	}
	return ""
}
