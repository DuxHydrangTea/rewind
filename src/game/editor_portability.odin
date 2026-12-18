package game

import "core:crypto/sha2"
import "core:fmt"
import "core:os"
import "core:strings"
import workshop "../workshop"

// Separate from V1–V5's historical gameplay checksum. Canonical two's
// complement little-endian integers, length-prefixed text, and full digests
// avoid raw struct padding, JSON key order and filename dependencies.
Editor_Portable_Digest :: [sha2.DIGEST_SIZE_256]u8
Editor_Portable_ID :: struct {layout,document:Editor_Portable_Digest}
Editor_Transfer_Proof :: enum u8 { None, Omitted, Portal, Goal, Unverified }
Editor_Transfer_Claim :: enum u8 {None, Portal, Goal, Malformed}
Editor_Transfer_Skip :: enum u8 {None, Missing, Unsupported, File_Type, Too_Large, Invalid}
Editor_Transfer_Action :: enum u8 { Copy, Duplicate, Rejected, Full }
ED_TRANSFER_CAP :: ED_ROOMS_CAP+1
Editor_Transfer_Options :: struct {
	names:[ED_ROOMS_CAP]Editor_Name,
	count:int,
	legacy,from_share,include_replay,drafts:bool,
}
Editor_Transfer_Entry :: struct {
	source,target:Editor_Name,
	action:Editor_Transfer_Action,
	receipt:Editor_Transfer_Proof,
	claim:Editor_Transfer_Claim,
	reason:Editor_Transfer_Skip,
	source_version,draft_version:int,
	identity:Editor_Portable_ID,
	raw:Editor_Portable_Digest,
	tags:Editor_Tags,
	legacy,same_layout,notes,renamed:bool,
}
Editor_Transfer_Plan :: struct {
	count:int,
	entries:[ED_TRANSFER_CAP]Editor_Transfer_Entry,
	token:Editor_Portable_Digest,
}

editor_digest_text :: proc(c:^sha2.Context_256,s:string) {
	editor_digest_num(c,len(s))
	sha2.update(c,transmute([]u8)s)
}
editor_digest_num :: proc(c:^sha2.Context_256,value:int) {
	b:[4]u8
	n:=u32(value)
	for i in 0..<len(b) { b[i]=u8(n>>(8*u32(i))) }
	sha2.update(c,b[:])
}
editor_digest :: proc(bytes:[]byte) -> (d:Editor_Portable_Digest) {
	c:sha2.Context_256
	sha2.init_256(&c)
	sha2.update(&c,bytes)
	sha2.final(&c,d[:])
	return
}
editor_portable_identity :: proc(r:^Editor_Room,m:^Editor_Metadata,p:^Editor_Proof) -> (out:Editor_Portable_ID) {
	c:sha2.Context_256
	sha2.init_256(&c)
	editor_digest_text(&c,"Rewind Workshop layout/v1")
	for n in ([7]int{ED_COLS,ED_ROWS,r.spawn,r.exit,r.checkpoint,r.switch_cell,r.gate_cell}) { editor_digest_num(&c,n) }
	for cell,i in r.cells {
		pair:=[2]u8{u8(cell),r.device_tune[i]}
		sha2.update(&c,pair[:])
	}
	if editor_tide_present(r) {
		editor_digest_text(&c,"Workshop water slots/v1")
		for z,i in r.tide {
			v:=r.valves[i]
			packed:=[5]u8{z.first,z.last,z.tune,v.cell,v.depth}
			sha2.update(&c,packed[:])
		}
	}
	if editor_beat_present(r) {
		editor_digest_text(&c,"Workshop rhythm slots/v1")
		for g in r.beat_groups {
			editor_digest_num(&c,int(g.period))
			editor_digest_num(&c,int(g.offset))
		}
		for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
			for p in editor_beat_parts(r,b) {
				packed:=[3]u8{p.cell,p.group,p.half}
				sha2.update(&c,packed[:])
			}
		}
	}
	if editor_cable_present(r) {
		editor_digest_text(&c,"Workshop cable rails/v1")
		for rail in r.cable_rails {
			packed:=[4]u8{rail.start,rail.main,rail.alt,rail.group}
			sha2.update(&c,packed[:])
			editor_digest_num(&c,int(rail.ticks))
		}
		for link,i in r.cable_switch {
			pair:=[2]u8{link,r.cable_echo[i]}
			sha2.update(&c,pair[:])
		}
	}
	if r.mix { editor_digest_text(&c,"Workshop mixed E arbitration/v1") }
	if workshop.Has_Trace(r) {
		editor_digest_text(&c,"Workshop trace channel slots/v1")
		for channel in r.trace_channels {
			for n in workshop.Trace_Fields(channel) { editor_digest_num(&c,n) }
		}
	}
	sha2.final(&c,out.layout[:])

	sha2.init_256(&c)
	editor_digest_text(&c,"Rewind Workshop document/v1")
	sha2.update(&c,out.layout[:])
	editor_digest_text(&c,editor_notes_text(&m.notes))
	for n in ([4]int{m.rules.max_echoes,m.rules.max_jumps,m.rules.max_ticks,int(m.rules.no_beacon)}) { editor_digest_num(&c,n) }
	n:=clamp(p.len,0,ED_PROOF_CAP)
	editor_digest_num(&c,0 if n==0 else 1 if p.goal_checksum==0 else 2)
	editor_digest_num(&c,n)
	sha2.update(&c,p.tape[:n])
	sha2.final(&c,out.document[:])
	return
}

