package main

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import "core:unicode/utf8"
import rl "vendor:raylib"

RB_LABEL_CAP :: 72
RB_RUNE_CAP :: 24
RB_CAP :: 16
RB_MAGIC :: u32(0x314B4252)
RB_Item :: struct {
	frame: u32,
	n: u8,
	text:[RB_LABEL_CAP]u8,
}
RB_File :: struct {
	magic,n:u32,
	key:u64,
	marks:[RB_CAP]RB_Item,
	digest:u32,
}
RB_View :: struct {
	file:RB_File,
	cursor:int,
	edit:RB_Item,
	renaming:bool,
	message:string,
}

rb_label :: proc(b:^RB_Item) -> string {
	return string(b.text[:min(b.n,RB_LABEL_CAP)])
}
rb_cp_ok :: proc(cp:rune) -> bool {
	return cp>=32 && cp!=127 && !(cp>=128 && cp<=159) &&
		cp<=0x10ffff && !(cp>=0xd800 && cp<=0xdfff) &&
		cp!=0xfeff && !(cp>=0x200b && cp<=0x200f) &&
		!(cp>=0x2028 && cp<=0x202e) && !(cp>=0x2060 && cp<=0x206f)
}
rb_valid_label :: proc(s:string,allow_empty:=false) -> bool {
	if len(s)>RB_LABEL_CAP { return false }
	n,visible:=0,false
	str:=s
	for len(str)>0 {
		cp,k:=utf8.decode_rune(str)
		if k<=0 || (cp==utf8.RUNE_ERROR && k==1) || !rb_cp_ok(cp) { return false }
		if cp!=' ' { visible=true }
		n+=1
		if n>RB_RUNE_CAP { return false }
		str=str[k:]
	}
	return visible || allow_empty
}
rb_set :: proc(b:^RB_Item,s:string) -> bool {
	if !rb_valid_label(s) { return false }
	b.n=u8(len(s))
	mem.zero_item(&b.text)
	copy(b.text[:],transmute([]u8)s)
	return true
}
rb_push :: proc(b:^RB_Item,cp:rune) {
	if !rb_cp_ok(cp) || utf8.rune_count(rb_label(b))>=RB_RUNE_CAP { return }
	bytes,n:=utf8.encode_rune(cp)
	if n==0 || int(b.n)+n>RB_LABEL_CAP { return }
	copy(b.text[b.n:],bytes[:n]); b.n+=u8(n)
}
rb_pop :: proc(b:^RB_Item) {
	if b.n==0 { return }
	_,n:=utf8.decode_last_rune(rb_label(b))
	if n>0 { b.n-=u8(n) }
}
rb_key :: proc(t:^RT_Tape) -> u64 {
	h:=rt_header(t)
	// Saved version is used by rt_header, so old and new tapes stay distinct.
	return hash.fnv64a(h[:])
}
rb_digest :: proc(f:^RB_File) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(f)[:offset_of(RB_File,digest)])
}
rb_storage :: proc(t:^RT_Tape) -> string {
	dir:=rec_tape_dir(t)
	defer delete(dir)
	if dir=="" { return "" }
	return fmt.aprintf("%s/bookmarks-v1-%016x.bin",dir,rb_key(t))
}
rb_read :: proc(t:^RT_Tape,out:^RB_File,path:string) -> RS_Status {
	state:=rs_raw_read(path,mem.ptr_to_bytes(out))
	if state!=.Good { return state }
	if out.magic!=RB_MAGIC || out.key!=rb_key(t) || out.n>RB_CAP || out.digest!=rb_digest(out) { return .Damaged }
	for i in 0..<out.n {
		p:=&out.marks[i]
		if p.frame>u32(t.n) || p.n>RB_LABEL_CAP || !rb_valid_label(rb_label(p)) { return .Damaged }
		if i>0 && p.frame<=out.marks[i-1].frame { return .Damaged }
	}
	return .Good
}
rb_load :: proc(t:^RT_Tape,v:^RB_View) {
	v^={}
	file:=&v.file
	path:=rb_storage(t)
	defer delete(path)
	if path!="" {
		state:=rb_read(t,file,path)
		if state==.Good { return }
		if state!=.Absent { v.message="BOOKMARK FILE KEPT / NOT READABLE" }
	}
	file^={magic=RB_MAGIC,key=rb_key(t)}
}
rb_save :: proc(t:^RT_Tape,v:^RB_View) -> bool {
	path:=rb_storage(t)
	defer delete(path)
	if path=="" { return false }
	dir:=rec_tape_dir(t)
	defer delete(dir)
	if err:=os.mkdir_all(dir); err!=nil && err!=.Exist { return false }
	old:RB_File
	state:=rb_read(t,&old,path)
	if state!=.Good && state!=.Absent { return false }
	v.file.digest=rb_digest(&v.file)
	return rs_replace(dir,path,mem.ptr_to_bytes(&v.file))
}
rb_add :: proc(t:^RT_Tape,v:^RB_View,frame:int) -> bool {
	if frame<0 || frame>t.n { return false }
	f:=&v.file
	at:=0
	for at<int(f.n) && int(f.marks[at].frame)<frame { at+=1 }
	if at<int(f.n) && f.marks[at].frame==u32(frame) { v.cursor=at; return false }
	if f.n==RB_CAP { return false }
	for i:=int(f.n); i>at; i-=1 { f.marks[i]=f.marks[i-1] }
	row:=&f.marks[at]
	row^={frame=u32(frame)}
	rb_set(row,fmt.tprintf("MỐC %d",f.n+1))
	f.n+=1
	v.cursor=at
	return true
}
rb_handle :: proc(t:^RT_Tape,v:^RT_View,index:^RT_Index,b:^RB_View) -> bool {
	if b.renaming {
		if rl.IsKeyPressed(.BACKSPACE) { rb_pop(&b.edit) }
		for {
			cp:=rl.GetCharPressed()
			if cp==0 { break }
			rb_push(&b.edit,cp)
		}
		if rl.IsKeyPressed(.ENTER) {
			if !rb_valid_label(rb_label(&b.edit)) { b.message="EMPTY OR INVALID LABEL"; return true }
			b.file.marks[b.cursor]=b.edit
			b.renaming=false
			b.message="BOOKMARK RENAMED" if rb_save(t,b) else "RENAMED HERE / NOT SAVED TO DISK"
		}
		if rl.IsKeyPressed(.ESCAPE) { b.renaming=false; b.message="RENAME CANCELLED" }
		return true
	}
	if rl.IsKeyPressed(.B) {
		if rb_add(t,b,v.frame) { b.message="BOOKMARK SAVED" if rb_save(t,b) else "BOOKMARK HERE / NOT SAVED TO DISK" }
		else { b.message="MARK EXISTS OR LIST FULL" }
	}
	n:=int(b.file.n)
	if n==0 { return false }
	if rl.IsKeyPressed(.UP) { b.cursor=(b.cursor+n-1)%n }
	if rl.IsKeyPressed(.DOWN) { b.cursor=(b.cursor+1)%n }
	if rl.IsKeyPressed(.N) {
		for rl.GetCharPressed()!=0 {}
		b.edit=b.file.marks[b.cursor]
		b.renaming=true
		v.paused=true
		return true
	}
	if rl.IsKeyPressed(.J) {
		rt_request_seek(t,v,index,int(b.file.marks[b.cursor].frame))
		return true
	}
	return false
}
rb_draw_label :: proc(text:string,x,y,size:f32,color:rl.Color) {
	ui_face_draw(text,x,y,size*0.9,color,395)
}

