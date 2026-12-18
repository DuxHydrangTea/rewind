package game

import "core:fmt"
import "core:os"
import "core:strings"
import "core:unicode"

rc_csv_text :: proc(out:^strings.Builder,s:string) {
	strings.write_byte(out,'"')
	formula:=false
	// Quoting CSV by itself does not neutralize spreadsheet formulas.
	for cp in s {
		if cp=='\t' || cp=='\r' || cp=='\n' { formula=true; break }
		if unicode.is_space(cp) || cp==0xfeff { continue }
		formula=cp=='=' || cp=='+' || cp=='-' || cp=='@' ||
			cp=='＝' || cp=='＋' || cp=='－' || cp=='＠'
		break
	}
	if formula { strings.write_byte(out,'\'') }
	for c in transmute([]u8)s {
		if c=='"' { strings.write_byte(out,'"') }
		strings.write_byte(out,c)
	}
	strings.write_byte(out,'"')
}

rt_active_frame :: proc(t:^RT_Tape,active:int) -> (int,bool) {
	if t==nil || !t.valid || active<0 || active>t.active { return 0,false }
	if active==0 || !rt_has_reset(t) { return active,active<=t.n }
	n:=0
	for byte,i in t.data[:t.n] {
		if byte==RT_CUE_RESET { continue }
		n+=1
		if n==active { return i+1,true }
	}
	return 0,false
}

rt_frame_active :: proc(t:^RT_Tape,frame:int) -> int {
	if !rt_has_reset(t) { return frame }
	total:=0
	for c in t.data[:clamp(frame,0,t.n)] { if c!=RT_CUE_RESET { total+=1 } }
	return total
}

rc_split_end :: proc(a:^Rec_Outcome,i:int) -> (int,bool) {
	if i<0 || i>=int(a.splits_n) { return 0,false }
	result:u64
	for n in 0..=i { result+=u64(a.splits[n]) }
	if result>u64(a.ticks) { return 0,false }
	return int(result),true
}

rc_build_csv :: proc(r:^Run_Recorder,bookmarks:^RB_File,out:^strings.Builder) {
	strings.write_string(out,"room,profile,difficulty,segment,checkpoint_from,checkpoint_to,active_ticks,active_seconds,end_active_tick,echoes,rewinds,bookmark_labels\r\n")
	sum:=0
	buf:[200]byte
	profile:="dau-vong" if r.trace_id>0 else "ga-cap" if r.cable_id>0 else "dai-nhip" if r.rhythm_id>0 else "tram-thuy-trieu" if r.water_id>0 else "ga-gio" if r.wind_id>0 else "practice" if r.practice else "campaign"
	room:=rec_run_room(r)
	a:=&r.notes.report
	for i in 0..<a.splits_n {
		end:=sum+int(a.splits[i])
		row:=fmt.bprintf(buf[:],"%d,%s,%d,%d,%d,%d,%d,%.6f,%d,%d,%d,",
			room,profile,r.mode,i+1,a.checkpoints[i],a.destinations[i],
			a.splits[i],rn_seconds(a.splits[i]),end,a.echoes,a.rewinds)
		strings.write_string(out,row)
		names:strings.Builder
		strings.builder_init_none(&names)
		if bookmarks!=nil {
			for &m in bookmarks.marks[:bookmarks.n] {
				at:=rt_frame_active(&r.tape,int(m.frame))
				if at>end || at<sum || (i>0 && at==sum) { continue }
				if len(strings.to_string(names))>0 { strings.write_string(&names," | ") }
				strings.write_string(&names,rb_label(&m))
			}
		}
		rc_csv_text(out,strings.to_string(names))
		strings.builder_destroy(&names)
		strings.write_string(out,"\r\n")
		sum=end
	}
}

rc_export_csv :: proc(r:^Run_Recorder) -> string {
	if !r.notes.finished || r.notes.report.splits_n==0 { return "NO SPLITS AVAILABLE" }
	dir:=rec_run_dir(r)
	defer delete(dir)
	if dir=="" { return "CSV EXPORT DISABLED" }
	folder:=fmt.aprintf("%s/exports",dir)
	defer delete(folder)
	if e:=os.mkdir_all(folder,{.Read_User,.Write_User,.Execute_User}); e!=nil && e!=.Exist { return "CSV FOLDER NOT WRITABLE" }
	out:strings.Builder
	strings.builder_init_none(&out)
	defer strings.builder_destroy(&out)
	marks:RB_View
	if r.tape.valid { rb_load(&r.tape,&marks) }
	rc_build_csv(r,&marks.file,&out)
	bytes:=transmute([]u8)strings.to_string(out)
	for n in 1..=99 {
		room:=rec_run_room(r)
		path:=fmt.aprintf("%s/room-%d-splits-%02d.csv",folder,room,n)
		defer delete(path)
		f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
		if e==.Exist { continue }
		if e!=nil { return "CSV COULD NOT BE CREATED" }
		w,err:=os.write(f,bytes)
		closed:=os.close(f)
		if w!=len(bytes) || err!=nil || closed!=nil { os.remove(path); return "CSV EXPORT FAILED" }
		fmt.println("Split CSV saved:",path)
		return "CSV SAVED / SEE TERMINAL FOR PATH"
	}
	return "TOO MANY CSV EXPORTS FOR THIS ROOM"
}
