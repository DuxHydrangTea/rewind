package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

ED_FILE_CAP :: 65536
Editor_Document :: struct {
	version: int,
	cells, devices: []int,
	spawn, exit, checkpoint, switch_cell, gate_cell: int,
	proof_version: int,
	checksum_high, checksum_low: u32,
	inputs: []int,
	author_notes:string,
	goal_echoes,goal_jumps,goal_ticks:int,
	goal_checksum_high,goal_checksum_low:u32,
	water_basins:[]int `json:"water_basins,omitempty"`,
	water_valves:[]int `json:"water_valves,omitempty"`,
	rhythm_groups:[]int `json:"rhythm_groups,omitempty"`,
	rhythm_parts:[]int `json:"rhythm_parts,omitempty"`,
	cable_rails:[]int `json:"cable_rails,omitempty"`,
	cable_links:[]int `json:"cable_links,omitempty"`,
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

editor_serialize :: proc(r:^Editor_Room,tape:[]u8,metadata:^Editor_Metadata=nil,goal_checksum:u64=0) -> []byte {
	if len(tape)>ED_PROOF_CAP { return nil }
	cells,devices:[ED_SIZE]int
	recording:=make([]int,len(tape))
	defer delete(recording)
	for v,i in r.cells { cells[i],devices[i]=int(v),int(r.device_tune[i]) }
	for v,i in tape { recording[i]=int(v) }
	checksum:=editor_checksum(r)
	m:=editor_default_metadata()
	if metadata!=nil { m=metadata^ }
	if !editor_room_rules_valid(m.rules) { return nil }
	claim:=goal_checksum if len(tape)>0 && goal_checksum==editor_goal_checksum(r,m.rules) else 0
	d:=Editor_Document{
		version=ED_DRY_VERSION,cells=cells[:],devices=devices[:],spawn=r.spawn,exit=r.exit,checkpoint=r.checkpoint,switch_cell=r.switch_cell,gate_cell=r.gate_cell,
		proof_version=ED_PROOF_VERSION,checksum_high=u32(checksum>>32),checksum_low=u32(checksum),
		inputs=recording,
		author_notes=editor_notes_text(&m.notes),
		goal_echoes=m.rules.max_echoes,goal_jumps=m.rules.max_jumps,goal_ticks=m.rules.max_ticks,
		goal_checksum_high=u32(claim>>32),goal_checksum_low=u32(claim),
	}
	basins:[ED_TIDE_LAYOUT_FIELDS]int
	valves:[ED_TIDE_VALVE_FIELDS]int
	if editor_tide_present(r) {
		for z,i in r.tide {
			v:=r.valves[i]
			if !editor_tide_box_valid(z) || !editor_tide_valve_valid(v) { return nil }
			basins[i*3],basins[i*3+1],basins[i*3+2]=int(z.first),int(z.last),int(z.tune)
			valves[i*2],valves[i*2+1]=int(v.cell),int(v.depth)
		}
		d.version,d.water_basins,d.water_valves=ED_TIDE_VERSION,basins[:],valves[:]
	}
	groups:[ED_BEAT_GROUP_FIELDS]int
	parts:[ED_BEAT_PART_FIELDS]int
	if editor_beat_present(r) {
		for g,i in r.beat_groups {
			if !editor_beat_group_ok(g) { return nil }
			groups[i*2],groups[i*2+1]=int(g.period),int(g.offset)
		}
		at:=0
		for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
			for part in editor_beat_parts(r,b) {
				if !editor_beat_part_ok(part,b) { return nil }
				parts[at],parts[at+1],parts[at+2]=int(part.cell),int(part.group),int(part.half)
				at+=3
			}
		}
		d.version,d.rhythm_groups,d.rhythm_parts=ED_RHYTHM_VERSION,groups[:],parts[:]
	}
	rails:[ED_CABLE_RAIL_FIELDS]int
	links:[ED_CABLE_LINK_FIELDS]int
	if editor_cable_present(r) {
		for rail,i in r.cable_rails {
			if !editor_cable_rail_shape(rail) { return nil }
			rails[i*5],rails[i*5+1],rails[i*5+2],rails[i*5+3],rails[i*5+4]=int(rail.start),int(rail.main),int(rail.alt),int(rail.group),int(rail.ticks)
		}
		for c,i in r.cable_switch {
			if !editor_cable_coord(c) || !editor_cable_coord(r.cable_echo[i]) { return nil }
			links[i*2],links[i*2+1]=int(c),int(r.cable_echo[i])
		}
		d.version,d.cable_rails,d.cable_links=ED_VERSION,rails[:],links[:]
	}
	output,err:=json.marshal(d)
	if err!=nil || len(output)>ED_FILE_CAP { delete(output); return nil }
	return output
}

