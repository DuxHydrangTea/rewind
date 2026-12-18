package main

import "core:fmt"
import "core:os"

// Only these exact leaves below one difficulty are owned by suspend.
// Campaign PB/history, Workshop and other difficulties are not in this tree.
SS_LEAVES :: [3]string{"latest.suspend","previous.suspend","auto.suspend"}
SS_PRIVATE_DIR :: os.Permissions{.Read_User,.Write_User,.Execute_User}
Suspend_Revision :: enum {Latest,Previous,Auto}
Suspend_Read :: struct {
	status:Suspend_Status,
	meta:Suspend_Meta,
	legacy_build:string, // fixed known build tag, never packet text
	bytes:[]byte,
	previous,automatic:bool,
}

ss_mode_name :: proc(mode:Difficulty) -> string {
	switch mode {
	case .Standard: return "standard"
	case .Assist: return "assist"
	case .Hard: return "hard"
	}
	return ""
}

ss_root :: proc() -> string {
	base:=rec_directory()
	defer delete(base)
	return pk_child(base,"campaign-suspend")
}
ss_mode_dir :: proc(root:string,mode:Difficulty) -> string {
	name:=ss_mode_name(mode)
	if name=="" { return "" }
	return pk_child(root,name)
}

ss_leaf_state :: proc(path:string) -> Suspend_Status {
	i,e:=os.lstat(path,context.allocator)
	if e==.Not_Exist { return .None }
	if e!=nil { return .Unavailable }
	defer os.file_info_delete(i,context.allocator)
	return .Ready if i.type==.Regular else .Unavailable
}

ss_read_leaf :: proc(path:string,mode:Difficulty) -> (out:Suspend_Read) {
	info,e:=os.lstat(path,context.allocator)
	if e==.Not_Exist { return }
	out.status=.Unavailable
	if e!=nil { return }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular { return }
	if info.size<SUSPEND_HEAD || info.size>SUSPEND_MAX { out.status=.Corrupt; return }
	f,err:=os.open(path,{.Read,.Non_Blocking})
	if err!=nil { return }
	defer os.close(f)
	opened,stat:=os.fstat(f,context.allocator)
	if stat!=nil { return }
	defer os.file_info_delete(opened,context.allocator)
	if opened.type!=.Regular || !os.same_file(info,opened) || opened.size!=info.size ||
	   opened.modification_time!=info.modification_time { return }
	wire:=make([]byte,int(info.size))
	defer if out.status!=.Ready { delete(wire) }
	if n,read:=os.read_full(f,wire); read!=nil || n!=len(wire) { out.status=.Corrupt; return }
	done,done_err:=os.fstat(f,context.allocator)
	if done_err!=nil { return }
	defer os.file_info_delete(done,context.allocator)
	if done.size!=opened.size || done.modification_time!=opened.modification_time ||
	   !os.same_file(done,opened) { return }
	out.status=suspend_open_packet(wire,mode,&out.meta)
	if out.status==.Ready { out.bytes=wire }
	else if out.status==.Mismatch { out.legacy_build=suspend_known_legacy(wire) }
	return
}

// Migration previews must inspect the explicitly selected revision; a
// corrupt latest is not an instruction to open or replace another revision.
suspend_read_revision :: proc(mode:Difficulty,revision:Suspend_Revision) -> (out:Suspend_Read) {
	slot:=int(revision)
	if slot<0 || slot>=len(SS_LEAVES) { out.status=.Unavailable; return }
	root:=ss_root()
	defer delete(root)
	dir:=ss_mode_dir(root,mode)
	defer delete(dir)
	if dir=="" { out.status=.Unavailable; return }
	slots:=SS_LEAVES
	out=ss_read_leaf(fmt.tprintf("%s/%s",dir,slots[slot]),mode)
	out.previous,out.automatic=revision==.Previous,revision==.Auto
	return
}

suspend_read :: proc(mode:Difficulty) -> (out:Suspend_Read) {
	root:=ss_root()
	defer delete(root)
	dir:=ss_mode_dir(root,mode)
	defer delete(dir)
	if dir=="" { out.status=.Unavailable; return }
	slots:=SS_LEAVES
	for leaf,n in slots {
		path:=fmt.tprintf("%s/%s",dir,leaf)
		pick:=ss_read_leaf(path,mode)
		if pick.status==.Ready {
			pick.previous=n==1 || (n==2 && out.status!=.None)
			pick.automatic=n==2
			return pick
		}
		if out.status==.None && pick.status!=.None { out.status,out.legacy_build=pick.status,pick.legacy_build }
	}
	return
}

ss_stage :: proc(parent,pattern:string) -> string {
	path,e:=os.mkdir_temp(parent,pattern,context.allocator)
	if e!=nil { return "" }
	if os.chmod(path,SS_PRIVATE_DIR)!=nil { os.remove(path); delete(path); return "" }
	return path
}

