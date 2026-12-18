package game

import rl "vendor:raylib"

Ferry_Desk_Action :: enum {None,Clear,Back}
Ferry_Desk_View :: struct {
	open,rearm:bool,
	room,docks:int,
	conflict:bool,
	sample:Ferry_Probe_State,
}
Ferry_Desk :: struct {
	owner:uintptr,
	room,docks:int,
	return_wait,rearm:bool,
	sample:Ferry_Probe_State,
}

ferry_desk:Ferry_Desk

// Read-only menu metadata, checked exhaustively against the four authored
// layouts. Opening the desk never loads a room or allocates a run.
ferry_desk_docks :: proc(room:int) -> int {
	counts:=[FERRY_COUNT]int{2,3,2,3}
	return counts[room-1] if room>=1 && room<=len(counts) else 0
}

ferry_desk_engaged :: proc(g:^Game) -> bool {
	return g!=nil && ferry_desk.owner!=0 && ferry_desk.owner==uintptr(g) &&
	       ferry_owned(g) && g.mode==.Ferry_Menu
}

ferry_desk_visible :: proc(g:^Game) -> bool { return ferry_desk_engaged(g) && !ferry_desk.return_wait }

ferry_desk_open :: proc(g:^Game,room:int) -> bool {
	if g==nil || !ferry_owned(g) || g.mode!=.Ferry_Menu || ferry_menu_mode(g)!=.Duo ||
	   ferry_desk_engaged(g) { return false }
	docks:=ferry_desk_docks(room)
	if docks<2 { return false }
	ferry_desk={owner=uintptr(g),room=room,docks=docks}
	return true
}

ferry_desk_view :: proc(g:^Game) -> Ferry_Desk_View {
	if !ferry_desk_visible(g) { return {} }
	_,_,conflict:=ferry_key_conflict(ui_settings())
	return {open=true,rearm=ferry_desk.rearm,room=ferry_desk.room,docks=ferry_desk.docks,
	        conflict=conflict,sample=ferry_desk.sample}
}

ferry_desk_focus_lost :: proc(g:^Game) {
	if ferry_desk_visible(g) {
		// Some window backends show an initial neutral frame on refocus
		// before delivering a repeated key. Don't automatically re-arm.
		ferry_desk.sample,ferry_desk.rearm={},true
	}
}

ferry_operator_presses :: proc() -> (pressed:[3]bool) {
	keys:=FERRY_OPERATOR_KEYS
	for k,i in keys { pressed[i]=rl.IsKeyPressed(k) }
	return
}

ferry_desk_control :: proc(g:^Game,room:int,b:UI_Buttons) -> bool {
	if !ferry_owned(g) || g.mode!=.Ferry_Menu { return false }
	if !ferry_desk_engaged(g) {
		if ferry_menu_mode(g)!=.Duo { return false }
		if rl.IsKeyPressed(.F8) || ferry_desk_link_click() {
			return ferry_desk_open(g,room)
		}
		return false
	}
	s:=&ferry_desk
	if s.return_wait {
		if ui_controls_neutral() { s^={} }
		return true
	}
	pressed:=ferry_operator_presses()
	pointer:=ferry_desk_click()
	// A top-row key mapped to Back is a binding conflict, not an
	// instruction to disappear before showing it. F8/mouse still close.
	if pointer==.Back || rl.IsKeyPressed(.F8) ||
	   (b.back && !pressed[0] && !pressed[1] && !pressed[2]) {
		s.sample,s.return_wait={},true
		return true
	}
	if pointer==.Clear {
		s.sample,s.rearm={},false
		// The next armed sample still requires all controls and the
		// pointer button to be neutral before a fresh edge counts.
		return true
	}
	if s.rearm { return true }
	held:[3]bool
	keys:=FERRY_OPERATOR_KEYS
	for k,i in keys { held[i]=rl.IsKeyDown(k) }
	bind:=ui_settings()
	_,_,conflict:=ferry_key_conflict(bind)
	// Diagnose the physical shared keyboard, not a gamepad blended into
	// P1. All key/alias semantics and net direction are the real bindings.
	left,right:=ui_key_held(bind,.Left,-1),ui_key_held(bind,.Right,-1)
	ferry_probe_step(&s.sample,{axis=ui_net_runner_axis(left,right),
		jump=ui_key_held(bind,.Jump,-1),interact=ui_key_held(bind,.Action,-1,true),
		held=held,pressed=pressed,focused=true,neutral=ui_controls_neutral() if !s.sample.armed else false,
		conflict=conflict,docks=s.docks})
	return true
}
