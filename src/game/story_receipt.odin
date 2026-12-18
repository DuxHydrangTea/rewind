package game

import "core:fmt"
import "core:hash"
import "core:strings"
import "core:sys/linux"
import profile "../profile"

// A receipt is local chapter credit, not a replay or an authenticity seal.
// Advance the story edition only for incompatible narrative/fact changes.
Story_Receipt_Status :: enum {Disabled,Empty,Ready,Corrupt,Mismatch,Unavailable}
Story_Receipts :: struct {status:Story_Receipt_Status, cleared:int, optional:[ROOM_COUNT]bool}
STORY_RECEIPT_DIR :: cstring("story-boundaries")
STORY_RECEIPT_LEAVES :: [ROOM_COUNT]cstring{
	"chapter-01.receipt","chapter-02.receipt","chapter-03.receipt","chapter-04.receipt","chapter-05.receipt",
}
STORY_RECEIPT_EDITION :: u64(1)
STORY_RECEIPT_BYTES :: 24
#assert(ROOM_COUNT==5)
STORY_RECEIPT_WIRE :: u8(1)
STORY_RECEIPT_DIR_FLAGS :: linux.Open_Flags{.DIRECTORY,.NOFOLLOW,.CLOEXEC}
STORY_RECEIPT_OWNER_DIR :: linux.Mode{.IRUSR,.IWUSR,.IXUSR}
STORY_RECEIPT_OWNER_FILE :: linux.Mode{.IRUSR,.IWUSR}

story_receipt_optional :: proc(chapter:int,extra_earned:bool) -> bool {
	return !extra_earned || chapter==2 || chapter==4
}

story_receipt_put64 :: proc(dst:[]u8,value:u64) {
	for i in 0..<8 { dst[i]=u8(value>>uint(i*8)) }
}

story_receipt_get64 :: proc(src:[]u8) -> (value:u64) {
	for i in 0..<8 { value|=u64(src[i])<<uint(i*8) }
	return
}

story_receipt_encode :: proc(chapter:int,extra_earned:bool) -> (b:[STORY_RECEIPT_BYTES]u8) {
	assert(chapter>=1 && chapter<=ROOM_COUNT && story_receipt_optional(chapter,extra_earned))
	copy(b[:4],transmute([]u8)string("RSR1"))
	b[4],b[5],b[6]=STORY_RECEIPT_WIRE,u8(chapter),u8(extra_earned)
	story_receipt_put64(b[8:16],STORY_RECEIPT_EDITION)
	story_receipt_put64(b[16:24],hash.fnv64a(b[:16]))
	return
}

story_receipt_decode :: proc(src:[]u8,chapter:int) -> (Story_Receipt_Status,bool) {
	if chapter<1 || chapter>ROOM_COUNT || len(src)!=STORY_RECEIPT_BYTES ||
	   string(src[:4])!="RSR1" || src[5]!=u8(chapter) || src[6]>1 || src[7]!=0 ||
	   !story_receipt_optional(chapter,src[6]!=0) ||
	   story_receipt_get64(src[16:])!=hash.fnv64a(src[:16]) { return .Corrupt,false }
	if src[4]!=STORY_RECEIPT_WIRE || story_receipt_get64(src[8:16])!=STORY_RECEIPT_EDITION {
		return .Mismatch,false
	}
	return .Ready,src[6]!=0
}

story_receipt_check_dir :: proc(fd:linux.Fd,private:bool) -> bool {
	m:linux.Stat
	if linux.fstat(fd,&m)!=.NONE || !linux.S_ISDIR(m.mode) || m.uid!=linux.geteuid() { return false }
	return !private || (m.mode&{.IWGRP,.IWOTH})=={}
}

