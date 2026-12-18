package game

import "core:fmt"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

Profile_Help_View :: struct {
	controls:Profile_Help_Controls,
	kind:Profile_Help_Kind,
	root:Profile_Help_Footprint,
	items:[Profile_Help_Item]Profile_Help_Footprint,
	path:[PROFILE_HELP_PATH_CAP*4]u8,
	name:[255*4]u8,
	path_len,name_len,page:int,
	shortened,configured:bool,
}
profile_help_state: Profile_Help_View
profile_help_open: bool

PROFILE_HELP_KIND_EN :: [Profile_Help_Kind]string{
	.Default="DEFAULT PROFILE", .Named="NAMED PROFILE", .Snapshot="SNAPSHOT COPY",
	.Recovery="RESTORED COPY", .Unknown="UNKNOWN PROFILE MODE", .Disabled="SAVES DISABLED",
}
PROFILE_HELP_KIND_VI :: [Profile_Help_Kind]string{
	.Default="HỒ SƠ MẶC ĐỊNH", .Named="HỒ SƠ RIÊNG", .Snapshot="BẢN SAO KIỂM THỬ",
	.Recovery="BẢN SAO KHÔI PHỤC", .Unknown="KHÔNG RÕ LOẠI HỒ SƠ", .Disabled="ĐÃ TẮT LƯU",
}
PROFILE_HELP_ITEM_EN :: [Profile_Help_Item]string{
	.Settings="Interface settings",.Journey="Journey index",.Campaign="Campaign records",
	.Practice="Practice runs",.Wind="Wind Station",.Challenge="Challenge attempts",
	.Workshop="Workshop rooms / share",.Replays="Replay / timeline folders",
}
PROFILE_HELP_ITEM_VI :: [Profile_Help_Item]string{
	.Settings="Cài đặt giao diện",.Journey="Sổ hành trình",.Campaign="Kỷ lục chiến dịch",
	.Practice="Lượt luyện tập",.Wind="Ga Gió",.Challenge="Lượt thử thách",
	.Workshop="Xưởng / chia sẻ",.Replays="Thư mục phát lại",
}
PROFILE_HELP_STATUS_EN :: [Profile_Help_Footprint]string{
	.None="Not found",.Regular="File present",.Folder="Folder present",.Uninspected="Not inspected",
}
PROFILE_HELP_STATUS_VI :: [Profile_Help_Footprint]string{
	.None="Chưa thấy",.Regular="Có tệp",.Folder="Có thư mục",.Uninspected="Không kiểm tra",
}
PROFILE_HELP_SCOPE_EN :: [Profile_Help_Kind]string{
	.Default="Normal play can write here. Our tests use separate folders.",
	.Named="Launcher label. This game uses the configured folder, not the default.",
	.Snapshot="Launcher label. A test copy is separate from the default profile.",
	.Recovery="Launcher label. Try this restored copy before replacing anything.",
	.Unknown="Direct or unverified launch. Check this path before assuming isolation.",
	.Disabled="This launch has no active profile folder.",
}
PROFILE_HELP_SCOPE_VI :: [Profile_Help_Kind]string{
	.Default="Chơi thường có thể lưu ở đây. Kiểm thử dùng thư mục riêng.",
	.Named="Nhãn từ trình mở. Game dùng thư mục đã chọn, không dùng thư mục mặc định.",
	.Snapshot="Nhãn từ trình mở. Bản thử tách khỏi hồ sơ mặc định.",
	.Recovery="Nhãn từ trình mở. Nên thử bản khôi phục trước khi thay bất cứ thứ gì.",
	.Unknown="Mở trực tiếp hoặc chưa xác thực. Kiểm tra đường dẫn trước khi thử.",
	.Disabled="Phiên này không có thư mục lưu đang dùng.",
}
PROFILE_HELP_ROLLBACK_EN :: [6]string{
	"Quit all Rewind windows. Keep the current profile untouched.",
	"Keep a dated backup of the current folder and the old executable.",
	"Restore the backup into a new folder. Never merge or overwrite saves.",
	"Launch the matching older build pointed only at that separate copy.",
	"Verify progress and settings there. Keep the original if a check fails.",
	"See README / Safe profile rollback. This panel changes no files.",
}
PROFILE_HELP_ROLLBACK_VI :: [6]string{
	"Thoát hết cửa sổ Rewind. Giữ nguyên hồ sơ đang dùng.",
	"Giữ bản sao có ngày của thư mục hiện tại và tệp chạy cũ.",
	"Khôi phục bản sao vào thư mục mới. Không trộn hay ghi đè dữ liệu.",
	"Mở bản game cũ phù hợp và chỉ chọn thư mục bản sao đó.",
	"Kiểm tra tiến độ và cài đặt ở bản sao. Nếu lỗi, giữ nguyên bản gốc.",
	"Xem README, mục khôi phục an toàn. Bảng này không sửa tệp.",
}

