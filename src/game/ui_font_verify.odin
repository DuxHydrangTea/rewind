package game

import "core:fmt"

verify_ui_font :: proc() {
	assert(ui_face_measure("WWW",2)>ui_face_measure("iii",2))
	assert(ui_face_measure("Điểm nghỉ",2)==ui_face_measure("Điê\u0309m nghi\u0309",2))
	assert(ui_face_measure("Nguyễn",2)==ui_face_measure("Nguye\u0302\u0303n",2))
	cursor:=0
	a:=ui_face_next("Ấộỵđ",&cursor)
	assert(a.base=='A' && a.shape==2 && a.tone==2)
	a=ui_face_next("Ấộỵđ",&cursor)
	assert(a.base=='o' && a.shape==2 && a.tone==5)
	a=ui_face_next("Ấộỵđ",&cursor)
	assert(a.base=='y' && a.tone==5)
	a=ui_face_next("Ấộỵđ",&cursor)
	assert(a.base=='d' && a.shape==4)
	cursor=0
	assert(ui_face_next("a\u0323\u0306",&cursor)==(UI_Face_Letter{'a',1,5}))
	for b in 32..=133 {
		strokes:=ui_face_path(u8(b)).strokes
		coords:=0
		for q in strokes {
			if q==' ' { assert(coords%2==0); coords=0 }
			else { assert(q>='0' && q<='9' || q=='a' || q=='b'); coords+=1 }
		}
		assert(coords%2==0)
	}
	assert(ui_language_click({624,507},0)==0 && ui_language_click({738,507},0)==1)
	assert(ui_language_click({842,507},0)==-1 && ui_language_click({624,530},0)==-1)
	assert(ui_default_settings().vietnamese)
	s:=ui_default_settings(); s.vietnamese=false
	wire:=ui_data_encode(s); old:=ui_default_settings()
	assert(ui_data_decode(&wire,&old) && !old.vietnamese)
	ui_reset_category(&old,.Language)
	assert(old.vietnamese)
	fmt.println("PASS R12 #14–15: original proportional NFC/NFD font, stacked accents, defaults and retained explicit English")
}
