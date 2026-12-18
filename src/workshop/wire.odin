package workshop

import "core:encoding/json"

ROOM_FILE_CAP :: 65536
Wire_Room :: struct {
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
	mix:union{bool} `json:"mix,omitempty"`,
	trace_channels:[]int `json:"trace_channels,omitempty"`,
}

// The cap applies before parsing. Bound recursion too, including unknown keys.
Bounded_JSON_Depth :: proc(bytes:[]byte) -> bool {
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

Validate_Wire :: proc(bytes:[]byte) -> bool {
	if len(bytes)==0 || len(bytes)>ROOM_FILE_CAP || !Bounded_JSON_Depth(bytes) { return false }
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
			if !ok || len(items)>(PROOF_CAP if key=="inputs" else CELL_COUNT) { return false }
			for element in items {
				if _,integer:=element.(json.Integer); !integer { return false }
			}
		case "water_basins","water_valves":
			items,ok:=v.(json.Array)
			if !ok || len(items)!=(TIDE_LAYOUT_FIELDS if key=="water_basins" else TIDE_VALVE_FIELDS) { return false }
			for item in items {
				n,integer:=item.(json.Integer)
				if !integer || n<0 || n>255 { return false }
			}
		case "rhythm_groups","rhythm_parts":
			items,ok:=v.(json.Array)
			if !ok || len(items)!=(BEAT_GROUP_FIELDS if key=="rhythm_groups" else BEAT_PART_FIELDS) { return false }
			for item in items {
				n,integer:=item.(json.Integer)
				if !integer || n<0 || n>(1200 if key=="rhythm_groups" else 255) { return false }
			}
		case "cable_rails","cable_links":
			items,ok:=v.(json.Array)
			if !ok || len(items)!=(CABLE_RAIL_FIELDS if key=="cable_rails" else CABLE_LINK_FIELDS) { return false }
			for item in items {
				n,integer:=item.(json.Integer)
				if !integer || n<0 || n>CABLE_MAX { return false }
			}
		case "trace_channels":
			items,ok:=v.(json.Array)
			if !ok || len(items)!=TRACE_WIRE_FIELDS { return false }
			any_authored:=false
			for i in 0..<TRACE_CHANNEL_CAP {
				fields:[TRACE_FIELDS]int
				for item,j in items[i*TRACE_FIELDS:(i+1)*TRACE_FIELDS] {
					n,integer:=item.(json.Integer)
					if !integer || n<0 || n>TRACE_GATE_MAX { return false }
					fields[j]=int(n)
				}
				channel,valid:=Read_Trace_Fields(fields[:])
				if !valid { return false }
				any_authored=any_authored || channel!=(Trace_Channel{})
			}
			if !any_authored { return false }
		case "mix":
			enabled,ok:=v.(json.Boolean)
			if !ok || !enabled { return false }
		case "author_notes":
			notes,ok:=v.(json.String)
			if !ok || len(notes)>NOTE_CAP { return false }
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
	ver:=obj["version"].(json.Integer)
	if "mix" in obj && ver!=CABLE_VERSION && ver!=ROOM_VERSION { return false }
	if ("trace_channels" in obj)!=(ver==ROOM_VERSION) { return false }
	has_basins:="water_basins" in obj
	has_valves:="water_valves" in obj
	if has_basins!=has_valves || (has_basins && obj["version"].(json.Integer)<TIDE_VERSION) { return false }
	has_groups:="rhythm_groups" in obj
	has_parts:="rhythm_parts" in obj
	if has_groups!=has_parts || (has_groups && obj["version"].(json.Integer)<RHYTHM_VERSION) { return false }
	has_rails:="cable_rails" in obj
	has_links:="cable_links" in obj
	if has_rails!=has_links || (has_rails && ver<CABLE_VERSION) { return false }
	if obj["version"].(json.Integer)>1 {
		if "switch_cell" not_in obj || "gate_cell" not_in obj { return false }
	} else {
		for key in ([2]string{"switch_cell","gate_cell"}) {
			if v,present:=obj[key]; present && v.(json.Integer)!=-1 { return false }
		}
	}
	return true
}

Layout_Checksum :: proc(r:^Room) -> u64 {
	// Canonical byte order, independent of alignment/padding and host endian.
	h:=u64(0xcbf29ce484222325)
	for n in ([6]int{GEOMETRY_VERSION,PROOF_VERSION,COLS,r.spawn,r.exit,r.checkpoint}) {
		v:=u64(n+1)
		for shift in 0..<4 {
			h=(h~((v>>u64(8*shift)) & 255))*0x100000001b3
		}
	}
	gale:=false
	for cell in r.cells {
		h=(h~u64(cell))*0x100000001b3
		gale=gale || cell>=.Wind
	}
	// V1-V3 receipts keep exactly their old geometry hash if no device exists.
	if gale {
		h=(h~u64(0x47))*0x100000001b3
		for tune in r.device_tune { h=(h~u64(tune))*0x100000001b3 }
	}
	if r.switch_cell!=-1 || r.gate_cell!=-1 {
		// Retain existing v1 hashes only when neither new marker is present.
		for n in ([2]int{r.switch_cell,r.gate_cell}) {
			v:=u64(n+1)
			for shift in 0..<4 { h=(h~((v>>u64(8*shift)) & 255))*0x100000001b3 }
		}
	}
	if Has_Tide(r) {
		h=(h~u64(0xA7))*0x100000001b3
		for z,i in r.tide {
			v:=r.valves[i]
			for n in ([5]u8{z.first,z.last,z.tune,v.cell,v.depth}) { h=(h~u64(n))*0x100000001b3 }
		}
	}
	if Has_Beat(r) {
		h=(h~u64(0xB9))*0x100000001b3
		for g in r.beat_groups {
			for n in ([2]u16{g.period,g.offset}) {
				for shift in ([2]u16{0,8}) { h=(h~u64(u8(n>>shift)))*0x100000001b3 }
			}
		}
		for b in ([3]Brush{.Shutter,.Phase,.Brake}) {
			for p in Beat_Parts(r,b) {
				for n in ([3]u8{p.cell,p.group,p.half}) { h=(h~u64(n))*0x100000001b3 }
			}
		}
	}
	if Has_Cable(r) {
		h=(h~u64(0xCD))*0x100000001b3
		for rail in r.cable_rails {
			for n in ([6]u8{rail.start,rail.main,rail.alt,rail.group,u8(rail.ticks),u8(rail.ticks>>8)}) {
				h=(h~u64(n))*0x100000001b3
			}
		}
		for c,i in r.cable_switch {
			h=(h~u64(c))*0x100000001b3
			h=(h~u64(r.cable_echo[i]))*0x100000001b3
		}
	}
	if r.mix { h=(h~u64(0xED))*0x100000001b3 }
	if Has_Trace(r) {
		h=(h~u64(0xE9))*0x100000001b3
		for ch in r.trace_channels {
			for v in Trace_Fields(ch) {
				h=(h~u64(u8(v)))*0x100000001b3
				h=(h~u64(u8(v>>8)))*0x100000001b3
			}
		}
	}
	return h
}

Valid_Input_Word :: proc(b:u8) -> bool { return b&3!=3 && b&0xc0==0 }

editor_verifying: bool