profile_help_paths_source :: proc() -> (raw,display,profile_name:string,k:Profile_Help_Kind,matched_fd:bool) {
	raw=rec_directory()
	configured,override:=os.lookup_env("REWIND_SAVE_DIR",context.allocator)
	defer delete(configured)
	name,_:=os.lookup_env("REWIND_PROFILE_NAME",context.allocator)
	defer delete(name)
	kind,_:=os.lookup_env("REWIND_PROFILE_KIND",context.allocator)
	defer delete(kind)
	build,_:=os.lookup_env("REWIND_PROFILE_BUILD",context.allocator)
	defer delete(build)
	human,_:=os.lookup_env("REWIND_PROFILE_PATH",context.allocator)
	defer delete(human)
	hint:=human if human!="" else raw
	k=profile_help_kind(override,hint,name,kind,build,profile_help_build())
	if raw=="" { k=.Disabled }
	else if k==.Named || k==.Snapshot || k==.Recovery {
		if profile_help_fd_matches(raw,hint) { matched_fd=true }
		else { k=.Unknown }
	} else if human!="" { k=.Unknown }
	display=profile_help_as_configured(hint if matched_fd else raw)
	profile_name=strings.clone(name if k==.Named || k==.Snapshot || k==.Recovery else os.base(display))
	return
}

profile_help_snapshot :: proc(v:^Profile_Help_View) {
	raw,path,name,k,matched_fd:=profile_help_paths_source()
	defer delete(path)
	defer delete(name)
	defer delete(raw)
	v.kind=k
	v.root,v.items=profile_help_footprint(raw if matched_fd else path,matched_fd)
	v.configured=len(path)>0
}

// Called only on explicit Show path, and cleared on Hide or modal exit.
profile_help_reveal :: proc(v:^Profile_Help_View) {
	raw,path,name,_,_:=profile_help_paths_source()
	defer delete(raw)
	defer delete(path)
	defer delete(name)
	v.name_len=profile_help_escape(v.name[:],name[:min(len(name),255)])
	v.path_len=profile_help_escape(v.path[:],path[:min(len(path),PROFILE_HELP_PATH_CAP)])
	v.shortened=len(path)>PROFILE_HELP_PATH_CAP || len(name)>255
	v.page=0
}

profile_help_link_rect :: proc(mode:Mode) -> Rect {
	return {1030,555,174,48} if mode==.Menu else {979,657,251,46}
}

profile_help_buttons := [4]Rect {{167,284,230,45},{405,284,230,45},{643,284,230,45},{881,284,230,45}}

profile_help_columns :: proc() -> int { return 42 if ui_large_hud() else 48 }
profile_help_pages :: proc(v:^Profile_Help_View) -> int { return max(1,(v.path_len+profile_help_columns()*3-1)/(profile_help_columns()*3)) }

profile_help_available :: proc(g:^Game) -> bool {
	return profile_help_can_open(g.mode) && !ui_settings_open && !ui_restart_modal.open &&
	       !journey_view.open && !editor_open && !editor_job_busy()
}

profile_help_link :: proc(g:^Game) {
	if !profile_help_available(g) { return }
	r:=profile_help_link_rect(g.mode)
	rw_card(r,TEAL,246)
	buf:[27]u8
	linebuf:[90]u8
	key:=ui_input_label(.Hint,buf[:]) if ui_device_pad else "F6"
	cap:=fmt.bprintf(linebuf[:],"%s / %s",key,ui_words("Save profile","Hồ sơ lưu"))
	profile_help_copy(cap,cap,i32(r.x+13),i32(r.y+13),14,17,LIGHT,i32(r.width-26))
}

