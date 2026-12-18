package main

import "core:os"

Editor_Transfer_Read :: struct {
	room:Editor_Room,
	meta:Editor_Metadata,
	proof:Editor_Proof,
	raw:Editor_Portable_Digest,
	claim:Editor_Transfer_Claim,
	receipt:Editor_Transfer_Proof,
	reason:Editor_Transfer_Skip,
	source_version,draft_version:int,
}

editor_transfer_bytes :: proc(path:string,cap:int) -> ([]u8,Editor_Transfer_Skip) {
	info,err:=os.lstat(path,context.allocator)
	if err==.Not_Exist { return nil,.Missing }
	if err!=nil { return nil,.Invalid }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular { return nil,.File_Type }
	if info.size>i64(cap) { return nil,.Too_Large }
	if info.size<1 { return nil,.Invalid }
	f,open_err:=os.open(path,{.Read,.Non_Blocking})
	if open_err!=nil { return nil,.Invalid }
	defer os.close(f)
	opened,stat:=os.fstat(f,context.allocator)
	if stat!=nil { return nil,.Invalid }
	defer os.file_info_delete(opened,context.allocator)
	if opened.type!=.Regular || opened.size!=info.size || !os.same_file(info,opened) { return nil,.File_Type }
	data:=make([]u8,int(opened.size))
	n,read:=os.read_full(f,data)
	tail:[1]u8
	extra,_:=os.read(f,tail[:])
	if read!=nil || n!=len(data) || extra!=0 { delete(data); return nil,.Invalid }
	return data,.None
}

// Verification uses the recipient build's canonical room round-trip and
// exact native simulation, not a claim, an older digest, or a tape paste.
editor_transfer_verify_native :: proc(r:^Editor_Room,m:^Editor_Metadata,candidate:^Editor_Pending_Proof) -> bool {
	encoded:=editor_serialize(r,nil,m)
	defer delete(encoded)
	if encoded==nil { return false }
	staged:Editor_Room
	author:Editor_Metadata
	empty:Editor_Proof
	if !editor_deserialize(encoded,&staged,&empty,true,&author,false) || staged!=r^ || author!=m^ { return false }
	p:=&candidate.proof
	outcome:Challenge_Outcome
	return editor_replay(&staged,p.tape[:p.len],p.checksum,&author.rules,&outcome) &&
	       (candidate.claim==0 || (outcome.passed && candidate.claim==editor_goal_checksum(&staged,author.rules)))
}

editor_transfer_load :: proc(path:string,drafts,include_replay,destination_probe:bool) -> (out:Editor_Transfer_Read) {
	data,reason:=editor_transfer_bytes(path,ED_DRAFT_CAP if drafts else ED_FILE_CAP)
	out.reason=reason
	if reason!=.None { return }
	defer delete(data)
	out.raw=editor_digest(data)
	if drafts {
		draft:Editor_Draft_Snapshot
		if !editor_draft_decode(data,&draft,&out.draft_version) {
			out.reason=.Unsupported if out.draft_version>ED_DRAFT_VERSION else .Invalid
			return
		}
		out.room,out.meta,out.source_version=draft.room,draft.meta,draft.room_version
		return
	}
	candidate:Editor_Pending_Proof
	if !editor_deserialize(data,&out.room,&out.proof,true,&out.meta,false,&candidate,source_version=&out.source_version) {
		out.reason=.Unsupported if out.source_version>ED_VERSION else .Invalid
		return
	}
	if candidate.bad {
		out.claim,out.receipt=.Malformed,.Unverified
		if destination_probe { out.reason=.Invalid }
		return
	}
	if candidate.proof.len==0 { return }
	out.claim=.Portal if candidate.claim==0 else .Goal
	if destination_probe {
		// Duplicate comparison only. Do not run unrelated destination
		// receipts. Matching canonical inputs/checksums to an independently
		// solved source is already exact for that same document.
		if candidate.proof.checksum!=editor_checksum(&out.room) ||
		   (candidate.claim!=0 && candidate.claim!=editor_goal_checksum(&out.room,out.meta.rules)) {
			out.reason=.Invalid
			return
		}
	} else {
		if !include_replay { out.receipt=.Omitted; return }
		if !editor_transfer_verify_native(&out.room,&out.meta,&candidate) { out.receipt=.Unverified; return }
		out.receipt=.Portal if candidate.claim==0 else .Goal
	}
	out.proof=candidate.proof
	out.proof.goal_checksum=candidate.claim
	return
}
