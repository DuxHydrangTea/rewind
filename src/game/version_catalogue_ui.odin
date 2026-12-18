package game

import "core:fmt"
import "core:os"
import "core:strings"
import profile "../profile"
import ui "../ui"
import rl "vendor:raylib"

VERSION_CATALOGUE_ENV :: "REWIND_VERSION_CATALOGUE"
VERSION_CATALOGUE_LINK :: Rect{944,70,171,36}
VERSION_CATALOGUE_CLEAR :: Rect{473,177,111,42}
VERSION_CATALOGUE_COPY :: Rect{867,550,313,41}
VERSION_CATALOGUE_BACK :: Rect{982,629,196,43}
VERSION_CATALOGUE_VISIBLE :: 7
VERSION_CATALOGUE_PANEL :: rl.Color{18,30,47,255}
Version_Snapshot_State :: enum {Unavailable,Invalid,Available}
Version_Catalogue_View :: struct {
	open,copy_focus,copied:bool,
	data:profile.Version_Catalogue,
	state:Version_Snapshot_State,
	kind:Profile_Help_Kind,
	query:[4]u8,
	query_n:int,
	matches:[profile.VERSION_ROWS]int,
	count,selected,scroll:int,
}
version_catalogue_view:Version_Catalogue_View

// Open one explicitly supplied, bounded regular file. Never search dist,
// profiles or archives; never run, hash, or even open any candidate binary.
version_catalogue_read :: proc(out:^profile.Version_Catalogue) -> Version_Snapshot_State {
	out^={}
	path,ok:=os.lookup_env(VERSION_CATALOGUE_ENV,context.allocator)
	defer delete(path)
	if !ok || path=="" { return .Unavailable }
	if !profile_help_clean_absolute(path) { return .Invalid }
	slash:=strings.last_index_byte(path,'/')
	if slash<1 || profile_help_root(path[:slash])!=.Folder { return .Invalid }
	info,e:=os.lstat(path,context.allocator)
	if e==.Not_Exist { return .Unavailable }
	if e!=nil { return .Invalid }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<i64(len(profile.VERSION_HEADER)) || info.size>profile.VERSION_WIRE_MAX { return .Invalid }
	bytes:[profile.VERSION_WIRE_MAX]u8
	content:=bytes[:int(info.size)]
	if rs_raw_read(path,content)!=.Good || !profile.version_catalogue_decode(string(content),out) { return .Invalid }
	return .Available
}

version_catalogue_refilter :: proc(v:^Version_Catalogue_View) {
	v.count,v.selected,v.scroll,v.copy_focus,v.copied=0,0,0,false,false
	digits:=string(v.query[:v.query_n])
	buf:[4]u8
	for row,i in v.data.rows[:v.data.count] {
		if digits!="" && !strings.contains(fmt.bprintf(buf[:],"%d",row.round),digits) { continue }
		v.matches[v.count]=i
		v.count+=1
	}
}
version_catalogue_begin :: proc(kind:Profile_Help_Kind) {
	v:=&version_catalogue_view
	v^={open=true,kind=kind}
	v.state=version_catalogue_read(&v.data)
	version_catalogue_refilter(v)
}
version_catalogue_move :: proc(v:^Version_Catalogue_View,d:int) {
	if v.count<=0 || d==0 { return }
	v.selected=clamp(v.selected+d,0,v.count-1)
	v.scroll=min(v.scroll,v.selected)
	v.scroll=max(v.scroll,v.selected+1-VERSION_CATALOGUE_VISIBLE)
	v.copy_focus,v.copied=false,false
}
version_catalogue_row_rect :: proc(i:int) -> Rect { return {86,234+f32(i*49),498,42} }
version_catalogue_selected :: proc(v:^Version_Catalogue_View) -> (profile.Version_Row,bool) {
	if v.count==0 { return {},false }
	return v.data.rows[v.matches[v.selected]],true
}
version_catalogue_preview_copyable :: proc(r:profile.Version_Row) -> bool {
	return r.round>0 && r.status==.Verified
}
version_catalogue_preview_command :: proc(buf:[]u8,round:int) -> string {
	if round<1 || round>9999 { return "" }
	return fmt.bprintf(buf,"python3 scripts/rewind_versions.py preview rewind-lan-%d --profile ten-ho-so --new",round)
}
version_catalogue_copy_preview :: proc(v:^Version_Catalogue_View) {
	r,ok:=version_catalogue_selected(v)
	if !ok || !version_catalogue_preview_copyable(r) { return }
	buf:[128]u8
	command:=version_catalogue_preview_command(buf[:len(buf)-1],r.round)
	if command=="" { return }
	buf[len(command)]=0
	rl.SetClipboardText(cstring(raw_data(buf[:])))
	v.copied=true
}

