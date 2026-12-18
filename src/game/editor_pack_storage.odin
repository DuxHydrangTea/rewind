package game

import "core:fmt"
import "core:os"
import "core:strings"

ED_PACK_ROOMS :: 7
ED_PACK_FILE_CAP :: 192*1024
ED_PACK_SUFFIX :: ".rpk"
Editor_Pack_Proofs :: [ED_PACK_ROOMS]Editor_Proof
Editor_Pack_Check :: struct {
	run:Editor_Replay_Run,
	board:^Pack_Layout,
	proofs:^Editor_Pack_Proofs,
	index,omitted,verified:int,
	running,ok,strict,started:bool,
}

// Canonical duplicate IDs ignore changing the display label, but keep
// genuinely different goal rules on the same geometry as distinct rooms.
editor_pack_unique :: proc(l:^Pack_Layout) -> bool {
	if l.count<1 || l.count>ED_PACK_ROOMS || pack_format(l)==0 { return false }
	keys:[ED_PACK_ROOMS]Editor_Portable_Digest
	no_proof:Editor_Proof
	for &r,i in l.rooms[:l.count] {
		keys[i]=editor_portable_identity(&r.board,&r.meta,&no_proof).layout
		for j in 0..<i {
			if keys[j]==keys[i] && r.meta.rules==l.rooms[j].meta.rules { return false }
		}
	}
	return true
}

editor_pack_check_begin :: proc(c:^Editor_Pack_Check,l:^Pack_Layout,p:^Editor_Pack_Proofs,strict:bool) -> bool {
	if !pack_seal(l) || !editor_pack_unique(l) { return false }
	c.board,c.proofs,c.strict=l,p,strict
	c.running,c.ok,c.started=true,false,false
	c.index,c.omitted,c.verified=0,0,0
	return true
}
editor_pack_check_step :: proc(c:^Editor_Pack_Check) {
	if !c.running { return }
	for c.index<c.board.count {
		p:=&c.proofs[c.index]
		r:=&c.board.rooms[c.index]
		if p.len==0 {
			c.index+=1
			continue
		}
		rejected:=false
		if !c.started {
			c.started=editor_replay_begin(&c.run,&r.board,p.len,p.checksum,&r.meta.rules)
			rejected=!c.started
		}
		if c.started {
			editor_replay_slice(&c.run,p.tape[:p.len],ED_SLICE_INPUTS,ED_SLICE_TIME)
			if c.run.state==.Running { return }
			rejected=c.run.state!=.Passed || (p.goal_checksum!=0 &&
			  (!c.run.outcome.passed || editor_goal_checksum(&r.board,r.meta.rules)!=p.goal_checksum))
		}
		if rejected {
			if c.strict { c.running=false; return }
			p^={}
			c.omitted+=1
		} else { c.verified+=1 }
		c.index+=1
		c.started=false
		return // At most one room's work per UI frame.
	}
	c.running,c.ok=false,true
}

editor_pack_dir :: proc(root:string,share:bool) -> string {
	if root=="" { return "" }
	return fmt.aprintf("%s/%s",root,"workshop-pack-share" if share else "workshop-packs")
}
editor_pack_path :: proc(folder,name:string) -> string {
	if folder=="" || !editor_name_valid(name) { return "" }
	return fmt.aprintf("%s/%s%s",folder,name,ED_PACK_SUFFIX)
}
editor_pack_list :: proc(folder:string) -> (out:Editor_List) {
	if !editor_catalog_dir_ok(folder) { return }
	files,err:=os.read_directory_by_path(folder,ED_ROOMS_CAP*4,context.allocator)
	if err!=nil { return }
	defer os.file_info_slice_delete(files,context.allocator)
	for f in files {
		if f.type!=.Regular || !strings.has_suffix(f.name,ED_PACK_SUFFIX) || out.count>=ED_ROOMS_CAP { continue }
		name:=f.name[:len(f.name)-len(ED_PACK_SUFFIX)]
		if !editor_name_valid(name) { continue }
		i:=out.count
		for i>0 && name<editor_name_text(&out.names[i-1]) {
			out.names[i]=out.names[i-1]
			i-=1
		}
		editor_name_set(&out.names[i],name)
		out.count+=1
	}
	return
}
editor_pack_source :: proc(folder,name:string,r:^Pack_Room,p:^Editor_Proof) -> (ok,bad:bool) {
	if !editor_catalog_dir_ok(folder) { return false,false }
	path:=editor_named_path(folder,name)
	defer delete(path)
	if path=="" { return false,false }
	incoming:Editor_Pending_Proof
	if !editor_read_file(path,&r.board,p,true,&r.meta,false,&incoming) { return false,false }
	r.meta.notes={}
	if incoming.bad { return true,true }
	p^=incoming.proof
	p.goal_checksum=incoming.claim
	return true,false
}