editor_json_schema :: proc(bytes:[]byte) -> bool {
	if !json.is_valid(bytes,.JSON,true) { return false }
	value,err:=json.parse(bytes,.JSON,true)
	if err!=.None { return false }
	defer json.destroy_value(value)
	obj,object:=value.(json.Object)
	if !object { return false }
	for key,v in obj {
		switch key {
		case "cells","devices","inputs":
			if key=="inputs" {
				if _,empty:=v.(json.Null); empty { continue }
			}
			items,ok:=v.(json.Array)
			if !ok || len(items)>(ED_PROOF_CAP if key=="inputs" else ED_SIZE) { return false }
			for element in items {
				if _,integer:=element.(json.Integer); !integer { return false }
			}
		case "water_basins","water_valves":
			items,ok:=v.(json.Array)
			if !ok || len(items)!=(ED_TIDE_LAYOUT_FIELDS if key=="water_basins" else ED_TIDE_VALVE_FIELDS) { return false }
			for item in items {
				n,integer:=item.(json.Integer)
				if !integer || n<0 || n>255 { return false }
			}
		case "rhythm_groups","rhythm_parts":
			items,ok:=v.(json.Array)
			if !ok || len(items)!=(ED_BEAT_GROUP_FIELDS if key=="rhythm_groups" else ED_BEAT_PART_FIELDS) { return false }
			for item in items {
				n,integer:=item.(json.Integer)
				if !integer || n<0 || n>(1200 if key=="rhythm_groups" else 255) { return false }
			}
		case "cable_rails","cable_links":
			items,ok:=v.(json.Array)
			if !ok || len(items)!=(ED_CABLE_RAIL_FIELDS if key=="cable_rails" else ED_CABLE_LINK_FIELDS) { return false }
			for item in items {
				n,integer:=item.(json.Integer)
				if !integer || n<0 || n>ED_CABLE_MAX { return false }
			}
		case "author_notes":
			notes,ok:=v.(json.String)
			if !ok || len(notes)>ED_NOTE_CAP { return false }
		case "version","spawn","exit","checkpoint","switch_cell","gate_cell","proof_version","checksum_high","checksum_low",
		     "goal_echoes","goal_jumps","goal_ticks","goal_checksum_high","goal_checksum_low":
			n,integer:=v.(json.Integer)
			if !integer { return false }
			if (key=="checksum_high" || key=="checksum_low" || key=="goal_checksum_high" || key=="goal_checksum_low") && (n<0 || n>0xffff_ffff) { return false }
		case: return false
		}
	}
	for key in ([5]string{"version","cells","spawn","exit","checkpoint"}) {
		if key not_in obj { return false }
	}
	if obj["version"].(json.Integer)>=4 && "devices" not_in obj { return false }
	has_basins:="water_basins" in obj
	has_valves:="water_valves" in obj
	if has_basins!=has_valves || (has_basins && obj["version"].(json.Integer)<ED_TIDE_VERSION) { return false }
	has_groups:="rhythm_groups" in obj
	has_parts:="rhythm_parts" in obj
	if has_groups!=has_parts || (has_groups && obj["version"].(json.Integer)<ED_RHYTHM_VERSION) { return false }
	has_rails:="cable_rails" in obj
	has_links:="cable_links" in obj
	if has_rails!=has_links || (has_rails && obj["version"].(json.Integer)<ED_VERSION) { return false }
	if obj["version"].(json.Integer)>1 {
		if "switch_cell" not_in obj || "gate_cell" not_in obj { return false }
	} else {
		for key in ([2]string{"switch_cell","gate_cell"}) {
			if v,present:=obj[key]; present && v.(json.Integer)!=-1 { return false }
		}
	}
	return true
}

// Parsed candidate from an opened document. A claim or raw tape is never
// returned as an Editor_Proof to ordinary read callers until simulated.
Editor_Pending_Proof :: struct {proof:Editor_Proof,claim:u64,bad:bool}

