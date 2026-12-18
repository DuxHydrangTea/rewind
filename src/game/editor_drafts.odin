package game

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

ED_DRAFT_SCOPE :: "rewind-workshop-local-draft"
ED_DRAFT_VERSION :: 1
ED_DRAFT_CAP :: 16*1024

Editor_Draft_Snapshot :: struct {
	room:Editor_Room,
	meta:Editor_Metadata,
	version,room_version:int,
	raw:Editor_Portable_Digest,
}
Editor_Draft_Result :: enum {Saved, Exists, Invalid, Changed, Full, IO}
Editor_Draft_Wire :: struct {scope:string,version:int,room:string}

editor_draft_folder :: proc(root:string) -> string {
	if root=="" { return "" }
	return fmt.aprintf("%s/workshop-drafts",root)
}

editor_draft_encode :: proc(r:^Editor_Room,m:^Editor_Metadata) -> []u8 {
	room:=editor_serialize(r,nil,m)
	if room==nil { return nil }
	defer delete(room)
	wire:=Editor_Draft_Wire{ED_DRAFT_SCOPE,ED_DRAFT_VERSION,string(room)}
	out,err:=json.marshal(wire)
	if err!=nil || len(out)>ED_DRAFT_CAP { delete(out); return nil }
	return out
}

// Exact bounded envelope, existing strict Workshop schema, never a tape.
// A structurally valid draft may have unfinished geometry: the preview
// reports that, but it is still safe to return the user to editing it.
editor_draft_decode :: proc(data:[]u8,out:^Editor_Draft_Snapshot,seen_version:^int=nil) -> bool {
	if len(data)==0 || len(data)>ED_DRAFT_CAP || !editor_json_depth(data) || !json.is_valid(data,.JSON,true) { return false }
	value,err:=json.parse(data,.JSON,true)
	if err!=.None { return false }
	defer json.destroy_value(value)
	obj,ok:=value.(json.Object)
	if !ok || len(obj)!=3 { return false }
	if "scope" not_in obj || "version" not_in obj || "room" not_in obj { return false }
	scope,good_scope:=obj["scope"].(json.String)
	version,good_version:=obj["version"].(json.Integer)
	room_doc,good_room:=obj["room"].(json.String)
	if !good_scope || !good_version || !good_room || scope!=ED_DRAFT_SCOPE { return false }
	if seen_version!=nil && version>0 { seen_version^=int(version) }
	if version!=ED_DRAFT_VERSION { return false }
	proof:Editor_Proof
	pending:Editor_Pending_Proof
	candidate:Editor_Draft_Snapshot
	room:=transmute([]u8)string(room_doc)
	if !editor_deserialize(room,&candidate.room,&proof,true,&candidate.meta,false,&pending,false,&candidate.room_version) ||
	   proof.len!=0 || pending.bad || pending.proof.len!=0 || pending.claim!=0 { return false }
	candidate.version=int(version)
	candidate.raw=editor_digest(data)
	out^=candidate
	return true
}

editor_draft_read_path :: proc(path:string,out:^Editor_Draft_Snapshot) -> bool {
	info,err:=os.lstat(path,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<1 || info.size>ED_DRAFT_CAP { return false }
	f,open_err:=os.open(path,{.Read,.Non_Blocking})
	if open_err!=nil { return false }
	defer os.close(f)
	opened,stat:=os.fstat(f,context.allocator)
	if stat!=nil { return false }
	defer os.file_info_delete(opened,context.allocator)
	if opened.type!=.Regular || opened.size!=info.size || !os.same_file(info,opened) { return false }
	data:=make([]u8,int(opened.size))
	defer delete(data)
	n,read:=os.read_full(f,data)
	tail:[1]u8
	extra,_:=os.read(f,tail[:])
	return read==nil && n==len(data) && extra==0 && editor_draft_decode(data,out)
}
editor_draft_read :: proc(root,name:string,out:^Editor_Draft_Snapshot) -> bool {
	folder:=editor_draft_folder(root)
	defer delete(folder)
	if !editor_catalog_dir_ok(folder) { return false }
	path:=editor_named_path(folder,name)
	defer delete(path)
	return path!="" && editor_draft_read_path(path,out)
}

// Explicit same-draft replacement requires the exact existing file digest
// from a separate confirmation. A staged complete file becomes visible
// atomically; the previous file remains on any validation/write failure.
editor_draft_write :: proc(root,name:string,r:^Editor_Room,m:^Editor_Metadata,replace:^Editor_Portable_Digest=nil,existing:^Editor_Draft_Snapshot=nil) -> Editor_Draft_Result {
	folder:=editor_draft_folder(root)
	defer delete(folder)
	if !editor_catalog_dir_ok(folder) { return .Invalid }
	path:=editor_named_path(folder,name)
	defer delete(path)
	if path=="" { return .Invalid }
	info,stat:=os.lstat(path,context.allocator)
	if stat==nil {
		os.file_info_delete(info,context.allocator)
		current:Editor_Draft_Snapshot
		if !editor_draft_read_path(path,&current) { return .Invalid }
		if replace==nil {
			if existing!=nil { existing^=current }
			return .Exists
		}
		if replace^!=current.raw { return .Changed }
	} else {
		if stat!=.Not_Exist { return .IO }
		if replace!=nil { return .Changed }
		if editor_catalog_list(folder).count>=ED_ROOMS_CAP { return .Full }
	}
	data:=editor_draft_encode(r,m)
	if data==nil { return .Invalid }
	defer delete(data)
	checked:Editor_Draft_Snapshot
	if !editor_draft_decode(data,&checked) { return .Invalid }
	if err:=os.mkdir_all(folder,{.Read_User,.Write_User,.Execute_User}); err!=nil && err!=.Exist { return .IO }
	f,err:=os.create_temp_file(folder,"local-draft-*.tmp")
	if err!=nil { return .IO }
	tmp:=strings.clone(os.name(f))
	defer delete(tmp)
	defer os.remove(tmp)
	n,write:=os.write(f,data)
	close_err:=os.close(f)
	if write!=nil || close_err!=nil || n!=len(data) { return .IO }
	if replace==nil {
		link:=os.link(tmp,path)
		if link==.Exist { return .Changed }
		return .Saved if link==nil else .IO
	}
	if !editor_draft_read_path(path,&checked) || checked.raw!=replace^ { return .Changed }
	return .Saved if os.rename(tmp,path)==nil else .IO
}