// Source and target must be actual explicit profile roots, not symlinks or
// aliases. An empty profile is enough; only its Workshop directory is made.
editor_transfer_root :: proc(path:string) -> string {
	if len(path)==0 || len(path)>4096 || strings.contains(path,"\x00") || !os.is_absolute_path(path) { return "" }
	clean,err:=os.clean_path(path,context.allocator)
	if err!=nil || clean=="/" { delete(clean); return "" }
	info,stat:=os.lstat(clean,context.allocator)
	if stat!=nil { delete(clean); return "" }
	defer os.file_info_delete(info,context.allocator)
	real,resolve:=os.get_absolute_path(clean,context.allocator)
	defer delete(real)
	if info.type!=.Directory || resolve!=nil || real!=clean { delete(clean); return "" }
	return clean
}
editor_transfer_same_root :: proc(a,b:string) -> bool {
	if a==b { return true }
	left,err:=os.lstat(a,context.allocator)
	if err!=nil { return true }
	defer os.file_info_delete(left,context.allocator)
	right,stat:=os.lstat(b,context.allocator)
	if stat!=nil { return true }
	defer os.file_info_delete(right,context.allocator)
	return left.inode!=0 && left.inode==right.inode && left.device==right.device
}
editor_transfer_source_folder :: proc(src:string,share,drafts:bool) -> string {
	if drafts { return editor_draft_folder(src) }
	return editor_share_path(src) if share else editor_catalog_path(src)
}
editor_transfer_target_folder :: proc(dst:string,drafts:bool) -> string {
	return editor_draft_folder(dst) if drafts else editor_catalog_path(dst)
}
editor_transfer_source_file :: proc(src,folder:string,e:^Editor_Transfer_Entry) -> string {
	return editor_path(src) if e.legacy else editor_named_path(folder,editor_name_text(&e.source))
}

editor_transfer_suffix :: proc(original:string,attempt:int,out:^Editor_Name) {
	if attempt==1 { editor_name_set(out,original); return }
	suffix:=fmt.tprintf(" copy %d",attempt)
	editor_name_set(out,original[:min(len(original),ED_NAME_CAP-len(suffix))])
	n:=out.len
	copy(out.bytes[n:],transmute([]u8)suffix)
	out.len+=len(suffix)
}
editor_transfer_choose :: proc(folder,name:string,prior:[]Editor_Transfer_Entry,out:^Editor_Name) -> bool {
	for attempt in 1..=ED_TRANSFER_CAP+1 {
		n:Editor_Name
		editor_transfer_suffix(name,attempt,&n)
		label:=editor_name_text(&n)
		occupied:=false
		for &e in prior {
			if e.action==.Copy && editor_name_text(&e.target)==label { occupied=true; break }
		}
		if occupied { continue }
		path:=editor_named_path(folder,label)
		defer delete(path)
		info,err:=os.lstat(path,context.allocator)
		if err==nil { os.file_info_delete(info,context.allocator); continue }
		if err!=.Not_Exist { return false }
		out^=n
		return true
	}
	return false
}

editor_transfer_token :: proc(src,dst:string,o:^Editor_Transfer_Options,p:^Editor_Transfer_Plan) -> (d:Editor_Portable_Digest) {
	c:sha2.Context_256
	sha2.init_256(&c)
	editor_digest_text(&c,"Rewind Workshop transfer/plan-2")
	editor_digest_text(&c,src)
	editor_digest_text(&c,dst)
	for n in ([5]int{p.count,int(o.include_replay),int(o.legacy),int(o.from_share),int(o.drafts)}) { editor_digest_num(&c,n) }
	for &e in p.entries[:p.count] {
		editor_digest_text(&c,editor_name_text(&e.source))
		editor_digest_text(&c,editor_name_text(&e.target))
		sha2.update(&c,e.raw[:])
		sha2.update(&c,e.identity.document[:])
		for n in ([9]int{int(e.action),int(e.receipt),int(e.legacy),int(e.same_layout),int(e.renamed),int(e.claim),int(e.reason),e.source_version,e.draft_version}) { editor_digest_num(&c,n) }
	}
	sha2.final(&c,d[:])
	return
}

