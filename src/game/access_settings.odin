package game

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import rl "vendor:raylib"

UI_DATA_MAGIC :: u32(0x52570101)
UI_DATA_NAME :: "interface-v1.bin"
UI_DATA2_NAME :: "interface-v2.bin"
UI_DATA2_MAGIC :: u32(0x52570201)
UI_DATA3_NAME :: "interface-v3.bin"
UI_DATA3_MAGIC :: u32(0x52570301)
UI_DATA4_NAME :: "interface-v4.bin"
UI_DATA4_MAGIC :: u32(0x52570401)
UI_Data :: struct {
	magic:u32,
	keys:[UI_Action]u16,
	pad:[UI_Action]u8,
	zone,flags:u8,
	checksum:u32,
}
UI_Data2 :: struct {
	magic:u32,
	base:UI_Data,
	master,menu,game,flags:u8,
	checksum:u32,
}
UI_Data3 :: struct {
	magic:u32,
	base:UI_Data2,
	cap,particles,flags,reserved:u8,
	checksum:u32,
}
UI_Data4 :: struct {
	magic:u32,
	base:UI_Data3,
	scale,flags:u8,
	reserved:u16,
	checksum:u32,
}
UI_Reset :: enum {Keyboard, Controller, Accessibility, Language, Audio}

ui_reset_category :: proc(s:^UI_Bindings, what:UI_Reset) {
	defaults:=ui_default_settings()
	switch what {
	case .Keyboard: s.keys,s.aliases=defaults.keys,defaults.aliases
	case .Controller: s.pad,s.dead_zone=defaults.pad,defaults.dead_zone
	case .Accessibility:
		s.reduce_motion,s.large_hud,s.contrast,s.jump_guide=defaults.reduce_motion,defaults.large_hud,defaults.contrast,defaults.jump_guide
		s.compact_hud,s.no_flashes=defaults.compact_hud,defaults.no_flashes
	case .Language: s.vietnamese=defaults.vietnamese
	case .Audio: s.master_volume,s.menu_volume,s.game_volume=defaults.master_volume,defaults.menu_volume,defaults.game_volume
	}
}

ui_data_digest :: proc(d:^UI_Data) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(d)[:offset_of(UI_Data,checksum)])
}

ui_data_encode :: proc(s:UI_Bindings) -> UI_Data {
	d:UI_Data
	d.magic=UI_DATA_MAGIC
	for i in UI_Action { d.keys[i]=u16(s.keys[i]); d.pad[i]=u8(s.pad[i]) }
	d.zone=u8(clamp(int(s.dead_zone*100+0.5),10,65))
	d.flags=(u8(s.reduce_motion) | u8(s.large_hud)<<1 | u8(s.contrast)<<2 |
		u8(s.jump_guide)<<3 | u8(s.aliases)<<4 | u8(s.vietnamese)<<5)
	d.checksum=ui_data_digest(&d)
	return d
}

ui_data_decode :: proc(d:^UI_Data,dst:^UI_Bindings) -> bool {
	if d.magic!=UI_DATA_MAGIC || d.zone<10 || d.zone>65 || d.flags>63 || d.checksum!=ui_data_digest(d) { return false }
	s:=ui_default_settings()
	for i in UI_Action {
		k:=rl.KeyboardKey(d.keys[i])
		p:=rl.GamepadButton(d.pad[i])
		if !ui_key_legacy(k) || p<=.UNKNOWN || p>.RIGHT_THUMB || p==.MIDDLE { return false }
		for j in UI_Action {
			if int(j)<int(i) && (s.keys[j]==k || s.pad[j]==p) { return false }
		}
		s.keys[i],s.pad[i]=k,p
	}
	s.dead_zone=f32(d.zone)/100
	s.reduce_motion,s.large_hud,s.contrast=d.flags&1!=0,d.flags&2!=0,d.flags&4!=0
	s.jump_guide,s.aliases,s.vietnamese=d.flags&8!=0,d.flags&16!=0,d.flags&32!=0
	dst^=s
	return true
}

ui_data2_digest :: proc(d:^UI_Data2) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(d)[:offset_of(UI_Data2,checksum)])
}
ui_data2_encode :: proc(s:UI_Bindings) -> UI_Data2 {
	d:=UI_Data2{magic=UI_DATA2_MAGIC,base=ui_data_encode(s),
		master=min(s.master_volume,100),menu=min(s.menu_volume,100),game=min(s.game_volume,100),
		flags=u8(s.compact_hud) | u8(s.no_flashes)<<1}
	d.checksum=ui_data2_digest(&d)
	return d
}
ui_data2_decode :: proc(d:^UI_Data2,s:^UI_Bindings) -> bool {
	if d.magic!=UI_DATA2_MAGIC || d.flags>3 || d.master>100 || d.menu>100 || d.game>100 ||
		d.checksum!=ui_data2_digest(d) || !ui_data_decode(&d.base,s) { return false }
	s.master_volume,s.menu_volume,s.game_volume=d.master,d.menu,d.game
	s.compact_hud,s.no_flashes=d.flags&1!=0,d.flags&2!=0
	return true
}