profile_help_control :: proc(g:^Game,buttons:UI_Buttons) -> bool {
	v:=&profile_help_state
	if !profile_help_available(g) {
		open:=v.controls.open
		if open { v^={}; version_catalogue_view={} }
		profile_help_open=false
		return open
	}
	if version_catalogue_view.open {
		if rl.IsKeyPressed(.F6) { v^={}; version_catalogue_view={}; profile_help_open=false }
		else { version_catalogue_input(buttons) }
		return true
	}
	versions:=v.controls.open && buttons.practice
	click:=-1
	toggle:=rl.IsKeyPressed(.F6) || (!v.controls.open && buttons.hint)
	if rl.IsMouseButtonPressed(.LEFT) {
		p,ok:=ui_pointer()
		if ok {
			if !v.controls.open { toggle=toggle || rl.CheckCollisionPointRec(p,profile_help_link_rect(g.mode)) }
			else {
				versions=versions || rl.CheckCollisionPointRec(p,VERSION_CATALOGUE_LINK)
				for r,i in profile_help_buttons {
					if rl.CheckCollisionPointRec(p,r) { click=i; break }
				}
			}
		}
	}
	if versions && !toggle {
		v.controls.revealed=false
		v.path,v.name={},{}
		v.path_len,v.name_len,v.page=0,0,0
		version_catalogue_begin(v.kind)
		return true
	}
	vertical:=int(buttons.down)-int(buttons.up)
	long_path:=v.controls.revealed && profile_help_pages(v)>1
	delta:=int(buttons.right)-int(buttons.left)
	if !long_path { delta+=vertical }
	old:=v.controls
	used:=profile_help_step(&v.controls,g.mode,toggle,buttons.confirm,buttons.back || buttons.pause,delta,click)
	profile_help_open=v.controls.open
	if !profile_help_open {
		if old.open { v^={} }
		return used
	}
	if !old.open { profile_help_snapshot(v) }
	if !old.revealed && v.controls.revealed && v.configured { profile_help_reveal(v) }
	else if old.revealed && !v.controls.revealed {
		v.path,v.name={},{}
		v.name_len,v.path_len,v.page=0,0,0
	} else if long_path {
		wheel:=rl.GetMouseWheelMove()
		v.page=clamp(v.page+vertical+int(wheel<0)-int(wheel>0),0,profile_help_pages(v)-1)
	}
	if old!=v.controls { ui_sound_click() }
	return used
}

profile_help_ascii :: proc(s:string,x,y,size:i32,c:rl.Color,max_width:i32=0) {
	// Raylib needs a NUL-terminated C string. Never hand it a substring that
	// could spill into a hidden part of the profile name or the next page.
	buf:[256]u8
	n:=min(len(s),len(buf)-1)
	copy(buf[:n],transmute([]u8)s[:n])
	label:=cstring(raw_data(buf[:]))
	sz:=size
	if max_width>0 {
		width:=rl.MeasureText(label,sz)
		if width>max_width { sz=max(12,sz*max_width/width) }
	}
	rl.DrawText(label,x,y,sz,c)
}

profile_help_copy :: proc(en,vi:string,x,y,regular,large:i32,c:rl.Color,max_width:i32=1000) {
	s:=large if ui_large_hud() else regular
	ui_copy_fit(en,vi,x,y,s,c,max_width)
}

profile_help_paths :: proc(v:^Profile_Help_View) {
	if !v.configured {
		profile_help_copy("No path is configured.","Không có đường dẫn lưu.",167,170,21,23,TEAL)
		return
	}
	if !v.controls.revealed {
		profile_help_copy("Name and local path hidden. Choose Show path to reveal them.",
		                  "Đã ẩn tên và đường dẫn. Chọn Hiện đường dẫn để xem.",167,181,21,23,TEAL)
		profile_help_copy("Read-only overview. Opening it never creates or replaces a save.",
		                  "Chỉ để xem. Mở bảng này không tạo hay ghi đè tệp lưu.",167,216,19,21,LIGHT)
		return
	}
	cap:[140]u8
	short:=min(v.name_len,36)
	name:=fmt.bprintf(cap[:],"%s%s",string(v.name[:short]),"..." if short<v.name_len else "")
	profile_help_copy("Profile:","Hồ sơ:",167,171,18,20,TEAL,110)
	profile_help_ascii(name,270,170,21 if ui_large_hud() else 18,LIGHT)
	n:=profile_help_columns()
	for row in 0..<3 {
		start:=n*(v.page*3+row)
		if start>=v.path_len { break }
		part:=string(v.path[start:min(v.path_len,start+n)])
		// Preserve case and punctuation in paths even on the VI display.
		profile_help_ascii(part,167,i32(195+25*row),21 if ui_large_hud() else 18,LIGHT)
	}
	pages:=profile_help_pages(v)
	if pages>1 || v.shortened {
		s:=fmt.bprintf(cap[:],"%s %d/%d%s",ui_words("Up / Down","Lên / Xuống"),v.page+1,pages,
			ui_words(" (limited)"," (giới hạn)") if v.shortened else "")
		profile_help_copy(s,s,850,242,17,20,GOLD,260)
	}
}

