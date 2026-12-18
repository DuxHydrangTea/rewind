package game

import "core:bytes"
import "core:crypto/sha2"
import "core:os"
import "core:strings"

PACK_HEADER :: 72
PACK_FILE_CAP :: 192*1024

pack_room_identity :: proc(r:^Pack_Room) -> (out:Pack_Digest) {
	none:Editor_Proof
	board:=editor_portable_identity(&r.board,&r.meta,&none).layout
	c:sha2.Context_256
	sha2.init_256(&c)
	editor_digest_text(&c,"Rewind Pack Room / v2 optical" if r.board.mix && editor_trace_present(&r.board) else "Rewind Pack Room / v1")
	sha2.update(&c,board[:])
	editor_digest_text(&c,pack_room_name(r))
	for n in ([4]int{r.meta.rules.max_echoes,r.meta.rules.max_jumps,r.meta.rules.max_ticks,int(r.meta.rules.no_beacon)}) {
		editor_digest_num(&c,n)
	}
	sha2.final(&c,out[:])
	return
}

// Distinct canonical wire domains. Old RPK1 cannot claim a Trace room;
// standalone V9 deliberately stays distinct from an opted-in RPK2.
pack_format :: proc(l:^Pack_Layout) -> u8 {
	if l==nil || l.count<1 || l.count>PACK_ROOMS { return 0 }
	ver:u8=PACK_VERSION
	for &room in l.rooms[:l.count] {
		if !editor_trace_present(&room.board) { continue }
		if !room.board.mix { return 0 }
		ver=PACK_OPTICAL_VERSION
	}
	return ver
}

pack_seal :: proc(l:^Pack_Layout) -> bool {
	ver:=pack_format(l)
	if ver==0 || l.name_len<1 || l.name_len>PACK_NAME_CAP ||
	   !pack_valid_name(pack_title(l)) { return false }
	c:sha2.Context_256
	sha2.init_256(&c)
	editor_digest_text(&c,"Rewind Ordered Room Pack")
	editor_digest_num(&c,int(ver))
	editor_digest_num(&c,l.count)
	for &r,i in l.rooms[:l.count] {
		if r.name_len<1 || r.name_len>PACK_NAME_CAP || !pack_valid_name(pack_room_name(&r)) ||
		   !editor_room_rules_valid(r.meta.rules) || editor_check(&r.board).problem!="" ||
		   r.meta.notes.len<0 || r.meta.notes.len>ED_NOTE_CAP { return false }
		copy_notes:Editor_Notes
		if !editor_notes_set(&copy_notes,editor_notes_text(&r.meta.notes)) { return false }
		for &prior in l.rooms[:i] { if pack_room_name(&prior)==pack_room_name(&r) { return false } }
		d:=pack_room_identity(&r)
		sha2.update(&c,d[:])
	}
	sha2.final(&c,l.identity[:])
	return true
}

pack_envelope_digest :: proc(data:[]byte) -> (d:Pack_Digest) {
	c:sha2.Context_256
	sha2.init_256(&c)
	editor_digest_text(&c,"Rewind Pack Envelope / v2 optical" if data[4]==PACK_OPTICAL_VERSION else "Rewind Pack Envelope / v1")
	sha2.update(&c,data[:40])
	sha2.update(&c,data[PACK_HEADER:])
	sha2.final(&c,d[:])
	return
}

pack_u32 :: proc(p:[]u8) -> u32 {
	return u32(p[0]) | u32(p[1])<<8 | u32(p[2])<<16 | u32(p[3])<<24
}
pack_put_u32 :: proc(p:[]u8,n:u32) {
	for i in 0..<4 { p[i]=u8(n>>(8*u32(i))) }
}

pack_encode :: proc(layout:^Pack_Layout,allocator:=context.allocator) -> ([]byte,bool) {
	l:=layout^
	if !pack_seal(&l) { return nil,false }
	total:=PACK_HEADER+l.name_len
	docs:[PACK_ROOMS][]byte
	defer for doc in docs { delete(doc) }
	for &r,i in l.rooms[:l.count] {
		docs[i]=editor_serialize(&r.board,nil,&r.meta)
		if len(docs[i])==0 || len(docs[i])>ED_FILE_CAP { return nil,false }
		total+=5+r.name_len+len(docs[i])
	}
	if total>PACK_FILE_CAP { return nil,false }
	data:=make([]u8,total,allocator)
	ver:=pack_format(&l)
	copy(data[:4],([]u8{'R','P','K','0'+ver}))
	data[4],data[5],data[6]=ver,u8(l.count),u8(l.name_len)
	copy(data[8:40],l.identity[:])
	copy(data[PACK_HEADER:PACK_HEADER+l.name_len],l.name[:l.name_len])
	at:=PACK_HEADER+l.name_len
	for &r,i in l.rooms[:l.count] {
		data[at]=u8(r.name_len)
		pack_put_u32(data[at+1:at+5],u32(len(docs[i])))
		at+=5
		copy(data[at:at+r.name_len],r.name[:r.name_len])
		at+=r.name_len
		copy(data[at:at+len(docs[i])],docs[i])
		at+=len(docs[i])
	}
	d:=pack_envelope_digest(data)
	copy(data[40:72],d[:])
	return data,true
}

