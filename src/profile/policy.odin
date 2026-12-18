package profile

import "core:strings"

// Shared lexical policy. These checks neither open a path nor prove the
// identity of a path/descriptor; the invoking adapter owns those checks.
MAX_DISPLAY_PATH :: 4096
Kind :: enum {Default, Named, Snapshot, Recovery, Unknown, Disabled}

valid_absolute_hint :: proc(path:string) -> bool {
	if len(path)<2 || len(path)>MAX_DISPLAY_PATH || path[0]!='/' { return false }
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

valid_slug :: proc(name:string) -> bool {
	if len(name)==0 || len(name)>48 { return false }
	for c,i in transmute([]u8)name {
		if (c>='a' && c<='z') || (c>='0' && c<='9') { continue }
		if i>0 && c=='-' { continue }
		return false
	}
	return true
}

valid_fd_hint :: proc(path:string) -> bool {
	prefix:="/proc/self/fd/"
	if !strings.has_prefix(path,prefix) { return false }
	n:=path[len(prefix):]
	if len(n)==0 || len(n)>9 || n[0]=='0' || (len(n)==1 && n[0]<'3') { return false }
	for c in transmute([]u8)n { if c<'0' || c>'9' { return false } }
	return true
}

infer_kind :: proc(override:bool,path,name,kind,claimed,build:string) -> Kind {
	if path=="" { return .Disabled }
	if !override && name=="" && kind=="" && claimed=="" { return .Default }
	if !override || build=="" || claimed!=build || !valid_slug(name) || !valid_absolute_hint(path) {
		return .Unknown
	}
	prefix,suffix:="/profiles/","/save"
	last:=len(path)-len(suffix)
	first:=last-len(name)
	if first<len(prefix) || path[last:]!=suffix || path[first:last]!=name ||
	   path[first-len(prefix):first]!=prefix { return .Unknown }
	switch kind {
	case "named": return .Named
	case "snapshot": return .Snapshot
	case "recovery": return .Recovery
	}
	return .Unknown
}

// Escape in bytes, not Unicode code points. A truncated buffer never contains
// the first half of an escape and no filename escapes into the game's labels.
escape_display :: proc(out:[]u8,input:string) -> int {
	digits:="0123456789ABCDEF"
	n:=0
	for b in transmute([]u8)input {
		if b>=32 && b<=126 && b!='\\' {
			if n>=len(out) { break }
			out[n]=b
			n+=1
		} else {
			if n+4>len(out) { break }
			out[n]='\\'
			out[n+1]='x'
			out[n+2]=digits[b>>4]
			out[n+3]=digits[b&15]
			n+=4
		}
	}
	return n
}

// Stable save names; physical paths and persistence behavior stay in the
// adapter. Order is the existing user-visible latest, previous, then auto.
CAMPAIGN_SUSPEND :: "campaign-suspend"
Revision :: enum {Latest,Previous,Auto}
SUSPEND_LEAVES :: [3]string{"latest.suspend","previous.suspend","auto.suspend"}

suspend_leaf :: proc(revision:Revision) -> string {
	slot:=int(revision)
	if slot<0 || slot>=len(SUSPEND_LEAVES) { return "" }
	names:=SUSPEND_LEAVES
	return names[slot]
}

difficulty_name :: proc(mode:int) -> string {
	switch mode {
	case 0: return "standard"
	case 1: return "assist"
	case 2: return "hard"
	}
	return ""
}
