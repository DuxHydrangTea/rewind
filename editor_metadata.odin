package main

import "core:unicode/utf8"

ED_NOTE_CAP :: 512
ED_NOTE_LINES :: 8

Editor_Notes :: struct {bytes:[ED_NOTE_CAP]u8,len:int}
Editor_Metadata :: struct {notes:Editor_Notes,rules:Challenge_Rules}
Editor_Tag :: enum {Thorns,Ferry,Checkpoint,Switch,Wind,Crumble,Belt,Challenge,Water,Valve,Rhythm,Brake,Cable}
Editor_Tags :: bit_set[Editor_Tag]
editor_default_metadata :: proc() -> Editor_Metadata { return {rules=CHALLENGE_OPEN} }
editor_notes_text :: proc(n:^Editor_Notes) -> string {
	return transmute(string)n.bytes[:n.len]
}
editor_note_char :: proc(r:rune) -> bool {
	return utf8.valid_rune(r) &&
	       (r=='\n' || r>=32 && !(r>=127 && r<=159) &&
	        !(r>=0x202a && r<=0x202e) && !(r>=0x2066 && r<=0x2069))
}
editor_notes_add :: proc(n:^Editor_Notes,r:rune) -> bool {
	if !editor_note_char(r) { return false }
	if r=='\n' {
		newlines:=0
		for c in n.bytes[:n.len] { if c=='\n' { newlines+=1 } }
		if newlines+1>=ED_NOTE_LINES { return false }
	}
	buf,count:=utf8.encode_rune(r)
	if count>ED_NOTE_CAP-n.len { return false }
	copy(n.bytes[n.len:n.len+count],buf[:count])
	n.len+=count
	return true
}
editor_notes_back :: proc(n:^Editor_Notes) {
	if n.len<=0 { return }
	_,size:=utf8.decode_last_rune(n.bytes[:n.len])
	old:=n.len
	n.len-=size
	for i in n.len..<old { n.bytes[i]=0 }
}
editor_notes_set :: proc(n:^Editor_Notes,s:string) -> bool {
	if len(s)>ED_NOTE_CAP || !utf8.valid_string(s) { return false }
	result:Editor_Notes
	for c in s {
		if !editor_notes_add(&result,c) { return false }
	}
	n^=result
	return true
}
editor_notes_prefix :: proc(n:^Editor_Notes,limit:int) -> string {
	s:=editor_notes_text(n)
	count:=0
	for cp,at in s {
		if cp=='\n' || count>=limit { return s[:at] }
		count+=1
	}
	return s
}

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
