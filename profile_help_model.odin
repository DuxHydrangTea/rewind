package main

import "core:fmt"
import "core:os"
import "core:strings"

Profile_Help_Kind :: enum {Default, Named, Snapshot, Recovery, Unknown, Disabled}
Profile_Help_Item :: enum {Settings, Journey, Campaign, Practice, Wind, Challenge, Workshop, Replays}
Profile_Help_Footprint :: enum {None, Regular, Folder, Uninspected}
Profile_Help_Controls :: struct {open, revealed, rollback:bool, focus:int}
PROFILE_HELP_PATH_CAP :: 4096

profile_help_build :: proc() -> string {
	// Shared with --version: embedded data from the running build, never a file
	// beside the installed binary or environment-provided build label.
	return strings.trim_space(string(#load("VERSION")))
}

profile_help_can_open :: proc(mode:Mode) -> bool { return mode==.Menu || mode==.Pause }

profile_help_step :: proc(m:^Profile_Help_Controls, mode:Mode, toggle,confirm,back:bool,
                          delta,click:int) -> bool {
	if !profile_help_can_open(mode) {
		used:=m.open
		m^={}
		return used
	}
	if !m.open {
		if !toggle { return false }
		m^={open=true}
		return true
	}
	if toggle || back { m^={}; return true }
	if delta!=0 { m.focus=(m.focus+clamp(delta,-1,1)+4)%4 }
	if click>=0 { m.focus=clamp(click,0,3) }
	if confirm || click>=0 {
		switch m.focus {
		case 0: m.revealed=!m.revealed; m.rollback=false
		case 1: m.rollback=false
		case 2: m.rollback=true; m.revealed=false
		case 3: m^={}
		}
	}
	return true
}

profile_help_clean_absolute :: proc(path:string) -> bool {
	if len(path)<2 || len(path)>PROFILE_HELP_PATH_CAP || path[0]!='/' { return false }
	for b in transmute([]u8)path { if b==0 { return false } }
	j:=1
	for i in 1..=len(path) {
		if i==len(path) || path[i]=='/' {
			part:=path[j:i]
			if part=="" || part=="." || part==".." { return false }
			j=i+1
		}
	}
	return true
}

profile_help_slug :: proc(name:string) -> bool {
	if len(name)==0 || len(name)>48 { return false }
	for c,i in transmute([]u8)name {
		if (c>='a' && c<='z') || (c>='0' && c<='9') { continue }
		if i>0 && c=='-' { continue }
		return false
	}
	return true
}

profile_help_kind :: proc(override:bool,path,name,kind,claimed,build:string) -> Profile_Help_Kind {
	if path=="" { return .Disabled }
	if !override && name=="" && kind=="" && claimed=="" { return .Default }
	if !override || build=="" || claimed!=build || !profile_help_slug(name) ||
	   !profile_help_clean_absolute(path) { return .Unknown }
	expected:=fmt.tprintf("/profiles/%s/save",name)
	if !strings.has_suffix(path,expected) { return .Unknown }
	switch kind {
	case "named": return .Named
	case "snapshot": return .Snapshot
	case "recovery": return .Recovery
	}
	return .Unknown
}

profile_help_fd :: proc(path:string) -> bool {
	prefix:="/proc/self/fd/"
	if !strings.has_prefix(path,prefix) { return false }
	n:=path[len(prefix):]
	if len(n)==0 || len(n)>9 || n[0]=='0' || (len(n)==1 && n[0]<'3') { return false }
	for c in transmute([]u8)n { if c<'0' || c>'9' { return false } }
	return true
}

profile_help_fd_matches :: proc(fd,path:string) -> bool {
	if !profile_help_fd(fd) || profile_help_root(path)!=.Folder { return false }
	fi,e:=os.stat(fd,context.allocator)
	if e!=nil { return false }
	defer os.file_info_delete(fi,context.allocator)
	named,err:=os.lstat(path,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(named,context.allocator)
	return fi.type==.Directory && named.type==.Directory && os.same_file(fi,named)
}

profile_help_escape :: proc(out:[]u8,input:string) -> int {
	digits:="0123456789ABCDEF"
	n:=0
	for b in transmute([]u8)input {
		if b>=32 && b<=126 && b!='\\' {
			if n>=len(out) { break }
			out[n]=b
			n+=1
		} else {
			if n+4>len(out) { break }
			out[n]= '\\'
			out[n+1]= 'x'
			out[n+2]=digits[b>>4]
			out[n+3]=digits[b&15]
			n+=4
		}
	}
	return n
}

profile_help_as_configured :: proc(path:string) -> string {
	if path=="" || os.is_absolute_path(path) { return strings.clone(path) }
	cwd,err:=os.get_working_directory(context.allocator)
	if err!=nil { return strings.clone(path) }
	defer delete(cwd)
	// No lexical cleanup: on a path with a symlink and '..' that could display
	// a different destination. This is the configured path, not a realpath.
	return fmt.aprintf("%s%s%s",cwd,"" if cwd=="/" else "/",path)
}

profile_help_probe :: proc(path:string,want:os.File_Type) -> Profile_Help_Footprint {
	info,e:=os.lstat(path,context.allocator)
	if e==.Not_Exist { return .None }
	if e!=nil { return .Uninspected }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=want { return .Uninspected }
	return .Folder if want==.Directory else .Regular
}

profile_help_root :: proc(path:string) -> Profile_Help_Footprint {
	if path=="" { return .None }
	if !profile_help_clean_absolute(path) { return .Uninspected }
	// Inspect parents before the final directory; do not knowingly traverse
	// links or special files. This UI metadata check is not a security boundary.
	for i in 1..=len(path) {
		if i<len(path) && path[i]!='/' { continue }
		k:=profile_help_probe(path[:i],.Directory)
		if k!=.Folder { return k }
	}
	return .Folder
}

profile_help_mark :: proc(root,leaf:string,want:os.File_Type) -> Profile_Help_Footprint {
	p:=fmt.aprintf("%s/%s",root,leaf)
	defer delete(p)
	return profile_help_probe(p,want)
}

profile_help_merge :: proc(a,b:Profile_Help_Footprint) -> Profile_Help_Footprint {
	if a==.Regular || a==.Folder { return a }
	return a if a==.Uninspected && b==.None else b
}

profile_help_footprint :: proc(path:string, matched_fd:bool=false) -> (root:Profile_Help_Footprint, items:[Profile_Help_Item]Profile_Help_Footprint) {
	root=.Folder if matched_fd else profile_help_root(path)
	if root!=.Folder {
		for i in Profile_Help_Item { items[i]=root }
		return
	}
	settings:=[?]string{UI_DATA3_NAME,UI_DATA2_NAME,UI_DATA_NAME}
	for leaf in settings {
		items[.Settings]=profile_help_merge(items[.Settings],profile_help_mark(path,leaf,.Regular))
	}
	items[.Journey]=profile_help_mark(path,JOURNEY_FILE,.Regular)
	for slot in 0..<ROOM_COUNT*3 {
		if items[.Campaign]==.Regular { break }
		prefixes,tails:=[?]string{"record-v3","record-v2","notes-v2"},[?]string{".bin",".bin.bak"}
		for prefix in prefixes {
			for tail in tails {
				leaf:=fmt.aprintf("%s-%d%s",prefix,slot,tail)
				items[.Campaign]=profile_help_merge(items[.Campaign],profile_help_mark(path,leaf,.Regular))
				delete(leaf)
			}
		}
	}
	items[.Practice]=profile_help_mark(path,"practice",.Directory)
	items[.Wind]=profile_help_mark(path,"ga-gio",.Directory)
	items[.Challenge]=profile_help_mark(path,"challenges",.Directory)
	items[.Workshop]=profile_help_merge(profile_help_mark(path,"workshop-rooms",.Directory),
	                                  profile_help_mark(path,"workshop-share",.Directory))
	items[.Replays]=profile_help_merge(profile_help_mark(path,"replays",.Directory),
	                                 profile_help_mark(path,"timelines",.Directory))
	return
}