// The existing launcher may hand us a selected directory as an inherited
// /proc/self/fd/N capability. Otherwise walk the absolute profile path one
// directory at a time with no symlink traversal. At most its final component
// is created, and only for a real first credit.
story_receipt_profile :: proc(path:string,create:bool) -> (linux.Fd,linux.Errno) {
	if profile.valid_fd_hint(path) {
		p,e:=strings.clone_to_cstring(path)
		if e!=nil { return -1,.ENOMEM }
		defer delete(p)
		fd,os_err:=linux.open(p,{.DIRECTORY,.CLOEXEC})
		if os_err!=.NONE { return -1,.EACCES }
		if !story_receipt_check_dir(fd,false) { _=linux.close(fd); return -1,.EACCES }
		return fd,.NONE
	}
	if !profile.valid_absolute_hint(path) { return -1,.EINVAL }
	dir,e:=linux.open("/",STORY_RECEIPT_DIR_FLAGS)
	if e!=.NONE { return -1,e }
	start:=1
	for i in 1..=len(path) {
		if i<len(path) && path[i]!='/' { continue }
		n:=i-start
		if n>255 { _=linux.close(dir); return -1,.ENAMETOOLONG }
		buf:[256]u8
		copy(buf[:n],transmute([]u8)path[start:i])
		name:=cstring(&buf[0])
		child,err:=linux.openat(dir,name,STORY_RECEIPT_DIR_FLAGS)
		if err==.ENOENT && create && i==len(path) {
			err=linux.mkdirat(dir,name,STORY_RECEIPT_OWNER_DIR)
			if err==.NONE && linux.fsync(dir)!=.NONE { _=linux.close(dir); return -1,.EIO }
			if err==.NONE || err==.EEXIST { child,err=linux.openat(dir,name,STORY_RECEIPT_DIR_FLAGS) }
		}
		_=linux.close(dir)
		if err!=.NONE { return -1,err }
		dir,start=child,i+1
	}
	if !story_receipt_check_dir(dir,false) { _=linux.close(dir); return -1,.EACCES }
	return dir,.NONE
}

story_receipt_namespace :: proc(root:linux.Fd,create:bool) -> (linux.Fd,linux.Errno) {
	dir,err:=linux.openat(root,STORY_RECEIPT_DIR,STORY_RECEIPT_DIR_FLAGS)
	if err==.ENOENT && create {
		err=linux.mkdirat(root,STORY_RECEIPT_DIR,STORY_RECEIPT_OWNER_DIR)
		if err==.NONE && linux.fsync(root)!=.NONE { return -1,.EIO }
		if err==.NONE || err==.EEXIST { dir,err=linux.openat(root,STORY_RECEIPT_DIR,STORY_RECEIPT_DIR_FLAGS) }
	}
	if err!=.NONE { return -1,err }
	if !story_receipt_check_dir(dir,true) { _=linux.close(dir); return -1,.EACCES }
	return dir,.NONE
}

story_receipt_same_file :: proc(a,b:linux.Stat) -> bool {
	return a.dev==b.dev && a.ino==b.ino && a.size==b.size && a.mode==b.mode &&
	       a.uid==b.uid && a.nlink==b.nlink && a.mtime==b.mtime && a.ctime==b.ctime
}

story_receipt_read_leaf :: proc(dir:linux.Fd,chapter:int) -> (Story_Receipt_Status,bool) {
	assert(chapter>=1 && chapter<=ROOM_COUNT)
	names:=STORY_RECEIPT_LEAVES
	// Inspect an O_PATH handle first. Never open a FIFO, link, socket or
	// device for reading; reopen only the exact regular inode inspected.
	handle,he:=linux.openat(dir,names[chapter-1],{.PATH,.NOFOLLOW,.CLOEXEC})
	if he==.ENOENT { return .Empty,false }
	if he!=.NONE { return .Unavailable,false }
	defer linux.close(handle)
	info:linux.Stat
	if linux.fstat(handle,&info)!=.NONE || !linux.S_ISREG(info.mode) ||
	   info.nlink!=1 || info.uid!=linux.geteuid() || (info.mode&{.IWGRP,.IWOTH})!={} {
		return .Unavailable,false
	}
	if info.size!=STORY_RECEIPT_BYTES { return .Corrupt,false }
	path,e:=strings.clone_to_cstring(fmt.tprintf("/proc/self/fd/%d",handle),context.temp_allocator)
	if e!=nil { return .Unavailable,false }
	fd,fe:=linux.open(path,{.CLOEXEC,.NONBLOCK})
	if fe!=.NONE { return .Unavailable,false }
	defer linux.close(fd)
	opened:linux.Stat
	if linux.fstat(fd,&opened)!=.NONE || !story_receipt_same_file(info,opened) { return .Unavailable,false }
	b:[STORY_RECEIPT_BYTES+1]u8
	total:=0
	for total<len(b) {
		n,err:=linux.read(fd,b[total:])
		if err!=.NONE { return .Unavailable,false }
		if n==0 { break }
		total+=n
	}
	if total!=STORY_RECEIPT_BYTES { return .Corrupt,false }
	after:linux.Stat
	if linux.fstat(fd,&after)!=.NONE || !story_receipt_same_file(info,after) { return .Unavailable,false }
	return story_receipt_decode(b[:total],chapter)
}

