package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

ED_FILE_CAP :: 65536
Editor_Document :: struct {
	version: int,
	cells: []int,
	spawn, exit, checkpoint, switch_cell, gate_cell: int,
	proof_version: int,
	checksum_high, checksum_low: u32,
	inputs: []int,
}

// The cap applies before parsing. Bound recursion too, including unknown keys.
editor_json_depth :: proc(bytes:[]byte) -> bool {
	depth:=0
	quoted, escaped:=false,false
	for c in bytes {
		if quoted {
			if escaped { escaped=false }
			else if c=='\\' { escaped=true }
			else if c=='"' { quoted=false }
		} else {
			if c=='"' { quoted=true }
			else if c=='[' || c=='{' { depth+=1 }
			else if c==']' || c=='}' { depth-=1 }
			if depth<0 || depth>4 { return false }
		}
	}
	return !quoted && depth==0
}

editor_serialize :: proc(r:^Editor_Room,tape:[]u8) -> []byte {
	if len(tape)>ED_PROOF_CAP { return nil }
	cells:[ED_SIZE]int
	recording:=make([]int,len(tape))
	defer delete(recording)
	for v,i in r.cells { cells[i]=int(v) }
	for v,i in tape { recording[i]=int(v) }
	checksum:=editor_checksum(r)
	d:=Editor_Document{
		version=ED_VERSION,cells=cells[:],spawn=r.spawn,exit=r.exit,checkpoint=r.checkpoint,switch_cell=r.switch_cell,gate_cell=r.gate_cell,
		proof_version=ED_PROOF_VERSION,checksum_high=u32(checksum>>32),checksum_low=u32(checksum),
		inputs=recording,
	}
	output,err:=json.marshal(d)
	if err!=nil || len(output)>ED_FILE_CAP { delete(output); return nil }
	return output
}

editor_deserialize :: proc(bytes:[]byte,r:^Editor_Room,p:^Editor_Proof) -> bool {
	if len(bytes)==0 || len(bytes)>ED_FILE_CAP || !editor_json_depth(bytes) { return false }
	d:=Editor_Document{spawn=-1,exit=-1,checkpoint=-1,switch_cell=-1,gate_cell=-1}
	err:=json.unmarshal(bytes,&d)
	defer delete(d.cells)
	defer delete(d.inputs)
	if err!=nil || (d.version!=1 && d.version!=ED_VERSION) || len(d.cells)!=ED_SIZE || len(d.inputs)>ED_PROOF_CAP { return false }
	if d.version==1 { d.switch_cell,d.gate_cell=-1,-1 }
	for n in ([5]int{d.spawn,d.exit,d.checkpoint,d.switch_cell,d.gate_cell}) {
		if n < -1 || n>=ED_SIZE { return false }
	}
	room:=Editor_Room{spawn=d.spawn,exit=d.exit,checkpoint=d.checkpoint,switch_cell=d.switch_cell,gate_cell=d.gate_cell}
	for v,i in d.cells {
		if v<0 || v>int(Editor_Cell.Ferry) { return false }
		room.cells[i]=Editor_Cell(v)
	}
	r^=room
	p^={}
	if d.proof_version==ED_PROOF_VERSION && len(d.inputs)>0 {
		// Proof may go stale after an engine change. Do not drop the room.
		proof:Editor_Proof
		proof.len=len(d.inputs)
		proof.checksum=(u64(d.checksum_high)<<32)|u64(d.checksum_low)
		for v,i in d.inputs {
			if v<0 || v>255 || !editor_valid_word(u8(v)) { return true }
			proof.tape[i]=u8(v)
		}
		if editor_replay(r,proof.tape[:proof.len],proof.checksum) { p^=proof }
	}
	return true
}

editor_read_file :: proc(path:string,r:^Editor_Room,p:^Editor_Proof) -> bool {
	info,err:=os.lstat(path,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<=0 || info.size>ED_FILE_CAP { return false }
	f,open_err:=os.open(path)
	if open_err!=nil { return false }
	defer os.close(f)
	buffer:[ED_FILE_CAP]byte
	_,read_err:=os.read_full(f,buffer[:int(info.size)])
	return read_err==nil && editor_deserialize(buffer[:int(info.size)],r,p)
}

editor_write_file :: proc(dir,path:string,r:^Editor_Room,tape:[]u8,create_only:=false) -> bool {
	if dir=="" || path=="" { return false }
	if err:=os.mkdir_all(dir); err!=nil && err!=.Exist { return false }
	if info,err:=os.lstat(path,context.allocator); err==nil {
		os.file_info_delete(info,context.allocator)
		if create_only { return false }
		prior:Editor_Room
		prior_proof:Editor_Proof
		// Never replace a foreign, damaged or non-regular file.
		if !editor_read_file(path,&prior,&prior_proof) { return false }
	} else if err!=.Not_Exist { return false }
	data:=editor_serialize(r,tape)
	if data==nil { return false }
	defer delete(data)
	f,open_err:=os.create_temp_file(dir,"workshop-v1-*.tmp")
	if open_err!=nil { return false }
	tmp:=strings.clone(os.name(f))
	defer delete(tmp)
	n,write_err:=os.write(f,data)
	close_err:=os.close(f)
	if write_err!=nil || n!=len(data) || close_err!=nil {
		os.remove(tmp)
		return false
	}
	if create_only {
		// Hard-linking the completed temp file has no-replace semantics.
		// A second game instance or external copy cannot clobber a room.
		err:=os.link(tmp,path)
		os.remove(tmp)
		return err==nil
	}
	if os.rename(tmp,path)!=nil { os.remove(tmp); return false }
	return true
}

editor_path :: proc(dir:string) -> string {
	if dir=="" { return "" }
	return fmt.aprintf("%s/workshop-v1.json",dir)
}
