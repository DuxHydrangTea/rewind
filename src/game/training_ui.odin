package game

import "core:fmt"
import rl "vendor:raylib"

TRAIN_NAMES_EN :: [TRAINING_COUNT]string{"TURN IN MID-AIR","TIME THE FERRY","CLIMB YOUR ECHO"}
TRAIN_NAMES_VI :: [TRAINING_COUNT]string{"ĐỔI HƯỚNG TRÊN KHÔNG","CANH NHỊP PHÀ","LEO BẰNG BÓNG"}
TRAIN_STEPS_EN :: [TRAINING_COUNT]string{
	"Jump right, turn left in the air, and land inside the light strip.",
	"Stand on the moving ferry, then jump onto the far stone bank.",
	"Touch the thorns to place an echo. Stand on it, then jump to the ledge.",
}
TRAIN_STEPS_VI :: [TRAINING_COUNT]string{
	"Nhảy sang phải, đổi hướng sang trái rồi đáp trong dải sáng.",
	"Đứng trên phà, canh nhịp rồi nhảy sang bờ đá bên kia.",
	"Chạm gai để lại bóng. Đứng lên bóng rồi nhảy lên bục.",
}

training_open_picker :: proc(g:^Game,t:^Training,selected:^int,demo:^bool) {
	kind:=t.kind
	training_clean(t)
	t.picker=true
	g.mode=.Practice_Menu
	selected^=max(0,int(kind)-1)
	demo^=false
}

training_picker_row :: proc(i:int) -> Rect { return {170,235+f32(i)*90,940,74} }

training_input :: proc(g:^Game,t:^Training,selected:^int,demo:^bool,buttons:UI_Buttons) -> bool {
	if g.mode==.Practice_Menu {
		if t.picker {
			if buttons.back || buttons.practice || rl.IsKeyPressed(.F3) {
				t.picker=false
				selected^=0
				return true
			}
			delta:=int(buttons.right || buttons.down)-int(buttons.left || buttons.up)
			selected^=(selected^+delta+TRAINING_COUNT)%TRAINING_COUNT
			if p,inside:=ui_pointer(); inside && rl.IsMouseButtonPressed(.LEFT) {
				for i in 0..<TRAINING_COUNT {
					if rl.CheckCollisionPointRec(p,training_picker_row(i)) {
						training_start(g,t,Training_Kind(i+1))
						return true
					}
				}
			}
			if buttons.confirm { training_start(g,t,Training_Kind(selected^+1)) }
			return true
		}
		p,inside:=ui_pointer()
		click:=inside && rl.IsMouseButtonPressed(.LEFT) && rl.CheckCollisionPointRec(p,{76,635,640,47})
		if click || rl.IsKeyPressed(.F3) || buttons.hint {
			training_open_picker(g,t,selected,demo)
			return true
		}
	}
	if t.kind!=.None && g.practice && (g.mode==.Play || g.mode==.Pause || g.mode==.Won) {
		if buttons.back || (g.mode==.Won && rl.IsKeyPressed(.F3)) {
			training_open_picker(g,t,selected,demo)
			return true
		}
		if g.mode==.Won && (buttons.confirm || buttons.reset) {
			training_start(g,t,t.kind)
			return true
		}
	}
	if !training_regular(g) || g.mode!=.Play { return false }
	if rl.IsKeyPressed(.F8) { t.slow=!t.slow; return true }
	if rl.IsKeyPressed(.F9) { training_tag(g,t); return true }
	if rl.IsKeyPressed(.F10) { training_reset_tag(g,t); return true }
	return false
}

training_draw_picker :: proc(t:^Training,selected:int) {
	block(0,0,W,H,alpha(INK,226))
	ui_copy("Training exercises","Bài tập kỹ năng",169,90,56,LIGHT)
	ui_copy("All three are open from the start. No campaign progress changes.",
	        "Cả ba bài đều mở sẵn. Không thay đổi tiến độ chiến dịch.",170,166,25,TEAL)
	names,vi:=TRAIN_NAMES_EN,TRAIN_NAMES_VI
	for i in 0..<TRAINING_COUNT {
		r:=training_picker_row(i)
		c:=GOLD if i==selected else TEAL
		rw_card(r,c,248)
		number(i+1,r.x+22,r.y+23,2,c)
		ui_copy(names[i],vi[i],i32(r.x+86),i32(r.y+20),26,LIGHT)
	}
	desc,vi_desc:=TRAIN_STEPS_EN,TRAIN_STEPS_VI
	i:=clamp(selected,0,TRAINING_COUNT-1)
	ui_copy(desc[i],vi_desc[i],171,538,23,LIGHT)
	left,right,ok,back:[40]u8
	msg:[190]u8
	en:=fmt.bprintf(msg[:],"%s / %s  Select    %s  Start    %s  Go back",
		ui_input_label(.Left,left[:]),ui_input_label(.Right,right[:]),
		ui_input_label(.Confirm,ok[:]),ui_input_label(.Back,back[:]))
	ui_copy(en,"Trái / phải: chọn   |   Xác nhận: tập   |   Quay lại: danh sách",171,617,20,TEAL)
}

