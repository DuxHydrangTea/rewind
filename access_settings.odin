package main

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

UI_DATA_MAGIC :: u32(0x52570101)
UI_DATA_NAME :: "interface-v1.bin"
UI_DATA2_NAME :: "interface-v2.bin"
UI_DATA2_MAGIC :: u32(0x52570201)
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

ui_settings_load_from :: proc(dir:string,s:^UI_Bindings) -> bool {
	if dir=="" { return false }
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
	path:=fmt.aprintf("%s/%s",dir,UI_DATA2_NAME)
	defer delete(path)
	if info,err:=os.lstat(path,context.allocator); err==nil {
		os.file_info_delete(info,context.allocator)
		old:UI_Bindings
		if !ui_settings_load_file(path,&old) { return false }
	} else if err!=.Not_Exist { return false }
	d:=ui_data2_encode(s)
	f,ferr:=os.create_temp_file(dir,"interface-*.tmp")
	if ferr!=nil { return false }
	tmp:=strings.clone(os.name(f))
	defer delete(tmp)
	n,wr:=os.write(f,mem.ptr_to_bytes(&d))
	closed:=os.close(f)
	if wr==nil && n==size_of(UI_Data2) && closed==nil && os.rename(tmp,path)==nil { return true }
	os.remove(tmp)
	return false
}

ui_settings_init :: proc() { _=ui_settings() }
ui_disk_warning: bool
ui_settings_publish :: proc() {
	dir:=rec_directory()
	defer delete(dir)
	ui_disk_warning=dir!="" && !ui_settings_save_to(dir,ui_settings_state)
}