editor_pack_put :: proc(bytes:[]u8,at:^int,v:u64,n:int) {
	for i in 0..<n { bytes[at^+i]=u8(v>>(u64(i)*8)) }
	at^+=n
}
editor_pack_take :: proc(bytes:[]u8,at:^int,n:int) -> (v:u64,ok:bool) {
	if at^<0 || at^>len(bytes) || n<0 || n>len(bytes)-at^ { return }
	for i in 0..<n { v|=u64(bytes[at^+i])<<(u64(i)*8) }
	at^+=n
	return v,true
}

// RPX1/RPX2 carry optional receipts over the corresponding RPK format.
// All claims are untrusted until editor_pack_check_step finishes.
editor_pack_export_bytes :: proc(l:^Pack_Layout,p:^Editor_Pack_Proofs) -> []byte {
	public:=l^
	for &r in public.rooms[:clamp(public.count,0,ED_PACK_ROOMS)] { r.meta.notes={} }
	if !editor_pack_unique(&public) { return nil }
	base,ok:=pack_encode(&public,context.allocator)
	if !ok { return nil }
	size,count:=8+len(base)+1+32,0
	for e in p[:public.count] {
		if e.len<0 || e.len>ED_PROOF_CAP { delete(base); return nil }
		if e.len>0 { size+=19+e.len; count+=1 }
	}
	if count==0 { if len(base)>ED_PACK_FILE_CAP { delete(base); return nil }; return base }
	defer delete(base)
	if size>ED_PACK_FILE_CAP { return nil }
	buf:=make([]u8,size)
	copy(buf[:4],transmute([]u8)string("RPX2" if pack_format(&public)==PACK_OPTICAL_VERSION else "RPX1"))
	at:=4
	editor_pack_put(buf,&at,u64(len(base)),4)
	copy(buf[at:],base)
	at+=len(base)
	editor_pack_put(buf,&at,u64(count),1)
	for &e,i in p[:public.count] {
		if e.len==0 { continue }
		editor_pack_put(buf,&at,u64(i),1)
		editor_pack_put(buf,&at,u64(e.len),2)
		editor_pack_put(buf,&at,e.checksum,8)
		editor_pack_put(buf,&at,e.goal_checksum,8)
		copy(buf[at:],e.tape[:e.len])
		at+=e.len
	}
	sum:=editor_digest(buf[:at])
	copy(buf[at:],sum[:])
	return buf
}