// No writes during planning. Explicit missing names get exact skip rows.
editor_transfer_prepare :: proc(source,target:string,o:^Editor_Transfer_Options,p:^Editor_Transfer_Plan) -> bool {
	p^={}
	src:=editor_transfer_root(source)
	dst:=editor_transfer_root(target)
	defer delete(src)
	defer delete(dst)
	if src=="" || dst=="" || editor_transfer_same_root(src,dst) || o.count<0 || o.count>ED_ROOMS_CAP || (o.legacy && o.from_share) ||
	   (o.drafts && (o.legacy || o.from_share || o.include_replay)) { return false }
	from:=editor_transfer_source_folder(src,o.from_share,o.drafts)
	to:=editor_transfer_target_folder(dst,o.drafts)
	defer delete(from)
	defer delete(to)
	if !editor_catalog_dir_ok(from) || !editor_catalog_dir_ok(to) { return false }
	if o.count==0 {
		sources:=editor_catalog_list(from)
		for i in 0..<sources.count { p.entries[i].source=sources.names[i] }
		p.count=sources.count
	} else {
		for i in 0..<o.count {
			name:=editor_name_text(&o.names[i])
			if !editor_name_valid(name) { return false }
			at:=p.count
			for j in 0..<p.count {
				existing:=editor_name_text(&p.entries[j].source)
				if existing==name { return false }
				if name<existing { at=min(at,j) }
			}
			for j:=p.count; j>at; j-=1 { p.entries[j]=p.entries[j-1] }
			p.entries[at].source=o.names[i]
			p.count+=1
		}
	}
	if o.legacy {
		p.entries[p.count].legacy=true
		editor_name_set(&p.entries[p.count].source,"Legacy room")
		p.count+=1
	}
	targets:=editor_catalog_list(to)
	known:[ED_ROOMS_CAP]Editor_Portable_ID
	valid:[ED_ROOMS_CAP]bool
	for i in 0..<targets.count {
		path:=editor_named_path(to,editor_name_text(&targets.names[i]))
		defer delete(path)
		entry:=editor_transfer_load(path,o.drafts,false,true)
		if entry.reason!=.None { continue }
		valid[i]=true
		known[i]=editor_portable_identity(&entry.room,&entry.meta,&entry.proof)
	}
	reserved:=targets.count
	for i in 0..<p.count {
		e:=&p.entries[i]
		path:=editor_transfer_source_file(src,from,e)
		defer delete(path)
		entry:=editor_transfer_load(path,o.drafts,o.include_replay,false)
		e.action,e.reason,e.raw=.Rejected,entry.reason,entry.raw
		e.source_version,e.draft_version=entry.source_version,entry.draft_version
		if entry.reason!=.None { continue }
		e.action,e.receipt,e.claim=.Copy,entry.receipt,entry.claim
		e.notes,e.tags=entry.meta.notes.len>0,editor_room_tags(&entry.room,entry.meta)
		e.identity=editor_portable_identity(&entry.room,&entry.meta,&entry.proof)
		for j in 0..<targets.count {
			if !valid[j] { continue }
			if known[j].layout==e.identity.layout { e.same_layout=true }
			if known[j].document==e.identity.document {
				e.action,e.target=.Duplicate,targets.names[j]
				break
			}
		}
		if e.action==.Duplicate { continue }
		for j in 0..<i {
			prior:=&p.entries[j]
			if prior.action!=.Copy { continue }
			if prior.identity.layout==e.identity.layout { e.same_layout=true }
			if prior.identity.document==e.identity.document {
				e.action,e.target=.Duplicate,prior.target
				break
			}
		}
		if e.action==.Duplicate { continue }
		if reserved>=ED_ROOMS_CAP || !editor_transfer_choose(to,editor_name_text(&e.source),p.entries[:i],&e.target) {
			e.action=.Full
			continue
		}
		e.renamed=editor_name_text(&e.source)!=editor_name_text(&e.target)
		reserved+=1
	}
	p.token=editor_transfer_token(src,dst,o,p)
	return true
}