version_catalogue_input :: proc(buttons:UI_Buttons) {
	v:=&version_catalogue_view
	if !v.open { return }
	if buttons.back || buttons.pause || buttons.practice { v^={}; return }
	changed:=false
	for n:=rl.GetCharPressed(); n!=0; n=rl.GetCharPressed() {
		if n<'0' || n>'9' || v.query_n>=len(v.query) { continue }
		v.query[v.query_n]=u8(n)
		v.query_n+=1
		changed=true
	}
	if rl.IsKeyPressed(.DELETE) && v.query_n>0 { v.query_n=0; changed=true }
	if changed { version_catalogue_refilter(v) }
	version_catalogue_move(v,int(buttons.down)-int(buttons.up))
	if buttons.left { v.copy_focus=false }
	if buttons.right {
		r,ok:=version_catalogue_selected(v)
		v.copy_focus=ok && version_catalogue_preview_copyable(r)
	}
	if buttons.confirm && v.copy_focus { version_catalogue_copy_preview(v) }
	p,valid:=ui_pointer()
	if !valid { return }
	if p.x>=86 && p.x<584 && p.y>=234 && p.y<578 {
		wheel:=rl.GetMouseWheelMove()
		version_catalogue_move(v,int(wheel<0)-int(wheel>0))
	}
	if !rl.IsMouseButtonPressed(.LEFT) { return }
	if rl.CheckCollisionPointRec(p,VERSION_CATALOGUE_BACK) { v^={}; return }
	if rl.CheckCollisionPointRec(p,VERSION_CATALOGUE_CLEAR) { v.query_n=0; version_catalogue_refilter(v); return }
	if rl.CheckCollisionPointRec(p,VERSION_CATALOGUE_COPY) { version_catalogue_copy_preview(v); return }
	for i in 0..<min(VERSION_CATALOGUE_VISIBLE,v.count-v.scroll) {
		if !rl.CheckCollisionPointRec(p,version_catalogue_row_rect(i)) { continue }
		v.selected=v.scroll+i
		v.copy_focus,v.copied=false,false
		return
	}
}

version_catalogue_status :: proc(s:profile.Version_Status) -> (ui.Version_Status_Mark,string,string) {
	switch s {
	case .Verified: return .Verified,"Verified","Đã xác minh"
	case .Consistent: return .Unknown,"Self-consistent","Chỉ tự khớp"
	case .Missing_Binary: return .Missing,"Missing executable","Thiếu tệp chạy"
	case .Missing_Archive: return .Missing,"Missing archive","Thiếu gói"
	case .Mismatch: return .Mismatch,"Mismatch","Không khớp"
	case .Invalid: return .Mismatch,"Invalid","Không hợp lệ"
	case .Unsupported: return .Unknown,"Unsupported","Không hỗ trợ"
	case .Unknown: return .Unknown,"Unknown","Chưa rõ"
	}
	return .Unknown,"Unknown","Chưa rõ"
}

draw_version_catalogue_link :: proc() {
	r:=VERSION_CATALOGUE_LINK
	p,ok:=ui_pointer()
	c:=LIGHT if ok && rl.CheckCollisionPointRec(p,r) else TEAL
	rw_card(r,c,250)
	key:[25]u8
	label:[93]u8
	s:=fmt.bprintf(label[:],"%s / %s",ui_input_label(.Practice,key[:]),ui_words("Versions","Các bản"))
	ui_copy_fit(s,s,i32(r.x)+11,i32(r.y)+7,18,LIGHT,149)
}

