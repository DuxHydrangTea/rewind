package game

// All fields are from one real frame poll. Don't buffer the runner and
// dispatcher halves: two different polls are not a recognized chord.
Ferry_Probe_Sample :: struct {
	axis:int,
	jump,interact:bool,
	held,pressed:[3]bool, // exact top-row 1 / 2 / 3; held does not make an edge
	focused,neutral,conflict:bool,
	docks:int,
}

Ferry_Probe_State :: struct {
	armed:bool,
	axis:int,
	jump,interact:bool,
	held:[3]bool,
	last:u8,
	observed:[3]bool,
}

// The same dock decision is used in the real ferry runtime. As in native
// dispatch, the lowest eligible fresh top-row number wins this poll.
ferry_operator_pick :: proc(docks:int,pressed:[3]bool) -> u8 {
	if docks<2 || docks>len(pressed) { return 0 }
	for i in 0..<docks {
		if pressed[i] { return u8(i+1) }
	}
	return 0
}

ferry_probe_step :: proc(s:^Ferry_Probe_State,p:Ferry_Probe_Sample) {
	if !p.focused || p.conflict || p.docks<2 || p.docks>len(p.pressed) {
		s^={}
		return
	}
	if !s.armed {
		s^={}
		if !p.neutral || p.axis!=0 || p.jump || p.interact { return }
		for i in 0..<len(p.held) { if p.held[i] || p.pressed[i] { return } }
		s.armed=true
		return
	}
	s.axis=p.axis if p.axis>=-1 && p.axis<=1 else 0
	s.jump,s.interact=p.jump,p.interact
	s.held=p.held
	for i in p.docks..<len(s.held) { s.held[i]=false }
	dock:=ferry_operator_pick(p.docks,p.pressed)
	if dock==0 { return }
	s.last=dock
	s.observed[0] |= s.axis==1 && dock==1
	s.observed[1] |= s.axis==-1 && dock==2
	s.observed[2] |= s.axis==1 && s.jump && int(dock)==p.docks
}