training_draw_link :: proc() {
	rw_card({76,635,640,47},GOLD,250)
	buf,out:[80]u8
	k:=ui_input_label(.Hint,buf[:])
	msg:=fmt.bprintf(out[:],"F3 / %s  |  3 skill exercises (always open)",k)
	ui_copy(msg,"F3 | 3 bài luyện kỹ năng luôn mở",93,648,20,GOLD)
}

training_draw_hud :: proc(g:^Game,t:^Training) {
	if !training_regular(g) || g.mode!=.Play { return }
	if t.kind!=.None {
		en,vi:=TRAIN_STEPS_EN,TRAIN_STEPS_VI
		i:=int(t.kind)-1
		rw_card({42,164,885,48},GOLD,234)
		ui_copy(en[i],vi[i],58,178,20,LIGHT)
	}
	rw_card({42,592,712,102},TEAL,245)
	left,right:[128]u8
	msg:=fmt.bprintf(left[:],"Attempts %d  |  Safe landings %d  |  Falls %d",t.attempts,t.landings,t.deaths)
	vi:=fmt.bprintf(right[:],"Lượt thử %d | Đáp an toàn %d | Ngã %d",t.attempts,t.landings,t.deaths)
	ui_copy(msg,vi,59,604,19,LIGHT)
	if t.slow { ui_copy("F8 1/2 speed","F8 Tốc độ 1/2",59,633,17,GOLD) }
	else { ui_copy("F8 Full speed","F8 Tốc độ thường",59,633,17,TEAL) }
	ui_copy("F9 Set bookmark     F10 Retry from bookmark","F9 Đánh dấu     F10 Tập lại từ dấu",232,633,17,TEAL)
	if t.sandbox {
		ui_copy("Bookmark sandbox / no record writes","Tập thử từ dấu / không ghi kỷ lục",59,663,15,GOLD)
	} else if t.kind!=.None && !trip_practicing(g) {
		ui_copy("Back to exercise list","Quay lại danh sách bài tập",59,663,15,GOLD)
	}
	if t.notice_time<=0 { return }
	en,vi_notice:="", ""
	#partial switch t.notice {
	case .Marked: en,vi_notice="Bookmark set","Đã đặt dấu"
	case .Unstable: en,vi_notice="Land safely before bookmarking","Đáp an toàn rồi đặt dấu"
	case .No_Mark: en,vi_notice="No bookmark in this run","Lượt này chưa có dấu"
	case .Reset: en,vi_notice="Bookmark restored","Đã quay về dấu"
	}
	rw_card({817,611,421,52},GOLD,245)
	ui_copy(en,vi_notice,834,628,19,GOLD)
}

training_draw_marks :: proc(g:^Game,t:^Training) {
	if g.mode!=.Play { return }
	box:Rect
	#partial switch t.kind {
	case .Turn: box={TRAIN_LEFT,551,TRAIN_RIGHT-TRAIN_LEFT,5}
	case .Ferry: box={g.level.tiles[2].box.x+15,g.level.tiles[2].box.y-5,84,5}
	case .Echo: box={g.level.tiles[1].box.x+8,g.level.tiles[1].box.y-5,98,5}
	}
	if box.width>0 {
		rl.DrawRectangleRec(box,GOLD)
		line(box.x,box.y-8,box.x,box.y,2,GOLD)
		line(box.x+box.width,box.y-8,box.x+box.width,box.y,2,GOLD)
	}
	if !t.marked { return }
	m:=t.bookmark
	b:=m.hero.body
	x,y:=b.x+b.width/2,b.y+b.height
	id:=m.hero.ground
	if id>=0 && id<g.level.count {
		x+=g.level.tiles[id].box.x-m.level.tiles[id].box.x
	} else if id>=ECHO_BASE && id<ECHO_BASE+m.count {
		old:=m.bodies[id-ECHO_BASE]
		found:=false
		for e in g.bodies[:g.count] {
			if e.number==old.number { x+=e.box.x-old.box.x; y+=e.box.y-old.box.y; found=true; break }
		}
		if !found { return } // the saved echo still returns on F10
	}
	line(x,y-11,x+5,y-6,2,TEAL)
	line(x+5,y-6,x,y-1,2,TEAL)
	line(x,y-1,x-5,y-6,2,TEAL)
	line(x-5,y-6,x,y-11,2,TEAL)
}
