package game

import rp "../replay"

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"

RT_WIND_MAGIC :: rp.MAGIC_WIND
RT_WIND_COUNT :: 7
RT_WIND_REV :: u8(1)
RT_DEVICE_CAP :: 64
RT_Wind_Proof :: struct {
	n:int,
	events:[RT_DEVICE_CAP]Device_Event,
}

rt_station_hash :: proc(id:int) -> u64 {
	kind:=[2]u8{RT_WIND_REV,u8(id)}
	return hash.fnv64a(kind[:],replay_identity(.Wind))
}
rt_station_scope :: proc(t:^RT_Tape) -> int { return 100+int(t.wind_id) }
rt_scope_name :: proc(id:int) -> string { return fmt.tprintf("GA GIO %d / %s",100+id,wind_title(id)) }

rs_scope_dir :: proc(wind:int,practice:bool) -> string {
	if wind==0 { return rs_profile_dir(practice) }
	base:=rec_directory()
	defer delete(base)
	if base=="" { return "" }
	return fmt.aprintf("%s/ga-gio/room-%d",base,100+wind)
}
rec_station_scope :: proc(r:^Run_Recorder) -> bool { return r.wind_id>0 || r.water_id>0 || r.rhythm_id>0 || r.cable_id>0 || r.trace_id>0 }
rec_run_dir :: proc(r:^Run_Recorder) -> string {
	if r.trace_id>0 { return rs_trace_dir(r.trace_id) }
	if r.cable_id>0 { return rs_cable_dir(r.cable_id) }
	if r.rhythm_id>0 { return rs_rhythm_dir(r.rhythm_id) }
	if r.water_id>0 { return rs_tide_dir(r.water_id) }
	return rs_scope_dir(r.wind_id,r.practice)
}
rec_run_slot :: proc(r:^Run_Recorder) -> int {
	return r.mode if rec_station_scope(r) else r.stage*3+r.mode
}
rec_run_room :: proc(r:^Run_Recorder) -> int {
	return 600+r.trace_id if r.trace_id>0 else 500+r.cable_id if r.cable_id>0 else 400+r.rhythm_id if r.rhythm_id>0 else 300+r.water_id if r.water_id>0 else 100+r.wind_id if r.wind_id>0 else r.stage+1
}

rec_station_reset :: proc(r:^Run_Recorder,fresh:bool) {
	r.wind_proof,r.tide_proof,r.rhythm_proof,r.cable_proof,r.trace_proof={},{},{},{},{}
	if !rec_station_scope(r) || !fresh { return }
	mem.zero_item(&r.wind_best)
	mem.zero_item(&r.wind_notes)
	if !r.persist { return }
	dir:=rec_run_dir(r)
	defer delete(dir)
	if dir=="" { return }
	path:=fmt.aprintf("%s/record-v3-%d.bin",dir,r.mode)
	defer delete(path)
	_,notice:=rs_load(path,r.mode,.Track,mem.ptr_to_bytes(&r.wind_best))
	rs_note(r,notice)
	notes:=fmt.aprintf("%s/notes-v2-%d.bin",dir,r.mode)
	defer delete(notes)
	_,note:=rs_load(notes,r.mode,.Notes,mem.ptr_to_bytes(&r.wind_notes))
	rs_note(r,note)
}

rt_wind_events :: proc(g:^Game,w:^RT_Wind_Proof) {
	w.n=0
	if g.devices.event_seq<=0 { return }
	for seq in max(1,g.devices.event_seq-RT_DEVICE_CAP+1)..=g.devices.event_seq {
		if e,ok:=device_event(g,seq); ok {
			w.events[w.n]=e
			w.n+=1
		}
	}
}
rt_wind_finish_hash :: proc(g:^Game,seed:u64) -> u64 {
	buf:[32]byte
	rt_u32(buf[:],0,u32(g.wind_id))
	rt_u32(buf[:],4,u32(g.devices.event_seq))
	h:=hash.fnv64a(buf[:8],seed)
	w:RT_Wind_Proof
	rt_wind_events(g,&w)
	for e in w.events[:w.n] {
		rt_u32(buf[:],0,u32(e.kind))
		rt_u32(buf[:],4,u32(e.index))
		rt_u32(buf[:],8,u32(e.value))
		rt_u32(buf[:],12,u32(e.tick))
		h=hash.fnv64a(buf[:16],h)
	}
	return h
}
rec_station_archive :: proc(r:^Run_Recorder) {
	t:=&r.tape
	if !rec_station_scope(r) || !r.persist || !t.valid || !r.improved { return }
	if rec_best(r).ticks!=u32(t.active) { return }
	dir:=rec_run_dir(r)
	defer delete(dir)
	if dir=="" { return }
	archive:=pk_child(dir,"archive")
	defer delete(archive)
	if archive=="" { return }
	if err:=os.mkdir_all(archive,{.Read_User,.Write_User,.Execute_User}); err!=nil && err!=.Exist { return }
	path:=fmt.aprintf("%s/pb-m%d-%016x.rewind",archive,r.mode,t.version)
	defer delete(path)
	if info,e:=os.lstat(path,context.allocator); e==nil {
		os.file_info_delete(info,context.allocator)
		old:=new(RT_Tape)
		defer free(old)
		defer { delete(old.data) }
		if rt_load(path,old)!="" || old.wind_id!=t.wind_id || old.water_id!=t.water_id || old.rhythm_id!=t.rhythm_id || old.cable_id!=t.cable_id || old.trace_id!=t.trace_id || old.mode!=t.mode ||
			old.practice!=t.practice || old.version!=t.version || !rt_replay_verify(old) { return }
		if old.active<=t.active { return }
	} else if e!=.Not_Exist { return }
	h:=rt_header(t)
	if t.trace_id>0 { rs_replace(archive,path,h[:],t.trace_meta[:],t.data[:t.n]) }
	else if t.cable_id>0 { rs_replace(archive,path,h[:],t.cable_meta[:],t.data[:t.n]) }
	else if t.rhythm_id>0 { rs_replace(archive,path,h[:],t.rhythm_meta[:],t.data[:t.n]) }
	else { rs_replace(archive,path,h[:],t.data[:t.n]) }
}
rt_device_caption :: proc(e:Device_Event,buf:[]byte) -> string {
	if e.kind==.Collapse {
		return fmt.bprintf(buf,"%.2f S / COLLAPSE / DEVICE %02d",
			f32(e.tick)*STEP,e.index+1)
	}
	return fmt.bprintf(buf,"%.2f S / CARRIED ECHO %d / DEVICE %02d",
		f32(e.tick)*STEP,e.value,e.index+1)
}
rn_wind_panel :: proc(r:^Run_Recorder) {
	rn_panel(650,123,581,255,"GA GIO / DEVICE MILESTONES")
	w:=&r.wind_proof
	if w.n==0 { label("NO DEVICE MILESTONE IN THIS RUN",670,181,1.7,LIGHT) }
	buf:[100]byte
	for e,i in w.events[:min(w.n,6)] {
		label(rt_device_caption(e,buf[:]),670,175+f32(i*26),1.65,TEAL if e.kind==.Collapse else GOLD)
	}
	if w.n>6 { label("MORE MARKERS IN THE REPLAY TIMELINE",670,338,1.45,LIGHT) }
	else { label("DEVICE IDS ARE LOCAL TO THIS STATION LAYOUT",670,338,1.37,LIGHT) }
}