pack_decode :: proc(data:[]byte,layout:^Pack_Layout) -> bool {
	if len(data)<=PACK_HEADER || len(data)>PACK_FILE_CAP || data[5]<1 || data[5]>PACK_ROOMS ||
	   data[6]<1 || data[6]>PACK_NAME_CAP || data[7]!=0 { return false }
	ver:=data[4]
	if !((ver==PACK_VERSION && string(data[:4])=="RPK1") ||
	     (ver==PACK_OPTICAL_VERSION && string(data[:4])=="RPK2")) { return false }
	d:=pack_envelope_digest(data)
	if !bytes.equal(data[40:72],d[:]) { return false }
	candidate:=Pack_Layout{count=int(data[5])}
	title_n:=int(data[6])
	if title_n>len(data)-PACK_HEADER ||
	   !pack_name_set(&candidate.name,&candidate.name_len,string(data[PACK_HEADER:PACK_HEADER+title_n])) { return false }
	at:=PACK_HEADER+title_n
	for &r in candidate.rooms[:candidate.count] {
		if len(data)-at<5 { return false }
		name_n,doc_n:=int(data[at]),int(pack_u32(data[at+1:at+5]))
		at+=5
		if name_n<1 || name_n>PACK_NAME_CAP || doc_n<1 || doc_n>ED_FILE_CAP ||
		   name_n+doc_n>len(data)-at ||
		   !pack_name_set(&r.name,&r.name_len,string(data[at:at+name_n])) { return false }
		at+=name_n
		// Module profiles share the same certified Workshop interpreter. A
		// base pack never carries executable behavior or unverifiable proof.
		doc:=data[at:at+doc_n]
		pending:Editor_Pending_Proof
		proof:Editor_Proof
		if !editor_deserialize(doc,&r.board,&proof,true,&r.meta,false,&pending) ||
		   pending.bad || pending.proof.len!=0 || pending.claim!=0 || proof.len!=0 { return false }
		// Reject duplicate JSON keys/noncanonical blocks, not just malformed
		// geometry after the parser would have dropped those fields.
		canonical:=editor_serialize(&r.board,nil,&r.meta)
		equal:=canonical!=nil && bytes.equal(canonical,doc)
		delete(canonical)
		if !equal { return false }
		at+=doc_n
	}
	if at!=len(data) || pack_format(&candidate)!=ver || !pack_seal(&candidate) || !bytes.equal(data[8:40],candidate.identity[:]) { return false }
	layout^=candidate
	return true
}

pack_read_file :: proc(path:string,layout:^Pack_Layout) -> bool {
	if len(path)==0 || len(path)>4096 || strings.contains(path,"\x00") { return false }
	info,err:=os.lstat(path,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<4 || info.size>PACK_FILE_CAP { return false }
	f,ferr:=os.open(path,{.Read,.Non_Blocking})
	if ferr!=nil { return false }
	defer os.close(f)
	fi,stat:=os.fstat(f,context.allocator)
	if stat!=nil { return false }
	defer os.file_info_delete(fi,context.allocator)
	if fi.type!=.Regular || !os.same_file(info,fi) || fi.size!=info.size { return false }
	data:=make([]u8,int(fi.size))
	defer delete(data)
	n,read_err:=os.read_full(f,data)
	tail:[1]u8
	extra,_:=os.read(f,tail[:])
	return read_err==nil && n==len(data) && extra==0 && editor_pack_open_layout(data,layout)
}

pack_write_new :: proc(path:string,data:[]byte) -> bool {
	if path=="" || len(path)>4096 || strings.contains(path,"\x00") || len(data)==0 || len(data)>PACK_FILE_CAP { return false }
	// Pack fixture/export only: stage bytes, then publish a brand new leaf.
	dir:="."
	if slash:=strings.last_index_byte(path,'/'); slash>=0 { dir=path[:max(1,slash)] }
	f,write_err:=os.create_temp_file(dir,"pack-stage-*.tmp")
	if write_err!=nil { return false }
	tmp:=strings.clone(os.name(f))
	defer delete(tmp)
	defer os.remove(tmp)
	n,re:=os.write(f,data)
	close_err:=os.close(f)
	return re==nil && n==len(data) && close_err==nil && os.link(tmp,path)==nil
}
