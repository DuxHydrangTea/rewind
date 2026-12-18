package game

import ui "../ui"
import rl "vendor:raylib"

UI_Action_Icon :: ui.Action_Icon
ui_action_icon :: ui.Draw_Icon

ui_resume_thumbnail :: proc(r:Rect,c:rl.Color) {
	ui.Draw_Resume_Thumbnail(r,c,INK)
}