version_catalogue_draw_list :: proc(v:^Version_Catalogue_View) {
	block(68,156,532,457,VERSION_CATALOGUE_PANEL)
	rl.DrawRectangleLinesEx({68,156,532,457},1,SLATE)
	rw_card({86,177,373,42},TEAL,248)
	b:[90]u8
	pick:=fmt.bprintf(b[:],"%s%s",ui_words("Filter number: ","Lọc số bản: "),string(v.query[:v.query_n]))
	profile_help_copy(pick,pick,101,184,20,23,LIGHT,344)
	rw_card(VERSION_CATALOGUE_CLEAR,TEAL,248)
	profile_help_copy("Clear","Xóa lọc",486,185,18,20,LIGHT,86)
	if v.count==0 {
		switch v.state {
		case .Unavailable:
			profile_help_copy("No inventory snapshot supplied.","Chưa có bản chụp danh mục.",102,254,22,24,LIGHT,460)
			profile_help_copy("See README to produce a snapshot.","Xem README để tạo bản chụp.",102,296,18,20,TEAL,460)
		case .Invalid:
			profile_help_copy("Could not read this snapshot.","Không đọc được bản chụp.",102,254,22,24,LIGHT,460)
		case .Available:
			profile_help_copy("No matching versions.","Không có bản phù hợp.",102,254,22,24,LIGHT,460)
		}
		return
	}
	p,mouse:=ui_pointer()
	for i in 0..<min(VERSION_CATALOGUE_VISIBLE,v.count-v.scroll) {
		j:=v.scroll+i
		r:=version_catalogue_row_rect(i)
		entry:=v.data.rows[v.matches[j]]
		mark,en,vi:=version_catalogue_status(entry.status)
		selected:=v.selected==j
		c:=LIGHT if selected || (mouse && rl.CheckCollisionPointRec(p,r)) else TEAL
		rw_card(r,c,246)
		if selected && !v.copy_focus { ui_card_focus(r) }
		ui.Draw_Version_Status(mark,{r.x+26,r.y+21},12,LIGHT)
		tag:=fmt.bprintf(b[:],"rewind-lan-%d",entry.round)
		profile_help_ascii(tag,i32(r.x)+50,i32(r.y)+11,22 if ui_large_hud() else 20,LIGHT,224)
		profile_help_copy(en,vi,i32(r.x)+276,i32(r.y)+7,19,22,LIGHT,202)
	}
	num:=fmt.bprintf(b[:],"%d / %d",v.selected+1,v.count)
	profile_help_copy(num,num,97,585,17,20,TEAL,130)
	profile_help_copy("Newest first","Mới nhất trước",346,585,17,20,TEAL,220)
}