rb_ui :: proc(t:^RT_Tape,b:^RB_View,width:f32) {
	if b==nil { return }
	for m in b.file.marks[:b.file.n] {
		x:=24+width*f32(m.frame)/f32(max(t.n,1))
		rl.DrawTriangle({x-5,105},{x+5,105},{x,96},GOLD)
	}
	block(0,H-91,W,27,alpha(INK,225))
	if b.renaming {
		ui_label("Rename / Enter save / Esc cancel:","Đổi tên / Enter lưu / Esc hủy:",22,H-82,1.54,GOLD)
		rb_draw_label(rb_label(&b.edit),396,H-81,1.65,LIGHT)
		return
	}
	ui_label("B Mark / N Rename / Up Down Select / J Jump","B Đánh dấu / N Đổi tên / Lên xuống Chọn / J Đến mốc",24,H-82,1.47,GOLD)
	if b.file.n>0 {
		rb_draw_label(rb_label(&b.file.marks[b.cursor]),490,H-81,1.51,LIGHT)
	}
	if b.message!="" { ui_label(b.message,rb_display_message(b.message),906,H-82,1.39,TEAL) }
}

rb_display_message :: proc(s:string)->string {
	switch s {
	case "BOOKMARK SAVED": return "Đã lưu mốc"
	case "RENAME CANCELLED": return "Đã hủy đổi tên"
	case "EMPTY OR INVALID LABEL": return "Tên trống hoặc không hợp lệ"
	case "BOOKMARK RENAMED": return "Đã đổi tên mốc"
	case "RENAMED HERE / NOT SAVED TO DISK": return "Đổi tên tạm; chưa ghi vào tệp"
	case "BOOKMARK HERE / NOT SAVED TO DISK": return "Đánh dấu tạm; chưa ghi vào tệp"
	case "MARK EXISTS OR LIST FULL": return "Mốc đã có hoặc danh sách đầy"
	}
	return s
}
