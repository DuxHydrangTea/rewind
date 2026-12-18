package game

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

pack_shortcut :: proc() -> bool {
	return rl.IsKeyPressed(.F4) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL))
}

pack_command :: proc(args:[]string,fixture:bool,district:=false,optical:=false,overlap:=false) {
	if len(args)!=3 {
		fmt.eprintln("Usage: ghost_ledger --fixture-pack FILE, --fixture-lien-khu FILE, --fixture-echo-links FILE, or --verify-pack FILE")
		os.exit(2)
	}
	layout:Pack_Layout
	if fixture {
		if overlap { echo_overlap_layout(&layout) }
		else if optical { echo_links_pack(&layout) }
		else if district { lien_khu_pack(&layout) }
		else { sample_pack(&layout) }
		data,ok:=pack_encode(&layout,context.allocator)
		if !ok { os.exit(2) }
		defer delete(data)
		if !pack_write_new(args[2],data) {
			fmt.eprintln("Pack fixture not written: choose a new file in a writable directory.")
			os.exit(2)
		}
	} else if !pack_read_file(args[2],&layout) {
		fmt.eprintln("Refused: pack is invalid, stale, changed, or exceeds its limits.")
		os.exit(2)
	}
	fmt.printf("PACK VERIFIED / %d rooms / %s\n",layout.count,pack_title(&layout))
}

pack_hub :: proc(g:^Game,s,district_session,optical_session:^Pack_Session,selection:^int) -> bool {
	if g.mode!=.Menu { return false }
	optical:=echo_links_shortcut() || echo_links_hub_click()
	district:=!optical && (lien_khu_shortcut() || lien_khu_hub_click())
	if !optical && !district && !(pack_shortcut() || pack_hub_click()) { return false }
	roomset:=optical_session if optical else district_session if district else s
	if !roomset.bundled || roomset.layout.count==0 {
		layout:Pack_Layout
		if optical { echo_links_pack(&layout) }
		else if district { lien_khu_pack(&layout) }
		else { sample_pack(&layout) }
		if !pack_session_open(roomset,&layout,true,true) { return false }
	}
	g.mode,g.pack=.Pack_Menu,roomset
	selection^=max(0,roomset.index)
	return true
}

pack_back_to_main :: proc(g:^Game,r:^Run_Recorder) {
	load_career:=g.pack!=nil && g.pack.scope_only
	if load_career { g.pack.scope_only=false }
	g.rec=nil
	restart(g)
	if load_career { run_init(r); g.unlocked=max(0,r.unlocked-1) }
	g.rec=r
	g.mode=.Menu
}

// Returns true only for frames consumed by a pack menu/result. Active play
// still uses the exact shared fixed-tick input loop.
pack_mode_input :: proc(g:^Game,r:^Run_Recorder,selection:^int,b:UI_Buttons) -> bool {
	s:=g.pack
	if s==nil { return false }
	#partial switch g.mode {
	case .Pack_Menu:
		if b.back || pack_picker_back() || pack_binding(s) {
			pack_back_to_main(g,r)
			return true
		}
		selection^=pack_picker_move(s,selection^,b)
		hit:=-1
		if rl.IsMouseButtonPressed(.LEFT) {
			p,ok:=ui_pointer()
			if ok { hit=pack_picker_hit(s,p) }
		}
		if hit>=0 { selection^=hit }
		if hit>=0 || b.confirm || b.practice {
			if pack_room_unlocked(s,selection^) {
				g.rec=r
				pack_launch_room(g,s,selection^,b.practice)
			}
		}
		return true
	case .Review,.Won,.Over:
		if b.back || pack_binding(s) { g.mode=.Pack_Menu; selection^=max(0,s.index); return true }
		if !s.practice && g.rec!=nil && g.mode!=.Over {
			if rl.IsKeyPressed(.F6) { s.notice=pk_export_current(g.rec,g) }
			if rl.IsKeyPressed(.F7) {
				proof:=rl.IsKeyDown(.LEFT_SHIFT) || rl.IsKeyDown(.RIGHT_SHIFT)
				s.notice=pk_summary_export(g.rec,s,proof)
			}
		}
		if b.confirm || b.skip {
			if g.mode==.Review {
				pack_advance(g)
				// The result already showed the cleared state. Its final
				// action returns straight to the cover, not a second modal.
				if g.mode==.Won { g.mode=.Pack_Menu; selection^=max(0,s.index) }
			} else if g.mode==.Over {
				g.rec=r
				pack_launch_room(g,s,s.index,s.practice)
			} else {
				g.mode=.Pack_Menu
				selection^=max(0,s.index)
			}
		}
		return true
	case .Play,.Pause:
		if pack_binding(s) || (g.mode==.Pause && b.back) {
			g.mode=.Pack_Menu
			selection^=max(0,s.index)
			return true
		}
	case .Rewinding:
	case: return true
	}
	return false
}