version_catalogue_draw_details :: proc(v:^Version_Catalogue_View) {
	block(618,156,594,457,VERSION_CATALOGUE_PANEL)
	rl.DrawRectangleLinesEx({618,156,594,457},1,SLATE)
	profile_help_copy("Running build (--version)","Bản đang chạy (--version)",641,171,19,22,TEAL,280)
	profile_help_ascii(profile_help_build(),641,199,25,LIGHT,278)
	profile_help_copy("Current profile type","Loại hồ sơ hiện tại",930,171,19,22,TEAL,264)
	en,vi:=PROFILE_HELP_KIND_EN,PROFILE_HELP_KIND_VI
	profile_help_copy(en[v.kind],vi[v.kind],930,198,18,20,LIGHT,263)
	profile_help_copy("Selected version (selection does not launch)","Bản đã chọn (không khởi chạy)",641,244,19,22,TEAL,550)
	row,ok:=version_catalogue_selected(v)
	if !ok {
		profile_help_copy("No version selected.","Chưa chọn bản nào.",641,273,21,24,LIGHT,550)
		profile_help_copy("This panel opens no executable or save folder.","Bảng này không mở tệp chạy hay thư mục lưu.",641,337,19,22,LIGHT,550)
		return
	}
	b:[118]u8
	tag:=fmt.bprintf(b[:],"rewind-lan-%d",row.round)
	profile_help_ascii(tag,641,273,25,LIGHT,273)
	mark,se,sv:=version_catalogue_status(row.status)
	ui.Draw_Version_Status(mark,{955,287},11,LIGHT)
	profile_help_copy(se,sv,977,273,18,20,LIGHT,212)
	profile_help_copy("Snapshot only. Recheck with the preview command.","Chỉ là bản chụp. Kiểm tra lại bằng lệnh xem trước.",641,311,18,21,TEAL,550)
	if !version_catalogue_preview_copyable(row) {
		profile_help_copy("No verified launch candidate for this row.","Bản chụp chưa có bản chạy đã xác minh cho dòng này.",641,349,20,22,LIGHT,550)
		if row.status==.Consistent {
			profile_help_copy("A trusted independent hash is required; see README.","Cần mã băm tin cậy từ nguồn riêng; xem README.",641,388,18,20,TEAL,550)
		}
		profile_help_ascii("python3 scripts/rewind_versions.py list",641,435,20,LIGHT,553)
		return
	}
	profile_help_copy("1. Preview with a separate new profile", "1. Xem trước với hồ sơ mới riêng",641,349,20,22,LIGHT,550)
	cmd:=fmt.bprintf(b[:],"python3 scripts/rewind_versions.py preview rewind-lan-%d \\",row.round)
	profile_help_ascii(cmd,641,379,20,LIGHT,553)
	profile_help_ascii("  --profile ten-ho-so --new",641,402,20,LIGHT,553)
	profile_help_copy("2. Quit the game, then confirm using the preview token", "2. Thoát game rồi xác nhận bằng mã từ lệnh xem trước",641,435,19,21,LIGHT,555)
	cmd=fmt.bprintf(b[:],"python3 scripts/rewind_versions.py launch rewind-lan-%d \\",row.round)
	profile_help_ascii(cmd,641,464,20,LIGHT,553)
	profile_help_ascii("  --profile ten-ho-so --new --confirm TOKEN",641,487,20,LIGHT,553)
	profile_help_copy("Replace ten-ho-so with a new unused name.","Thay ten-ho-so bằng tên mới chưa dùng.",641,517,17,19,TEAL,560)
	rw_card(VERSION_CATALOGUE_COPY,TEAL,250)
	if v.copy_focus { ui_card_focus(VERSION_CATALOGUE_COPY) }
	profile_help_copy("Copy preview command","Sao chép lệnh xem trước",882,558,19,21,LIGHT,288)
	if v.copied { profile_help_copy("Preview copied","Đã chép xem trước",643,561,18,20,TEAL,212) }
	else {
		a,z:[24]u8
		text:=fmt.bprintf(b[:],"%s: %s  /  %s",ui_input_label(.Right,a[:]),ui_words("Focus","Chọn nút"),ui_input_label(.Confirm,z[:]))
		profile_help_copy(text,text,643,561,17,19,TEAL,212)
	}
}

draw_version_catalogue :: proc() {
	v:=&version_catalogue_view
	if !v.open { return }
	block(0,0,W,H,alpha(INK,244))
	rw_card({49,40,1182,647},TEAL,254)
	ui_label("LOCAL VERSIONS","CÁC BẢN REWIND",78,65,3.99,LIGHT)
	profile_help_copy("Read-only snapshot. Choosing a row never starts a game.", "Bản chụp chỉ đọc. Chọn dòng không khởi chạy game.",79,116,20,22,LIGHT,1106)
	version_catalogue_draw_list(v)
	version_catalogue_draw_details(v)
	key:[25]u8
	out:[144]u8
	s:=fmt.bprintf(out[:],"F6 / %s  |  %s / %s  |  %s",ui_words("Close","Đóng"),ui_input_label(.Back,key[:]),ui_words("Back","Quay lại"),
		ui_words("Type digits to filter","Gõ số để lọc"))
	ui_secondary(s,s,78,649,890,1.60,LIGHT)
	rw_card(VERSION_CATALOGUE_BACK,TEAL,250)
	ui.Draw_Icon(.Back,{1006,650},9,LIGHT)
	profile_help_copy("Profile help","Hồ sơ lưu",1024,637,21,23,LIGHT,145)
}