story_receipt_read_dir :: proc(dir:linux.Fd) -> (p:Story_Receipts) {
	p.status=.Empty
	gap:=false
	for chapter in 1..=ROOM_COUNT {
		status,optional:=story_receipt_read_leaf(dir,chapter)
		if status==.Empty { gap=true; continue }
		if gap {
			p.status=.Corrupt
			break
		}
		if status!=.Ready {
			p.status=status
			break
		}
		p.status,p.cleared,p.optional[chapter-1]=.Ready,chapter,optional
	}
	return
}

story_receipts_read :: proc() -> Story_Receipts {
	path:=rec_directory()
	defer delete(path)
	if path=="" { return {status=.Disabled} }
	root,e:=story_receipt_profile(path,false)
	if e==.ENOENT { return {status=.Empty} }
	if e!=.NONE { return {status=.Unavailable} }
	defer linux.close(root)
	dir,de:=story_receipt_namespace(root,false)
	if de==.ENOENT { return {status=.Empty} }
	if de!=.NONE { return {status=.Unavailable} }
	defer linux.close(dir)
	return story_receipt_read_dir(dir)
}

story_receipt_commit :: proc(root,dir:linux.Fd,chapter:int,extra_earned:bool,
                            after_sync:proc() -> bool=nil) -> bool {
	assert(chapter>=1 && chapter<=ROOM_COUNT)
	p:=story_receipt_read_dir(dir)
	if chapter<=p.cleared {
		return p.optional[chapter-1]==extra_earned && linux.fsync(dir)==.NONE && linux.fsync(root)==.NONE
	}
	if p.status!=.Ready && p.status!=.Empty || chapter!=p.cleared+1 { return false }
	wire:=story_receipt_encode(chapter,extra_earned)
	nonce:[8]u8
	if n,e:=linux.getrandom(nonce[:],{.NONBLOCK}); n!=len(nonce) || e!=.NONE { return false }
	temp,err:=strings.clone_to_cstring(fmt.tprintf(".receipt-incoming-%016x",story_receipt_get64(nonce[:])),context.temp_allocator)
	if err!=nil { return false }
	fd,fe:=linux.openat(dir,temp,{.WRONLY,.CREAT,.EXCL,.NOFOLLOW,.CLOEXEC},STORY_RECEIPT_OWNER_FILE)
	if fe!=.NONE { return false }
	moved:=false
	defer if !moved { _=linux.unlinkat(dir,temp,{}) }
	if linux.fchmod(fd,STORY_RECEIPT_OWNER_FILE)!=.NONE { _=linux.close(fd); return false }
	n,we:=linux.write(fd,wire[:])
	synced,closed:=linux.fsync(fd),linux.close(fd)
	if n!=len(wire) || we!=.NONE || synced!=.NONE || closed!=.NONE || (after_sync!=nil && !after_sync()) { return false }
	names:=STORY_RECEIPT_LEAVES
	move:=linux.renameat2(dir,temp,dir,names[chapter-1],{.NOREPLACE})
	if move==.EEXIST {
		status,extra:=story_receipt_read_leaf(dir,chapter)
		if status!=.Ready || extra!=extra_earned { return false }
	} else if move!=.NONE { return false }
	moved=move==.NONE
	return linux.fsync(dir)==.NONE && linux.fsync(root)==.NONE
}

story_receipt_publish :: proc(chapter:int,extra_earned:bool) -> bool {
	if chapter<1 || chapter>ROOM_COUNT || !story_receipt_optional(chapter,extra_earned) { return false }
	path:=rec_directory()
	defer delete(path)
	if path=="" { return false }
	root,e:=story_receipt_profile(path,chapter==1)
	if e!=.NONE { return false }
	defer linux.close(root)
	dir,de:=story_receipt_namespace(root,chapter==1)
	if de!=.NONE { return false }
	defer linux.close(dir)
	return story_receipt_commit(root,dir,chapter,extra_earned)
}