editor_deserialize :: proc(bytes:[]byte,r:^Editor_Room,p:^Editor_Proof,strict:=false,metadata:^Editor_Metadata=nil,verify_replay:=true,pending:^Editor_Pending_Proof=nil,validate_geometry:=true,source_version:^int=nil) -> bool {
	if len(bytes)==0 || len(bytes)>ED_FILE_CAP || !editor_json_depth(bytes) { return false }
	if strict && !editor_json_schema(bytes) { return false }
	d:=Editor_Document{spawn=-1,exit=-1,checkpoint=-1,switch_cell=-1,gate_cell=-1,goal_echoes=-1,goal_jumps=-1,goal_ticks=-1}
	err:=json.unmarshal(bytes,&d,.JSON if strict else json.DEFAULT_SPECIFICATION)
	defer delete(d.cells)
	defer delete(d.devices)
	defer delete(d.inputs)
	defer delete(d.author_notes)
	defer delete(d.water_basins)
	defer delete(d.water_valves)
	defer delete(d.rhythm_groups)
	defer delete(d.rhythm_parts)
	defer delete(d.cable_rails)
	defer delete(d.cable_links)
	if err!=nil { return false }
	if source_version!=nil { source_version^=d.version }
	if d.version<1 || d.version>ED_VERSION || len(d.cells)!=ED_SIZE || len(d.inputs)>ED_PROOF_CAP { return false }
	if d.version==1 { d.switch_cell,d.gate_cell=-1,-1 }
	if d.version>=4 && len(d.devices)!=ED_SIZE { return false }
	if d.version<4 {
		if len(d.devices)!=0 && len(d.devices)!=ED_SIZE { return false }
		for v in d.devices { if v!=0 { return false } }
	}
	for n in ([5]int{d.spawn,d.exit,d.checkpoint,d.switch_cell,d.gate_cell}) {
		if n < -1 || n>=ED_SIZE { return false }
	}
	room:=Editor_Room{spawn=d.spawn,exit=d.exit,checkpoint=d.checkpoint,switch_cell=d.switch_cell,gate_cell=d.gate_cell}
	for v,i in d.cells {
		max_cell:=Editor_Cell.Belt if d.version>=4 else .Ferry_Left if d.version>=3 else .Ferry
		if v<0 || v>int(max_cell) { return false }
		room.cells[i]=Editor_Cell(v)
		if d.version>=4 {
			tune:=d.devices[i]
			if !editor_device_tune_valid(room.cells[i],tune) { return false }
			room.device_tune[i]=u8(tune)
		}
	}
	if len(d.water_basins)>0 || len(d.water_valves)>0 {
		if d.version<ED_TIDE_VERSION || len(d.water_basins)!=ED_TIDE_LAYOUT_FIELDS || len(d.water_valves)!=ED_TIDE_VALVE_FIELDS { return false }
		for n in d.water_basins { if n<0 || n>255 { return false } }
		for n in d.water_valves { if n<0 || n>255 { return false } }
		for i in 0..<ED_TIDE_CAP {
			z:=Editor_Tide_Box{u8(d.water_basins[i*3]),u8(d.water_basins[i*3+1]),u8(d.water_basins[i*3+2])}
			v:=Editor_Tide_Valve{u8(d.water_valves[i*2]),u8(d.water_valves[i*2+1])}
			if !editor_tide_box_valid(z) || !editor_tide_valve_valid(v) { return false }
			room.tide[i],room.valves[i]=z,v
		}
	}
	if len(d.rhythm_groups)>0 || len(d.rhythm_parts)>0 {
		if d.version<ED_RHYTHM_VERSION || len(d.rhythm_groups)!=ED_BEAT_GROUP_FIELDS || len(d.rhythm_parts)!=ED_BEAT_PART_FIELDS { return false }
		for n in d.rhythm_groups { if n<0 || n>1200 { return false } }
		for n in d.rhythm_parts { if n<0 || n>255 { return false } }
		for i in 0..<ED_BEAT_GROUPS {
			g:=Editor_Beat_Group{u16(d.rhythm_groups[i*2]),u16(d.rhythm_groups[i*2+1])}
			if !editor_beat_group_ok(g) { return false }
			room.beat_groups[i]=g
		}
		at:=0
		for b in ([3]Editor_Brush{.Shutter,.Phase,.Brake}) {
			for &p in editor_beat_parts(&room,b) {
				value:=Editor_Beat_Part{u8(d.rhythm_parts[at]),u8(d.rhythm_parts[at+1]),u8(d.rhythm_parts[at+2])}
				if !editor_beat_part_ok(value,b) { return false }
				p=value
				at+=3
			}
		}
	}
	if len(d.cable_rails)>0 || len(d.cable_links)>0 {
		if d.version!=ED_VERSION || len(d.cable_rails)!=ED_CABLE_RAIL_FIELDS || len(d.cable_links)!=ED_CABLE_LINK_FIELDS { return false }
		for i in 0..<ED_CABLE_RAILS {
			a:=d.cable_rails[i*5:i*5+5]
			for k in a[:4] { if k<0 || k>255 { return false } }
			if a[4]<0 || a[4]>ED_CABLE_MAX { return false }
			rail:=Editor_Cable_Rail{u8(a[0]),u8(a[1]),u8(a[2]),u8(a[3]),u16(a[4])}
			if !editor_cable_rail_shape(rail) { return false }
			room.cable_rails[i]=rail
		}
		for i in 0..<ED_CABLE_GROUPS {
			a,b:=d.cable_links[i*2],d.cable_links[i*2+1]
			if a<0 || a>ED_SIZE || b<0 || b>ED_SIZE { return false }
			room.cable_switch[i],room.cable_echo[i]=u8(a),u8(b)
		}
	}
	m:=editor_default_metadata()
	if !editor_notes_set(&m.notes,d.author_notes) { return false }
	m.rules=Challenge_Rules{max_echoes=d.goal_echoes,max_jumps=d.goal_jumps,max_ticks=d.goal_ticks}
	if !editor_room_rules_valid(m.rules) { return false }
	goal_claim:=(u64(d.goal_checksum_high)<<32)|u64(d.goal_checksum_low)
	if d.version<5 && (m.notes.len>0 || editor_has_challenge(m.rules) || goal_claim!=0) { return false }
	if strict && validate_geometry && editor_check(&room).problem!="" { return false }
	proof:Editor_Proof
	if verify_replay || pending!=nil {
		valid:=len(d.inputs)>0 && d.proof_version==ED_PROOF_VERSION
		if valid {
			proof.len=len(d.inputs)
			proof.checksum=(u64(d.checksum_high)<<32)|u64(d.checksum_low)
			for v,i in d.inputs {
				if v<0 || v>255 || !editor_valid_word(u8(v)) { valid=false; break }
				proof.tape[i]=u8(v)
			}
		}
		if pending!=nil {
			pending^={proof=proof,claim=goal_claim,bad=!valid && (len(d.inputs)>0 || goal_claim!=0)}
			proof={}
		} else {
			outcome:Challenge_Outcome
			if valid { valid=editor_replay(&room,proof.tape[:proof.len],proof.checksum,&m.rules,&outcome) }
			if strict && !valid && len(d.inputs)>0 { return false }
			if goal_claim!=0 {
				verified_goal:=valid && outcome.passed && goal_claim==editor_goal_checksum(&room,m.rules)
				if strict && !verified_goal { return false }
				if verified_goal { proof.goal_checksum=goal_claim }
			}
			if !valid { proof={} }
		}
	}
	r^=room
	p^=proof
	if metadata!=nil { metadata^=m }
	return true
}

