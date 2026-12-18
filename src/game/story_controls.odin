package game

import rl "vendor:raylib"

story_shortcut :: proc() -> bool {
    return rl.IsKeyPressed(.F3) && (rl.IsKeyDown(.LEFT_CONTROL) || rl.IsKeyDown(.RIGHT_CONTROL)) &&
           !rl.IsKeyDown(.LEFT_SHIFT) && !rl.IsKeyDown(.RIGHT_SHIFT)
}

story_drop_input :: proc() {
    s:=&story_session
    s.accum,s.jump,s.action=0,false,false
    s.neutral=true
}

story_frame :: proc(g:^Game,cmd:Controls,b:UI_Buttons,dt:f32) {
    if !story_live(g) { return }
    s:=&story_session
    if s.modal {
        // Use mapped Confirm/E to advance, mapped Jump (without Confirm)
        // to skip exactly this scene. The opening E cannot reach this branch.
        advance,skip:=story_dialogue_mouse()
        if skip || (b.skip && !b.confirm) { story_advance(g,true) }
        else if advance || b.confirm || cmd.action { story_advance(g) }
        return
    }
    if s.ended {
        if b.confirm || b.back {
            return_to_log:=s.rehearsal
            story_leave(g)
            if return_to_log { story_journal_open(g) }
        }
        return
    }
    if g.mode==.Over {
        if b.confirm || b.reset { story_load(g,g.stage) }
        else if b.back { story_leave(g) }
        return
    }
    if g.mode==.Pause {
        if b.back { story_leave(g) }
        else if b.reset { story_load(g,g.stage) }
        else if b.pause || b.confirm { g.mode=.Play; story_drop_input() }
        return
    }
    if b.pause && g.mode==.Play {
        g.mode=.Pause
        story_drop_input()
        return
    }
    if g.mode==.Rewinding && (b.skip || g.skip_fx) {
        finish_rewind(g)
        story_drop_input()
        return
    }
    if s.neutral {
        if cmd.axis!=0 || cmd.held || cmd.push || cmd.action || b.confirm ||
           ui_key_held(ui_settings(),.Action,ui_active_pad()) { return }
        s.neutral=false
        return
    }
    s.jump=s.jump || (g.mode==.Play && cmd.jump)
    s.action=s.action || (g.mode==.Play && cmd.action)
    s.accum+=dt
    for s.accum>=STEP {
        step_command:=cmd
        step_command.jump,step_command.action=s.jump,s.action
        s.accum-=STEP
        s.jump,s.action=false,false
        before:=g.mode
        story_step(g,step_command)
        sound_transition(before,g)
        if s.modal || g.mode==.Over { return }
    }
}
