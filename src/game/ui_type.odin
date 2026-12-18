package game

// Keep app-facing call sites and locale selection separate from the standalone
// font/measurements. src/ui parses only text and draws caller-colored primitives.
import ui "../ui"
import rl "vendor:raylib"

UI_Face_Letter :: ui.Letter
ui_face_next :: ui.Decode
ui_face_path :: ui.Glyph
ui_face_measure :: ui.Measure
ui_face_draw :: ui.Draw
ui_vi_parts :: ui.Vietnamese_Parts

ui_face_center :: proc(en,vi:string,x,y,s:f32,c:rl.Color) {
	msg:=ui_words(en,vi)
	u:=s*0.9
	ui_face_draw(msg,x-ui_face_measure(msg,u)/2,y,u,c)
}
