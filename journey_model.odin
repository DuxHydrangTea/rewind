package main

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import "core:strings"

Journey_Chapter :: enum {All,Campaign,Annex,Wind}
Journey_Filter :: enum {All,Seen,Completed,Unplayed,Pinned}
Journey_Status :: enum {No_Log,Visited,Cleared}
Journey_Mechanic :: enum {Echo,Wind,Crumble,Belt,Ferry,Plate,Beam}
Journey_Target :: struct {chapter:Journey_Chapter,room:int,valid:bool}
Journey_Row :: struct {
	target:Journey_Target,
	title,title_vi,notes,notes_vi:string,
	tags:bit_set[Journey_Mechanic;u16],
	search:[192]byte,
	search_n:int,
	status:Journey_Status,
	pinned,locked:bool,
}

JOURNEY_COUNT :: ROOM_COUNT+annex_count+WIND_COUNT
#assert(JOURNEY_COUNT<64)
JOURNEY_ALL :: (u64(1)<<JOURNEY_COUNT)-1
JOURNEY_MAGIC :: u32(0x314A5752)
JOURNEY_FILE :: "journey-index-v1.bin"

Journey_Data :: struct {
	magic:u32,
	last:u32, // 0 means no actual visit has been recorded.
	seen,cleared,pins:u64,
	check:u32,
}
journey_data:Journey_Data={magic=JOURNEY_MAGIC}
journey_rows:[JOURNEY_COUNT]Journey_Row
journey_ready,journey_dirty,journey_disk_warning,journey_disk_scanned:bool
journey_proofs:u64
journey_known_unlock:int

journey_target :: proc(index:int) -> Journey_Target {
	if index>=0 && index<ROOM_COUNT { return {.Campaign,index+1,true} }
	a:=index-ROOM_COUNT
	if a>=0 && a<annex_count { return {.Annex,a+1,true} }
	w:=a-annex_count
	if w>=0 && w<WIND_COUNT { return {.Wind,w+1,true} }
	return {}
}

journey_index :: proc(t:Journey_Target) -> int {
	if !t.valid || t.room<1 { return -1 }
	switch t.chapter {
	case .Campaign: return t.room-1 if t.room<=ROOM_COUNT else -1
	case .Annex: return ROOM_COUNT+t.room-1 if t.room<=annex_count else -1
	case .Wind: return ROOM_COUNT+annex_count+t.room-1 if t.room<=WIND_COUNT else -1
	case .All: return -1
	}
	return -1
}

journey_bit :: proc(index:int) -> u64 {
	return u64(1)<<u64(index) if index>=0 && index<JOURNEY_COUNT else 0
}

journey_digest :: proc(d:^Journey_Data) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(d)[:offset_of(Journey_Data,check)])
}

journey_data_valid :: proc(d:^Journey_Data) -> bool {
	return d.magic==JOURNEY_MAGIC && ((d.seen|d.cleared|d.pins)&~JOURNEY_ALL)==0 &&
		(d.cleared&~d.seen)==0 && d.last<=JOURNEY_COUNT &&
		(d.last==0 || d.seen&journey_bit(int(d.last)-1)!=0) &&
		d.check==journey_digest(d)
}

journey_read_file :: proc(path:string) -> (Journey_Data,RS_Status) {
	d:Journey_Data
	stat:=rs_raw_read(path,mem.ptr_to_bytes(&d))
	if stat==.Good && !journey_data_valid(&d) { stat=.Damaged }
	return d,stat
}

journey_load_from :: proc(dir:string,out:^Journey_Data) -> bool {
	if dir=="" { return false }
	path:=fmt.aprintf("%s/%s",dir,JOURNEY_FILE)
	defer delete(path)
	d,stat:=journey_read_file(path)
	if stat!=.Good { return false }
	out^=d
	return true
}

// Only the journal file may change. Damaged as well as non-regular files
// are left untouched. rs_replace writes and syncs a unique temporary file.
journey_save_to :: proc(dir:string,d:Journey_Data) -> bool {
	if dir=="" { return false }
	if err:=os.mkdir_all(dir); err!=nil && err!=.Exist { return false }
	path:=fmt.aprintf("%s/%s",dir,JOURNEY_FILE)
	defer delete(path)
	_,stat:=journey_read_file(path)
	if stat!=.Absent && stat!=.Good { return false }
	data:=d
	data.magic=JOURNEY_MAGIC
	data.check=journey_digest(&data)
	return journey_data_valid(&data) && rs_replace(dir,path,mem.ptr_to_bytes(&data))
}

journey_commit :: proc() {
	dir:=rec_directory()
	defer delete(dir)
	journey_disk_warning=dir!="" && !journey_save_to(dir,journey_data)
	journey_dirty=true
}

journey_note :: proc(d:^Journey_Data,t:Journey_Target,clear:bool) -> bool {
	index:=journey_index(t)
	b:=journey_bit(index)
	if b==0 { return false }
	before:=d^
	d.last=u32(index+1)
	d.seen|=b
	if clear { d.cleared|=b }
	return d^!=before
}

journey_toggle_pin :: proc(d:^Journey_Data,t:Journey_Target) -> bool {
	b:=journey_bit(journey_index(t))
	if b==0 { return false }
	d.pins~=b
	return true
}

journey_memo_track :: proc(dir:string,slot:int,legacy:bool) -> bool {
	if dir=="" { return false }
	path:=fmt.aprintf("%s/record-v%d-%d.bin",dir,2 if legacy else 3,slot)
	defer delete(path)
	track:Rec_Track
	if legacy { return rec_load(path,slot,&track) }
	ok,_:=rs_load(path,slot,.Track,mem.ptr_to_bytes(&track))
	return ok
}