editor_pack_unpack :: proc(bytes:[]u8,l:^Pack_Layout,p:^Editor_Pack_Proofs) -> bool {
	if len(bytes)<4 || len(bytes)>ED_PACK_FILE_CAP { return false }
	p^={}
	magic:=string(bytes[:4])
	if magic!="RPX1" && magic!="RPX2" { return pack_decode(bytes,l) }
	exact_format:u8=PACK_OPTICAL_VERSION if magic=="RPX2" else PACK_VERSION
	if len(bytes)<41 { return false }
	body:=bytes[:len(bytes)-32]
	sum:=editor_digest(body)
	for b,i in sum { if b!=bytes[len(body)+i] { return false } }
	at:=4
	size,has_size:=editor_pack_take(body,&at,4)
	if !has_size || size<4 || size>=u64(len(body)-at) { return false }
	if !pack_decode(body[at:at+int(size)],l) || pack_format(l)!=exact_format { return false }
	at+=int(size)
	n,has_n:=editor_pack_take(body,&at,1)
	if !has_n || n==0 || n>u64(l.count) { return false }
	for _ in 0..<int(n) {
		slot,ok1:=editor_pack_take(body,&at,1)
		words,ok2:=editor_pack_take(body,&at,2)
		checksum,ok3:=editor_pack_take(body,&at,8)
		goal,ok4:=editor_pack_take(body,&at,8)
		if !ok1 || !ok2 || !ok3 || !ok4 || slot>=u64(l.count) || p[slot].len>0 || words==0 ||
		   words>ED_PROOF_CAP || words>u64(len(body)-at) { return false }
		receipt:=&p[slot]
		receipt.len,receipt.checksum,receipt.goal_checksum=int(words),checksum,goal
		for i in 0..<receipt.len {
			word:=body[at+i]
			if !editor_valid_word(word) { return false }
			receipt.tape[i]=word
		}
		at+=receipt.len
	}
	return at==len(body)
}
editor_pack_read :: proc(folder,name:string,l:^Pack_Layout,p:^Editor_Pack_Proofs) -> bool {
	if !editor_catalog_dir_ok(folder) { return false }
	path:=editor_pack_path(folder,name)
	defer delete(path)
	if path=="" { return false }
	info,err:=os.lstat(path,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<4 || info.size>ED_PACK_FILE_CAP { return false }
	f,read_err:=os.open(path,{.Read,.Non_Blocking})
	if read_err!=nil { return false }
	defer os.close(f)
	opened,stat:=os.fstat(f,context.allocator)
	if stat!=nil { return false }
	defer os.file_info_delete(opened,context.allocator)
	if opened.type!=.Regular || !os.same_file(info,opened) || opened.size!=info.size { return false }
	buffer:=make([]u8,int(opened.size))
	defer delete(buffer)
	n,read:=os.read_full(f,buffer)
	trail:[1]u8
	extra,_:=os.read(f,trail[:])
	return read==nil && n==len(buffer) && extra==0 && editor_pack_unpack(buffer,l,p)
}
editor_pack_save :: proc(folder,name:string,l:^Pack_Layout,p:^Editor_Pack_Proofs) -> bool {
	if !editor_catalog_dir_ok(folder) { return false }
	path:=editor_pack_path(folder,name)
	defer delete(path)
	if path=="" { return false }
	bytes:=editor_pack_export_bytes(l,p)
	if bytes==nil { return false }
	defer delete(bytes)
	if err:=os.mkdir_all(folder); err!=nil && err!=.Exist { return false }
	f,err:=os.create_temp_file(folder,"pack-*.tmp")
	if err!=nil { return false }
	tmp:=strings.clone(os.name(f))
	defer delete(tmp)
	defer os.remove(tmp)
	n,write_err:=os.write(f,bytes)
	close_err:=os.close(f)
	return write_err==nil && close_err==nil && n==len(bytes) && os.link(tmp,path)==nil
}

// Native pack launch uses the same decoder and conservative replay checks.
editor_pack_open_layout :: proc(bytes:[]u8,l:^Pack_Layout) -> bool {
	proofs:=new(Editor_Pack_Proofs)
	defer free(proofs)
	if !editor_pack_unpack(bytes,l,proofs) { return false }
	check:=new(Editor_Pack_Check)
	defer free(check)
	if !editor_pack_check_begin(check,l,proofs,true) { return false }
	for check.running { editor_pack_check_step(check) }
	return check.ok
}
