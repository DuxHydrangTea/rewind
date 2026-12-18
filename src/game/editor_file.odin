package game

import workshop "../workshop"

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

ED_FILE_CAP :: workshop.ROOM_FILE_CAP
Editor_Document :: workshop.Wire_Room
editor_json_depth :: workshop.Bounded_JSON_Depth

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
		d.version,d.cable_rails,d.cable_links=ED_CABLE_VERSION,rails[:],links[:]
	}
	if r.mix { d.version,d.mix=ED_CABLE_VERSION,true }
	trace:[workshop.TRACE_WIRE_FIELDS]int
	if workshop.Has_Trace(r) {
		if r.mix { return nil }
		for channel,i in r.trace_channels {
			if !workshop.Valid_Trace_Channel(channel) { return nil }
			fields:=workshop.Trace_Fields(channel)
			copy(trace[i*workshop.TRACE_FIELDS:],fields[:])
		}
		d.version,d.trace_channels=ED_VERSION,trace[:]
	}
	output,err:=json.marshal(d)
	if err!=nil || len(output)>ED_FILE_CAP { delete(output); return nil }
	return output
}

editor_json_schema :: workshop.Validate_Wire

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
	defer delete(d.trace_channels)
	if err!=nil { return false }
	if source_version!=nil { source_version^=d.version }
	if d.version<1 || d.version>ED_VERSION || len(d.cells)!=ED_SIZE || len(d.inputs)>ED_PROOF_CAP { return false }
	mixed,present:=d.mix.(bool)
	if present && (!mixed || d.version!=ED_CABLE_VERSION) { return false }
	if d.version==1 { d.switch_cell,d.gate_cell=-1,-1 }
	if d.version>=4 && len(d.devices)!=ED_SIZE { return false }
	if d.version<4 {
		if len(d.devices)!=0 && len(d.devices)!=ED_SIZE { return false }
		for v in d.devices { if v!=0 { return false } }
	}
	for n in ([5]int{d.spawn,d.exit,d.checkpoint,d.switch_cell,d.gate_cell}) {
		if n < -1 || n>=ED_SIZE { return false }
	}
	room:=Editor_Room{spawn=d.spawn,exit=d.exit,checkpoint=d.checkpoint,switch_cell=d.switch_cell,gate_cell=d.gate_cell,mix=mixed}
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
		if d.version<ED_CABLE_VERSION || len(d.cable_rails)!=ED_CABLE_RAIL_FIELDS || len(d.cable_links)!=ED_CABLE_LINK_FIELDS { return false }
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
	if (len(d.trace_channels)>0)!=(d.version==ED_VERSION) { return false }
	if len(d.trace_channels)>0 {
		if len(d.trace_channels)!=workshop.TRACE_WIRE_FIELDS { return false }
		for &channel,i in room.trace_channels {
			c,ok:=workshop.Read_Trace_Fields(d.trace_channels[i*workshop.TRACE_FIELDS:(i+1)*workshop.TRACE_FIELDS])
			if !ok { return false }
			channel=c
		}
		if !workshop.Has_Trace(&room) { return false }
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
