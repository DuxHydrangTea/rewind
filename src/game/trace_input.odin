package game

import rl "vendor:raylib"

trace_shortcut :: proc() -> bool {
    return trace_or_echo_links_shortcut() && !echo_links_shortcut()
}

trace_or_echo_links_shortcut :: proc() -> bool {
    return rl.IsKeyPressed(.F10) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL))
}

trace_menu_input :: proc(g:^Game,r:^Run_Recorder,selection:^int,b:UI_Buttons) -> bool {
    if g.mode==.Trace_Menu {
        if trace_picker_back(b) || trace_shortcut() {
            g.rec=nil
            restart(g)
            g.rec,g.mode=r,.Menu
            return true
        }
        selection^=trace_picker_move(selection^,b)
        if room:=trace_picker_click(); room>0 || b.confirm || b.practice {
            g.rec=r
            launch_trace(g,room if room>0 else selection^,!b.practice)
        }
        return true
    }
    available:=g.mode==.Menu || (g.trace_id>0 && (g.mode==.Pause || g.mode==.Won || g.mode==.Play))
    if available && (trace_shortcut() || (g.mode==.Menu && trace_hub_click())) {
        selection^=max(1,g.trace_id)
        g.mode=.Trace_Menu
        return true
    }
    return false
}