ui_settings_load_file :: proc(path:string,s:^UI_Bindings) -> bool {
	info, e:=os.lstat(path,context.allocator)
	if e!=nil { return false }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || (info.size!=size_of(UI_Data) && info.size!=size_of(UI_Data2)) { return false }
	f,err:=os.open(path)
	if err!=nil { return false }
	defer os.close(f)
	if info.size==size_of(UI_Data2) {
		d:UI_Data2
		n,read_err:=os.read_full(f,mem.ptr_to_bytes(&d))
		return read_err==nil && n==size_of(UI_Data2) && ui_data2_decode(&d,s)
	}
	d:UI_Data
	n,read_err:=os.read_full(f,mem.ptr_to_bytes(&d))
	return read_err==nil && n==size_of(UI_Data) && ui_data_decode(&d,s)
}

ui_data3_digest :: proc(d:^UI_Data3) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(d)[:offset_of(UI_Data3,checksum)])
}

ui_data3_encode :: proc(s:UI_Bindings) -> UI_Data3 {
	q:=s.quality
	if !perf_valid_quality(q) { q=perf_default_quality() }
	d:=UI_Data3{magic=UI_DATA3_MAGIC,base=ui_data2_encode(s),
		cap=q.cap,particles=q.particles,flags=u8(q.parallax)}
	d.checksum=ui_data3_digest(&d)
	return d
}

ui_data3_decode :: proc(d:^UI_Data3,s:^UI_Bindings) -> bool {
	q:=Perf_Quality{d.cap,d.particles,d.flags&1!=0}
	if d.magic!=UI_DATA3_MAGIC || d.flags>1 || d.reserved!=0 ||
		d.checksum!=ui_data3_digest(d) || !perf_valid_quality(q) { return false }
	if !ui_data2_decode(&d.base,s) { return false }
	s.quality=q
	return true
}

ui_settings_read_3 :: proc(path:string,s:^UI_Bindings) -> RS_Status {
	d:UI_Data3
	e:=rs_raw_read(path,mem.ptr_to_bytes(&d))
	return .Damaged if e==.Good && !ui_data3_decode(&d,s) else e
}

ui_valid_render_scale :: proc(scale:u8) -> bool { return scale==50 || scale==75 || scale==100 }
ui_safe_render_scale :: proc(scale:u8) -> u8 { return scale if ui_valid_render_scale(scale) else 100 }

ui_data4_digest :: proc(d:^UI_Data4) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(d)[:offset_of(UI_Data4,checksum)])
}
ui_data4_encode :: proc(s:UI_Bindings) -> UI_Data4 {
	d:=UI_Data4{magic=UI_DATA4_MAGIC,base=ui_data3_encode(s),
		scale=ui_safe_render_scale(s.render_scale),flags=u8(ui_valid_render_scale(s.render_scale) && s.render_adaptive)}
	d.checksum=ui_data4_digest(&d)
	return d
}
ui_data4_decode :: proc(d:^UI_Data4,s:^UI_Bindings) -> bool {
	if d.magic!=UI_DATA4_MAGIC || d.flags>1 || d.reserved!=0 || d.checksum!=ui_data4_digest(d) ||
	   !ui_data3_decode(&d.base,s) { return false }
	s.render_scale=ui_safe_render_scale(d.scale)
	s.render_adaptive=ui_valid_render_scale(d.scale) && d.flags!=0
	return true
}
ui_settings_read_4 :: proc(path:string,s:^UI_Bindings) -> RS_Status {
	d:UI_Data4
	e:=rs_raw_read(path,mem.ptr_to_bytes(&d))
	return .Damaged if e==.Good && !ui_data4_decode(&d,s) else e
}

ui_settings_load_from :: proc(dir:string,s:^UI_Bindings) -> bool {
	if dir=="" { return false }
	v4:=fmt.aprintf("%s/%s",dir,UI_DATA4_NAME)
	defer delete(v4)
	if ui_settings_read_4(v4,s)==.Good { return true }
	new_path:=fmt.aprintf("%s/%s",dir,UI_DATA3_NAME)
	defer delete(new_path)
	if ui_settings_read_3(new_path,s)==.Good { return true }
	path:=fmt.aprintf("%s/%s",dir,UI_DATA2_NAME)
	defer delete(path)
	if ui_settings_load_file(path,s) { return true }
	old:=fmt.aprintf("%s/%s",dir,UI_DATA_NAME)
	defer delete(old)
	return ui_settings_load_file(old,s)
}

ui_settings_save_to :: proc(dir:string,s:UI_Bindings) -> bool {
	if dir=="" { return false }
	if err:=os.mkdir_all(dir); err!=nil && err!=.Exist { return false }
	old:UI_Bindings
	v4:=fmt.aprintf("%s/%s",dir,UI_DATA4_NAME)
	defer delete(v4)
	status:=ui_settings_read_4(v4,&old)
	if status!=.Absent || ui_safe_render_scale(s.render_scale)!=100 || s.render_adaptive {
		if status!=.Absent && status!=.Good { return false }
		d:=ui_data4_encode(s)
		return rs_replace(dir,v4,mem.ptr_to_bytes(&d))
	}
	// Keep legacy settings portable until a render-scale option is opted into.
	path:=fmt.aprintf("%s/%s",dir,UI_DATA3_NAME)
	defer delete(path)
	e:=ui_settings_read_3(path,&old)
	if e!=.Absent && e!=.Good { return false }
	d:=ui_data3_encode(s)
	return rs_replace(dir,path,mem.ptr_to_bytes(&d))
}

ui_settings_init :: proc() { _=ui_settings() }
ui_disk_warning: bool
ui_settings_publish :: proc() {
	dir:=rec_directory()
	defer delete(dir)
	ui_disk_warning=dir!="" && !ui_settings_save_to(dir,ui_settings_state)
}
