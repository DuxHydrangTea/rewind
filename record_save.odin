package main

import "core:fmt"
import "core:mem"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

RS_Kind :: enum {Track, Notes}
RS_Status :: enum {Absent, Good, Damaged, Not_Regular, Unreadable}
RS_Recovery :: enum {None, Backup, Contained}

rs_profile_dir :: proc(practice:bool) -> string {
	base:=rec_directory()
	if !practice || base=="" { return base }
	defer delete(base)
	return fmt.aprintf("%s/practice",base)
}

rs_raw_read :: proc(path:string, out:[]u8) -> RS_Status {
	info,e:=os.lstat(path,context.allocator)
	if e==.Not_Exist { return .Absent }
	if e!=nil { return .Unreadable }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular { return .Not_Regular }
	if info.size!=i64(len(out)) { return .Damaged }
	f,open_err:=os.open(path,{.Read,.Non_Blocking})
	if open_err!=nil { return .Unreadable }
	defer os.close(f)
	fi,stat_err:=os.fstat(f,context.allocator)
	if stat_err!=nil { return .Unreadable }
	defer os.file_info_delete(fi,context.allocator)
	if fi.type!=.Regular || !os.same_file(info,fi) || fi.size!=info.size { return .Unreadable }
	_,read_err:=os.read_full(f,out)
	return .Good if read_err==nil else .Damaged
}

rs_valid :: proc(bytes:[]u8,slot:int,kind:RS_Kind) -> bool {
	switch kind {
	case .Track:
		t:Rec_Track
		if len(bytes)!=size_of(Rec_Track) { return false }
		copy(mem.ptr_to_bytes(&t),bytes)
		return t.magic==REC_MAGIC && int(t.slot)==slot &&
			t.ticks>0 && t.ticks<=0x7fff_ffff && t.stride>=4 &&
			t.stride<=1<<21 && t.stride & (t.stride-1)==0 &&
			t.n>0 && t.n<=REC_CAP && u32(t.n)==1+(t.ticks-1)/t.stride &&
			t.badges<=15 && rec_digest(&t)==t.checksum
	case .Notes:
		j:Rec_Journal
		if len(bytes)!=size_of(Rec_Journal) { return false }
		copy(mem.ptr_to_bytes(&j),bytes)
		return j.magic==RN_MAGIC && int(j.slot)==slot && rn_digest(&j)==j.digest &&
			rn_outcome_ok(&j.last) && rn_outcome_ok(&j.best) &&
			rn_outcome_ok(&j.low) && rn_outcome_ok(&j.high)
	}
	return false
}

rs_read :: proc(path:string,slot:int,kind:RS_Kind,out:[]u8) -> RS_Status {
	status:=rs_raw_read(path,out)
	if status==.Good && !rs_valid(out,slot,kind) { return .Damaged }
	return status
}

rs_load :: proc(path:string,slot:int,kind:RS_Kind,out:[]u8) -> (bool,RS_Recovery) {
	state:=rs_read(path,slot,kind,out)
	if state==.Good { return true,.None }
	bak:=fmt.aprintf("%s.bak",path)
	defer delete(bak)
	if rs_read(bak,slot,kind,out)==.Good { return true,.Backup }
	mem.zero_slice(out)
	return false,(.Contained if state!=.Absent else .None)
}

rs_note :: proc(r:^Run_Recorder, status:RS_Recovery) {
	if status!=.None { r.recovery=status }
}

rs_temp_write :: proc(dir,pattern:string,parts:..[]u8) -> string {
	f,e:=os.create_temp_file(dir,pattern)
	if e!=nil { return "" }
	path:=strings.clone(os.name(f))
	ok:=true
	for bytes in parts {
		n,err:=os.write(f,bytes)
		if n!=len(bytes) || err!=nil { ok=false; break }
	}
	synced:=os.sync(f)
	closed:=os.close(f)
	if !ok || synced!=nil || closed!=nil {
		os.remove(path)
		delete(path)
		return ""
	}
	return path
}

rs_quarantine :: proc(dir,path:string) -> bool {
	info,e:=os.lstat(path,context.allocator)
	if e!=nil { return false }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular { return false }
	_,base:=os.split_path(path)
	name:=fmt.aprintf("%s.corrupt-*",base)
	defer delete(name)
	// Only a unique file that we created is replaced, never an older quarantine.
	old:=rs_temp_write(dir,name)
	if old=="" { return false }
	defer delete(old)
	check,err:=os.lstat(path,context.allocator)
	if err==nil {
		same:=check.type==.Regular && os.same_file(info,check)
		os.file_info_delete(check,context.allocator)
		if same && os.rename(path,old)==nil { return true }
	}
	os.remove(old)
	return false
}

rs_replace :: proc(dir,path:string,parts:..[]u8) -> bool {
	tmp:=rs_temp_write(dir,"rewind-save-*.tmp",..parts)
	if tmp=="" { return false }
	defer delete(tmp)
	if os.rename(tmp,path)==nil { return true }
	os.remove(tmp)
	return false
}

rs_commit :: proc(dir,path:string,slot:int,kind:RS_Kind,out:[]u8) -> (bool,RS_Recovery) {
	if !rs_valid(out,slot,kind) { return false,.None }
	prev:=make([]u8,len(out))
	defer delete(prev)
	state:=rs_read(path,slot,kind,prev)
	recover:RS_Recovery
	switch state {
	case .Absent:
	case .Unreadable,.Not_Regular: return false,.Contained
	case .Damaged:
		if !rs_quarantine(dir,path) { return false,.Contained }
		recover=.Contained
	case .Good:
		bak:=fmt.aprintf("%s.bak",path)
		defer delete(bak)
		scratch:=make([]u8,len(out))
		defer delete(scratch)
		b:=rs_read(bak,slot,kind,scratch)
		if b==.Unreadable || b==.Not_Regular { return false,.Contained }
		if b==.Damaged && !rs_quarantine(dir,bak) { return false,.Contained }
		if !rs_replace(dir,bak,prev) { return false,.Contained }
		if b==.Damaged { recover=.Contained }
	}
	return rs_replace(dir,path,out),recover
}

draw_record_recovery :: proc(r:^Run_Recorder) {
	if r==nil || r.recovery==.None { return }
	msg:="ONE UNREADABLE SAVE ISOLATED / OTHER PROFILES KEPT"
	if r.recovery==.Backup { msg="RECOVERED FROM LAST GOOD BACKUP / OTHER PROFILES KEPT" }
	x,y,w:=f32(276),f32(654),f32(728)
	rl.DrawRectangleRounded({x,y,w,27},0.24,4,alpha(INK,240))
	center_text(msg,x+w/2,y+8,1.55,GOLD)
}
