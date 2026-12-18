package game

import rl "vendor:raylib"

editor_tune_wind:u8=1
editor_tune_crumble:u8=1
editor_tune_belt:u8=1

editor_brush_tuning :: proc(brush:Editor_Brush) -> u8 {
	#partial switch brush {
	case .Wind: return editor_tune_wind
	case .Crumble: return editor_tune_crumble
	case .Belt: return editor_tune_belt
	case: return 0
	}
}
editor_sample_tuning :: proc(brush:Editor_Brush,tune:u8) {
	#partial switch brush {
	case .Wind: editor_tune_wind=tune&7
	case .Crumble: editor_tune_crumble=min(tune,2)
	case .Belt: editor_tune_belt=tune&1
	}
}
editor_device_preset :: proc(brush:Editor_Brush,key:rl.KeyboardKey) -> bool {
	#partial switch brush {
	case .Wind:
		scale:=editor_tune_wind&4
		#partial switch key {
		case .LEFT: editor_tune_wind=scale
		case .RIGHT: editor_tune_wind=scale|1
		case .UP: editor_tune_wind=scale|2
		case .DOWN: editor_tune_wind=scale|3
		case .LEFT_BRACKET: editor_tune_wind&=3
		case .RIGHT_BRACKET: editor_tune_wind|=4
		case: return false
		}
	case .Crumble:
		if key==.LEFT_BRACKET { editor_tune_crumble=(editor_tune_crumble+2)%3 }
		else if key==.RIGHT_BRACKET { editor_tune_crumble=(editor_tune_crumble+1)%3 }
		else { return false }
	case .Belt:
		if key==.LEFT || key==.LEFT_BRACKET { editor_tune_belt=0 }
		else if key==.RIGHT || key==.RIGHT_BRACKET { editor_tune_belt=1 }
		else { return false }
	case: return false
	}
	return true
}
editor_draw_gale_brush_hint :: proc() {
	#partial switch editor_brush {
	case .Wind:
		ui_copy("WIND / DIRECTION AND STRENGTH","Gió / Hướng và sức gió",ED_PANEL_X,535,13,TEAL)
		rw_text(editor_wind_label(editor_tune_wind),ED_PANEL_X,555,18,LIGHT)
		ui_copy("Strong" if editor_tune_wind&4!=0 else "Light","Mạnh" if editor_tune_wind&4!=0 else "Nhẹ",ED_PANEL_X+95,555,18,LIGHT)
		ui_copy("ARROWS aim / [ light / ] strong","Mũi tên chọn hướng / [ nhẹ / ] mạnh",ED_PANEL_X,606,13,LIGHT)
	case .Crumble:
		ui_copy("CRUMBLE / TIME AFTER CONTACT","Bục sụp / Trễ sau khi chạm",ED_PANEL_X,535,13,GOLD)
		labels:=[3]string{"0.4 s DELAY","0.8 s DELAY","1.2 s DELAY"}
		rw_text(labels[editor_tune_crumble],ED_PANEL_X,555,18,LIGHT)
		ui_copy("[ / ] changes delay","[ / ] đổi thời gian chờ",ED_PANEL_X,606,13,LIGHT)
	case .Water,.Valve: editor_draw_tide_hint()
	case .Shutter,.Phase,.Brake: editor_draw_beat_hint()
	case .Cable: editor_draw_cable_hint()
	case .Belt:
		ui_copy("BELT / MARKED ECHOES ONLY","Băng chuyền / Chỉ chở bóng đã đánh dấu",ED_PANEL_X,535,13,TEAL)
		ui_copy("Right >" if editor_tune_belt==1 else "< Left","Phải >" if editor_tune_belt==1 else "< Trái",ED_PANEL_X,555,18,LIGHT)
		ui_copy("LEFT/RIGHT aim; test E marks","Trái/phải chọn hướng; E đánh dấu khi thử",ED_PANEL_X,606,13,LIGHT)
	case:
		ui_copy("L line / I pick / M mirror","L Kẻ nét / I Chọn / M Đối xứng",ED_PANEL_X,535,14,LIGHT)
		ui_copy("U water / V valve / W C G devices","U Nước / V Van / W C G Thiết bị",ED_PANEL_X,554,14,TEAL)
		ui_copy("Ctrl+R rename / E export / I import","Ctrl+R Đổi tên / E Xuất / I Nhập",ED_PANEL_X,606,13,LIGHT)
	}
}
editor_draw_gale_cell :: proc(box:Rect,cell:Editor_Cell,tune:u8) {
	c:=editor_brush_colors[editor_terrain_brush(cell)]
	#partial switch cell {
	case .Wind:
		block(box.x+1,box.y+1,box.width-2,box.height-2,alpha(c,96 if tune&4!=0 else 46))
		rw_text(editor_wind_arrow(tune),i32(box.x+14),i32(box.y+11),25,c)
		if tune&4!=0 { block(box.x+5,box.y+39,box.width-10,3,c) }
	case .Crumble:
		block(box.x+2,box.y+2,box.width-4,box.height-4,alpha(c,110))
		line(box.x+24,box.y+9,box.x+21,box.y+22,2,c)
		line(box.x+21,box.y+22,box.x+30,box.y+34,2,c)
		for i in 0..<int(tune)+1 { block(box.x+5+f32(i)*8,box.y+39,6,2,LIGHT) }
	case .Belt:
		block(box.x+3,box.y+4,box.width-6,box.height-8,alpha(c,80))
		rw_text(">>" if tune==1 else "<<",i32(box.x+9),i32(box.y+10),22,c)
		block(box.x+6,box.y+40,box.width-12,3,c)
	}
}