ss_stage_file :: proc(stage,leaf:string,payload:[]byte) -> bool {
	path:=fmt.tprintf("%s/%s",stage,leaf)
	f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
	if e!=nil { return false }
	n,w:=os.write(f,payload)
	s,c:=os.sync(f),os.close(f)
	return n==len(payload) && w==nil && s==nil && c==nil
}

ss_sync_dir :: proc(path:string) {
	f,e:=os.open(path)
	if e!=nil { return }
	_ = os.sync(f)
	_ = os.close(f)
}

ss_publish :: proc(src,dest:string) -> bool {
	// Never replace links, directories, or files we cannot identify.
	return ss_leaf_state(dest)!=.Unavailable && os.rename(src,dest)==nil
}

suspend_write :: proc(mode:Difficulty,bytes:[]u8,automatic:=false,after_stage:proc()=nil) -> bool {
	if len(bytes)<SUSPEND_HEAD || len(bytes)>SUSPEND_MAX { return false }
	check:Suspend_Meta
	if suspend_open_packet(bytes,mode,&check)!=.Ready { return false }
	root:=ss_root()
	defer delete(root)
	dir:=ss_mode_dir(root,mode)
	defer delete(dir)
	if dir=="" { return false }
	if e:=os.mkdir_all(dir,SS_PRIVATE_DIR); e!=nil && e!=.Exist { return false }
	stage:=ss_stage(root,".incoming-*")
	if stage=="" { return false }
	defer delete(stage)
	candidate:=fmt.tprintf("%s/next",stage)
	backup:=fmt.tprintf("%s/prior",stage)
	defer {
		os.remove(candidate)
		os.remove(backup)
		os.remove(stage)
	}
	if !ss_stage_file(stage,"next",bytes) { return false }
	// The interruption test can stop here: candidate synced, nothing published.
	if after_stage!=nil { after_stage() }
	if automatic {
		if !ss_publish(candidate,fmt.tprintf("%s/auto.suspend",dir)) { return false }
		ss_sync_dir(dir)
		ss_sync_dir(root)
		return true
	}

	latest:=fmt.tprintf("%s/latest.suspend",dir)
	previous:=fmt.tprintf("%s/previous.suspend",dir)
	old:=ss_read_leaf(latest,mode)
	defer delete(old.bytes)
	if old.status==.Unavailable { return false }
	if old.status==.Ready {
		// Only a fully reconstructed previous revision may replace backup.
		// If promotion of the new primary fails, the old verified primary
		// still exists (and was safely duplicated rather than lost).
		if !ss_stage_file(stage,"prior",old.bytes) || !ss_publish(backup,previous) { return false }
		ss_sync_dir(dir)
	}
	// A damaged/incompatible latest never overwrites a potentially good
	// previous. Saving is explicit; no recovery path rewrites either file.
	if !ss_publish(candidate,latest) { return false }
	ss_sync_dir(dir)
	ss_sync_dir(root)
	return true
}

suspend_discard :: proc(mode:Difficulty,confirmed:=true) -> bool {
	if !confirmed { return false }
	root:=ss_root()
	defer delete(root)
	dir:=ss_mode_dir(root,mode)
	defer delete(dir)
	if dir=="" { return false }
	fi,e:=os.lstat(dir,context.allocator)
	if e==.Not_Exist { return true }
	if e!=nil { return false }
	defer os.file_info_delete(fi,context.allocator)
	if fi.type!=.Directory { return false }
	list,read:=os.read_directory_by_path(dir,4,context.allocator)
	defer os.file_info_slice_delete(list,context.allocator)
	if read!=nil || len(list)>3 { return false }
	for item in list {
		if item.type!=.Regular ||
		   (item.name!="latest.suspend" && item.name!="previous.suspend" && item.name!="auto.suspend") {
			return false
		}
	}
	stage:=ss_stage(root,".discard-*")
	if stage=="" { return false }
	defer delete(stage)
	defer os.remove(stage)
	detached:=fmt.tprintf("%s/record",stage)
	current,err:=os.lstat(dir,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(current,context.allocator)
	if current.type!=.Directory || !os.same_file(fi,current) ||
	   current.modification_time!=fi.modification_time { return false }
	// Atomic logical discard. Never delete a previous revision first and
	// leave a half-discarded mode that could accidentally resume on launch.
	if os.rename(dir,detached)!=nil { return false }
	ss_sync_dir(root)
	ok:=true
	for item in list {
		if failure:=os.remove(fmt.tprintf("%s/%s",detached,item.name)); failure!=nil { ok=false }
	}
	return os.remove(detached)==nil && ok
}
