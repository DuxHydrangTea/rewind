package game

import "core:fmt"
import rl "vendor:raylib"
import workshop "../workshop"

Editor_Trace_Tool :: enum u8 {Zone,Button,Sensor,Gate}
editor_trace_mode,editor_trace_drag:bool
editor_trace_tool:Editor_Trace_Tool
editor_trace_id,editor_trace_a,editor_trace_b:int
editor_trace_record_ticks:int=240
editor_trace_gate_ticks:int=180
editor_trace_latch:bool
ED_TRACE_ZONE_COLOR :: rl.Color{157,197,255,255}
ED_TRACE_CONTROL_COLOR :: rl.Color{249,197,118,255}

editor_trace_focus :: proc(id:int) {
	editor_trace_id=id
	ch:=editor_draft.trace_channels[id]
	editor_trace_record_ticks=int(ch.zone.record_ticks) if ch.zone.record_ticks>0 else ED_TRACE_MAX_TICKS
	editor_trace_gate_ticks=int(ch.gate_ticks) if ch.gate_ticks>0 else 180
	editor_trace_latch=ch.gate>0 && ch.gate_ticks==0
	editor_trace_drag=false
}

editor_trace_input :: proc(cell:int,tap,down,up,erase:bool) {
	ch:=&editor_draft.trace_channels[editor_trace_id]
	if rl.IsKeyPressed(.J) {
		editor_trace_tool=Editor_Trace_Tool((int(editor_trace_tool)+1)%4)
		editor_trace_drag=false
		return
	}
	if rl.IsKeyPressed(.COMMA) || rl.IsKeyPressed(.PERIOD) {
		d:=1 if rl.IsKeyPressed(.PERIOD) else -1
		editor_trace_focus((editor_trace_id+ED_TRACE_CAP+d)%ED_TRACE_CAP)
		return
	}
	if editor_draft.mix {
		if tap && editor_cell_valid(cell) {
			en,vi:=editor_trace_message(.No_Mix)
			editor_status=ui_words(en,vi)
		}
		return
	}
	d:=int(rl.IsKeyPressed(.RIGHT_BRACKET))-int(rl.IsKeyPressed(.LEFT_BRACKET))
	if d!=0 && editor_trace_tool==.Zone {
		before:=editor_draft
		editor_trace_record_ticks=clamp(editor_trace_record_ticks+12*d,ED_TRACE_MIN_TICKS,ED_TRACE_MAX_TICKS)
		if ch.zone.first!=0 { ch.zone.record_ticks=u16(editor_trace_record_ticks) }
		editor_commit(before)
		return
	}
	if editor_trace_tool==.Gate && (d!=0 || rl.IsKeyPressed(.F)) {
		before:=editor_draft
		if rl.IsKeyPressed(.F) { editor_trace_latch=!editor_trace_latch }
		if d!=0 { editor_trace_gate_ticks=clamp(editor_trace_gate_ticks+12*d,1,ED_TRACE_GATE_MAX) }
		if ch.gate!=0 { ch.gate_ticks=0 if editor_trace_latch else u16(editor_trace_gate_ticks) }
		editor_commit(before)
		return
	}
	if editor_trace_tool==.Zone {
		if erase {
			editor_trace_drag=false
			if workshop.Trace_Zone_Contains(ch.zone,cell) {
				before:=editor_draft
				ch.zone={}
				editor_commit(before)
			}
			return
		}
		if tap {
			editor_trace_drag=editor_cell_valid(cell)
			editor_trace_a,editor_trace_b=cell,cell
		}
		if !editor_trace_drag { return }
		if down && editor_cell_valid(cell) { editor_trace_b=cell }
		if up {
			editor_trace_drag=false
			before:=editor_draft
			if editor_trace_zone_put(&editor_draft,editor_trace_id,editor_trace_a,cell,editor_trace_record_ticks) {
				editor_commit(before)
			} else {
				editor_status=ui_words("Record zone needs 1–8 columns and 1–5 rows on the grid.","Vùng ghi phải nằm trên lưới, rộng 1–8 cột và cao 1–5 hàng.")
			}
		}
		return
	}
	if !editor_cell_valid(cell) || (!tap && !erase) { return }
	before:=editor_draft
	pos:=u8(cell+1)
	field:=&ch.button if editor_trace_tool==.Button else &ch.sensor if editor_trace_tool==.Sensor else &ch.gate
	if erase {
		if field^!=pos { return }
		field^=0
		if editor_trace_tool==.Gate { ch.gate_ticks=0 }
	} else {
		if editor_trace_tool==.Gate && cell<ED_COLS {
			editor_status=ui_words("A trace gate needs space for two rows.","Cổng Dấu Vọng cần chỗ cho hai hàng.")
			return
		}
		field^=pos
		if editor_trace_tool==.Gate { ch.gate_ticks=0 if editor_trace_latch else u16(editor_trace_gate_ticks) }
	}
	editor_commit(before)
}
editor_draw_trace_hint :: proc() {
	en:=[4]string{"Record zone","Play button","Trace sensor","Trace gate"}
	vi:=[4]string{"Vùng ghi","Nút phát","Cảm biến Dấu Vọng","Cổng Dấu Vọng"}
	i:=editor_trace_tool
	ui_copy(fmt.tprintf("TRACE / CHANNEL %d",editor_trace_id+1),fmt.tprintf("DẤU VỌNG / KÊNH %d",editor_trace_id+1),ED_PANEL_X,532,15,ED_TRACE_ZONE_COLOR)
	ui_copy(en[i],vi[i],ED_PANEL_X,553,16,LIGHT)
	if i==.Zone {
		n:=editor_trace_record_ticks
		ui_copy(fmt.tprintf("Drag • [ ] %d ticks",n),fmt.tprintf("Kéo vùng • [ ] %d tick",n),ED_PANEL_X,606,14,LIGHT)
	} else if i==.Gate {
		n:=editor_trace_gate_ticks
		if editor_trace_latch { ui_copy("F latch (stays open)","F chốt (mở hẳn)",ED_PANEL_X,606,14,LIGHT) }
		else { ui_copy(fmt.tprintf("F timed • [ ] %d ticks",n),fmt.tprintf("F hẹn giờ • [ ] %d tick",n),ED_PANEL_X,606,14,LIGHT) }
	} else { ui_copy("Click to place • RMB remove","Bấm để đặt • chuột phải xóa",ED_PANEL_X,606,14,LIGHT) }
	ui_copy_fit("J tool / , . channel / Ctrl+L exit","J chọn cọ / , . kênh / Ctrl+L thoát",ED_PANEL_X,626,13,TEAL,248)
}
editor_draw_trace_layout :: proc(r:^Editor_Room,x,y,dx,dy:f32,preview:bool) {
	for c,i in r.trace_channels {
		if c.zone.first!=0 {
			z:=workshop.Select_Rect(int(c.zone.first)-1,int(c.zone.last)-1)
			rect:=Rect{x+f32(z.x)*dx+1,y+f32(z.y)*dy+1,f32(z.w)*dx-2,f32(z.h)*dy-2}
			rl.DrawRectangleLinesEx(rect,2 if !preview else 1,alpha(ED_TRACE_ZONE_COLOR,215))
			if !preview { rw_text(fmt.tprintf("Z%d/%d",i+1,c.zone.record_ticks),i32(rect.x+4),i32(rect.y+2),13,ED_TRACE_ZONE_COLOR) }
		}
		for pos,n in ([3]u8{c.button,c.sensor,c.gate}) {
			if pos==0 { continue }
			at:=int(pos)-1
			base:=Vec{x+f32(at%ED_COLS)*dx,y+f32(at/ED_COLS)*dy}
			color:=ED_TRACE_CONTROL_COLOR if n==2 else ED_TRACE_ZONE_COLOR
			if n==2 { rl.DrawRectangleLinesEx({base.x+dx*0.2,base.y-dy+1,dx*0.6,2*dy-2},2,color) }
			else { rl.DrawCircleLinesV({base.x+dx/2,base.y+dy/2},min(dx,dy)*0.28,color) }
			if !preview {
				labels:=[3]string{"B","S","G"}
				rw_text(fmt.tprintf("%s%d",labels[n],i+1),i32(base.x+dx*0.28),i32(base.y+dy*0.26),14,color)
			}
		}
	}
	if !preview && editor_trace_drag {
		b:=workshop.Select_Rect(editor_trace_a,editor_trace_b)
		rl.DrawRectangleLinesEx({x+f32(b.x)*dx,y+f32(b.y)*dy,f32(b.w)*dx,f32(b.h)*dy},2,
			ED_TRACE_ZONE_COLOR if b.w<=workshop.TRACE_ZONE_W && b.h<=workshop.TRACE_ZONE_H else HOT)
	}
}