editor_read_bytes :: proc(path:string) -> []byte {
	info,err:=os.lstat(path,context.allocator)
	if err!=nil { return nil }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<=0 || info.size>ED_FILE_CAP { return nil }
	f,open_err:=os.open(path)
	if open_err!=nil { return nil }
	defer os.close(f)
	buffer:=make([]byte,int(info.size))
	_,read_err:=os.read_full(f,buffer)
	if read_err!=nil { delete(buffer); return nil }
	return buffer
}
editor_read_file :: proc(path:string,r:^Editor_Room,p:^Editor_Proof,strict:=false,metadata:^Editor_Metadata=nil,verify_replay:=true,pending:^Editor_Pending_Proof=nil) -> bool {
	buffer:=editor_read_bytes(path)
	defer delete(buffer)
	return buffer!=nil && editor_deserialize(buffer,r,p,strict,metadata,verify_replay,pending)
}

editor_write_file :: proc(dir,path:string,r:^Editor_Room,tape:[]u8,create_only:=false,metadata:^Editor_Metadata=nil,goal_checksum:u64=0) -> bool {
	if dir=="" || path=="" { return false }
	if err:=os.mkdir_all(dir); err!=nil && err!=.Exist { return false }
	if info,err:=os.lstat(path,context.allocator); err==nil {
		os.file_info_delete(info,context.allocator)
		if create_only { return false }
		prior:Editor_Room
		prior_proof:Editor_Proof
		// Never replace a foreign, damaged or non-regular file.
		if !editor_read_file(path,&prior,&prior_proof,verify_replay=false) { return false }
	} else if err!=.Not_Exist { return false }
	data:=editor_serialize(r,tape,metadata,goal_checksum)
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