profile_help_footprint_draw :: proc(v:^Profile_Help_View) {
	en,vi:=PROFILE_HELP_ITEM_EN,PROFILE_HELP_ITEM_VI
	se,sv:=PROFILE_HELP_STATUS_EN,PROFILE_HELP_STATUS_VI
	for k in Profile_Help_Item {
		i:=int(k)
		x,y:=i32(167+i%2*480),i32(357+i/2*56)
		res:=v.items[k]
		c:=TEAL
		if res==.None { c=SLATE }
		if res==.Uninspected { c=GOLD }
		rw_card({f32(x),f32(y),464,49},c,248)
		profile_help_copy(en[k],vi[k],x+13,y+15,19,22,LIGHT,277)
		profile_help_copy(se[res],sv[res],x+295,y+15,18,20,TEAL if res==.Regular || res==.Folder else LIGHT,157)
	}
	if v.root==.Uninspected {
		profile_help_copy("Folder not checked: unavailable, non-directory or uses a link.",
		                  "Chưa kiểm tra: không mở được, không phải thư mục hoặc qua liên kết.",167,594,19,23,GOLD)
	} else if v.root==.None {
		profile_help_copy("No existing folder was found. This help did not create one.",
		                  "Chưa thấy thư mục. Bảng trợ giúp không tạo thư mục mới.",167,594,19,23,TEAL)
	} else {
		profile_help_copy("Presence only. A folder can be empty; files were not opened.",
		                  "Chỉ báo có tệp hay thư mục. Không mở tệp. Thư mục có thể rỗng.",167,594,19,23,TEAL)
	}
}

profile_help_draw :: proc() {
	v:=&profile_help_state
	if !v.controls.open { return }
	if version_catalogue_view.open { draw_version_catalogue(); return }
	block(0,0,W,H,alpha(INK,237))
	rw_card({126,44,1028,632},TEAL)
	ui_label("SAVE PROFILE","HỒ SƠ LƯU",166,70,3.5,GOLD)
	b:[96]u8
	// Use the regular font to preserve the exact spelling from --version.
	profile_help_ascii(profile_help_build(),752,78,23,LIGHT)
	profile_help_copy("Running build","Bản game đang chạy",752,60,15,18,TEAL,350)
	draw_version_catalogue_link()
	en,vi:=PROFILE_HELP_KIND_EN,PROFILE_HELP_KIND_VI
	kind_color:=GOLD if v.kind==.Unknown else TEAL
	u,vv:=PROFILE_HELP_SCOPE_EN,PROFILE_HELP_SCOPE_VI
	ui_label(en[v.kind],vi[v.kind],167,116,2,kind_color)
	profile_help_copy(u[v.kind],vv[v.kind],167,143,18,21,LIGHT)
	profile_help_paths(v)
	en_buttons:=[?]string{"Show path" if !v.controls.revealed else "Hide path","Data footprint","Safe rollback","Close"}
	vi_buttons:=[?]string{"Hiện đường dẫn" if !v.controls.revealed else "Ẩn đường dẫn","Dữ liệu đã lưu","Khôi phục an toàn","Đóng"}
	for r,i in profile_help_buttons {
		c:=TEAL
		if i==v.controls.focus { c=GOLD }
		rw_card(r,c)
		if i==v.controls.focus { block(r.x+2,r.y+6,3,r.height-12,c) }
		if i==1 && !v.controls.rollback || i==2 && v.controls.rollback { block(r.x+12,r.y+r.height-6,r.width-24,2,TEAL) }
		profile_help_copy(en_buttons[i],vi_buttons[i],i32(r.x+16),i32(r.y+13),19,21,LIGHT,198)
	}
	if v.controls.rollback {
		steps_e,steps_v:=PROFILE_HELP_ROLLBACK_EN,PROFILE_HELP_ROLLBACK_VI
		for i in 0..<5 {
			y:=i32(365+i*43)
			number(i+1,169,f32(y),1.8,GOLD)
			profile_help_copy(steps_e[i],steps_v[i],202,y,22,24,LIGHT,890)
		}
		profile_help_copy(steps_e[5],steps_v[5],167,594,19,23,TEAL)
	} else { profile_help_footprint_draw(v) }
	keybuf:[27]u8
	foot:=fmt.bprintf(b[:],"F6 / %s    %s / %s",ui_words("Close","Đóng"),ui_input_label(.Confirm,keybuf[:]),ui_words("Select","Chọn"))
	profile_help_copy(foot,foot,167,633,17,20,TEAL)
}