journey_campaign_proved :: proc(r:^Run_Recorder,i:int) -> bool {
	if r==nil || i<0 || i>=ROOM_COUNT { return false }
	for mode in 0..<3 {
		slot:=i*3+mode
		if (r.best[i][mode].ticks>0 && rs_valid(mem.ptr_to_bytes(&r.best[i][mode]),slot,.Track)) ||
		   (r.practice_best[i][mode].ticks>0 && rs_valid(mem.ptr_to_bytes(&r.practice_best[i][mode]),slot,.Track)) { return true }
	}
	return false
}

journey_disk_proofs :: proc() {
	dir:=rec_directory()
	defer delete(dir)
	if dir=="" { return }
	for i in 0..<ROOM_COUNT {
		for mode in 0..<3 {
			if journey_memo_track(dir,i*3+mode,true) { journey_proofs|=journey_bit(i); break }
		}
	}
	for id in 1..=WIND_COUNT {
		scope:=rs_scope_dir(id,true)
		for mode in 0..<3 {
			if journey_memo_track(scope,mode,false) {
				journey_proofs|=journey_bit(journey_index({.Wind,id,true})); break
			}
		}
		delete(scope)
	}
}

journey_init :: proc(r:^Run_Recorder) {
	if journey_ready { return }
	journey_ready=true
	dir:=rec_directory()
	defer delete(dir)
	_=journey_load_from(dir,&journey_data)
	journey_catalog(&journey_rows)
	journey_refresh(r)
}

journey_refresh :: proc(r:^Run_Recorder) {
	journey_known_unlock=clamp(r.unlocked,1,ROOM_COUNT) if r!=nil else 1
	for i in 0..<ROOM_COUNT {
		if journey_campaign_proved(r,i) { journey_proofs|=journey_bit(i) }
	}
	seen:=journey_data.seen|journey_proofs
	cleared:=journey_data.cleared|journey_proofs
	for &row,i in journey_rows {
		b:=journey_bit(i)
		row.status=.Cleared if cleared&b!=0 else (.Visited if seen&b!=0 else .No_Log)
		row.pinned=journey_data.pins&b!=0
		// Lack of journal/legacy evidence never grants access or claims a clear.
		row.locked=row.target.chapter==.Campaign && row.target.room>journey_known_unlock
	}
	journey_dirty=false
}

journey_current_room :: proc(g:^Game) -> Journey_Target {
	if g.wind_id>0 { return {.Wind,g.wind_id,true} }
	if g.annex_id>0 { return {.Annex,g.annex_id,true} }
	if g.stage>=0 && g.stage<ROOM_COUNT { return {.Campaign,g.stage+1,true} }
	return {}
}

// Called only by real interactive main. Demos, replays, Workshop, challenges,
// training, remixes and drills do not create visits or completion evidence.
journey_observe :: proc(g:^Game,r:^Run_Recorder,demo,training_active:bool) {
	if demo || training_active || g.editor_room>0 || g.remix_id>0 || g.checkpoint_drill { return }
	if g.ticks<=0 || (g.mode!=.Play && g.mode!=.Rewinding && g.mode!=.Review && g.mode!=.Won && g.mode!=.Over) { return }
	t:=journey_current_room(g)
	if journey_index(t)<0 { return }
	journey_init(r)
	clear:=(g.finished_run && g.mode==.Review) || g.mode==.Won
	if journey_note(&journey_data,t,clear) { journey_commit() }
}

journey_fold :: proc(input:string,out:[]byte) -> int {
	n:=0
	gap:=false
	for r in input {
		if r>=0x300 && r<=0x36f { continue } // canonical decomposed tone marks
		base,_,_:=ui_vi_parts(r)
		b:=base
		if b>='A' && b<='Z' { b=b+32 }
		if (b<'a' || b>'z') && (b<'0' || b>'9') { gap=n>0; continue }
		if gap {
			if n+1>=len(out) { break }
			out[n]=' '
			n+=1
			gap=false
		}
		if n>=len(out) { break }
		out[n]=b
		n+=1
	}
	return n
}

journey_set_search :: proc(row:^Journey_Row) {
	buf:[245]byte
	s:=fmt.bprintf(buf[:],"%s %s %s %s %d %s",row.title,row.title_vi,
		journey_chapter_en(row.target.chapter),journey_chapter_vi(row.target.chapter),row.target.room,row.notes)
	row.search_n=journey_fold(s,row.search[:])
}

journey_matches :: proc(r:^Journey_Row,chapter:Journey_Chapter,filter:Journey_Filter,folded:string) -> bool {
	if chapter!=.All && r.target.chapter!=chapter { return false }
	switch filter {
	case .All:
	case .Seen: if r.status==.No_Log { return false }
	case .Completed: if r.status!=.Cleared { return false }
	case .Unplayed: if r.status!=.No_Log { return false }
	case .Pinned: if !r.pinned { return false }
	}
	return folded=="" || strings.contains(string(r.search[:r.search_n]),folded)
}

journey_collect :: proc(rows:[]Journey_Row,dst:[]int,chapter:Journey_Chapter,filter:Journey_Filter,query:string) -> int {
	b:[128]byte
	n:=journey_fold(query,b[:])
	folded:=string(b[:n])
	count:=0
	for &row,i in rows {
		if !journey_matches(&row,chapter,filter,folded) { continue }
		if count>=len(dst) { break }
		dst[count]=i
		count+=1
	}
	return count
}
