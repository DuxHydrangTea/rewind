package main

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:os"
import "core:strings"
import rl "vendor:raylib"

RN_MAGIC :: u32(0x324E5752)
RN_COLS :: 32
RN_ROWS :: 9
RN_CAP :: u32(0x7fff_ffff)

Rec_Outcome :: struct {
	ticks, echoes, rewinds: u32,
	high: u8,
	splits_n, landings_n: u8,
	// Tile ID at the starting checkpoint for this split, plus actual duration.
	checkpoints, destinations: [MAX_TILES+1]u8,
	splits: [MAX_TILES+1]u32,
	landings: [MAX_BODIES]Rec_Point,
}

Rec_Journal :: struct {
	magic, slot: u32,
	last, best, low, high: Rec_Outcome,
	falls, returns: [RN_ROWS][RN_COLS]u16,
	digest: u32,
}

Rec_Debrief :: struct {
	levels: [ROOM_COUNT][3]Rec_Journal,
	report, baseline, previous, alternative: Rec_Outcome,
	seen: [MAX_BODIES]int,
	active, split_started, turn_notice: u32,
	current_checkpoint: int,
	awaiting_return, show, finished: bool,
	// Practice has a fresh in-memory aggregate and never modifies the archive.
	practice_falls, practice_returns: [RN_ROWS][RN_COLS]u16,
	export_label: string,
}

rn_digest :: proc(t:^Rec_Journal) -> u32 {
	return hash.fnv32a(mem.ptr_to_bytes(t)[:offset_of(Rec_Journal,digest)])
}

rn_outcome_ok :: proc(a:^Rec_Outcome) -> bool {
	if a.ticks>RN_CAP || a.high>1 || a.splits_n>len(a.splits) || a.landings_n>len(a.landings) { return false }
	sum:u64
	for i in 0..<a.splits_n {
		if a.checkpoints[i]>=MAX_TILES || a.destinations[i]>MAX_TILES || a.destinations[i]<=a.checkpoints[i] { return false }
		sum+=u64(a.splits[i])
	}
	return sum==u64(a.ticks)
}

rn_load :: proc(path:string, slot:int, t:^Rec_Journal) -> bool {
	info, err:=os.lstat(path,context.allocator)
	if err!=nil { return false }
	defer os.file_info_delete(info, context.allocator)
	if info.type!=.Regular || info.size!=size_of(Rec_Journal) { return false }
	f, e:=os.open(path,{.Read,.Non_Blocking})
	if e!=nil { return false }
	defer os.close(f)
	fi, f_err:=os.fstat(f,context.allocator)
	if f_err!=nil { return false }
	defer os.file_info_delete(fi,context.allocator)
	if fi.type!=.Regular || fi.size!=size_of(Rec_Journal) || !os.same_file(info,fi) { return false }
	buf:Rec_Journal
	_, read_err:=os.read_full(f,mem.ptr_to_bytes(&buf))
	if read_err!=nil || buf.magic!=RN_MAGIC || int(buf.slot)!=slot || rn_digest(&buf)!=buf.digest { return false }
	if !rn_outcome_ok(&buf.last) || !rn_outcome_ok(&buf.best) ||
	   !rn_outcome_ok(&buf.low) || !rn_outcome_ok(&buf.high) { return false }
	t^=buf
	return true
}

rn_save :: proc(r:^Run_Recorder) {
	if !r.persist || r.practice { return }
	dir:=rec_directory()
	defer delete(dir)
	if dir=="" { return }
	if e:=os.mkdir_all(dir); e!=nil && e!=.Exist { return }
	slot:=r.stage*3+r.mode
	path:=fmt.aprintf("%s/notes-v2-%d.bin",dir,slot)
	defer delete(path)
	if info,e:=os.lstat(path,context.allocator); e==nil {
		os.file_info_delete(info,context.allocator)
		old:Rec_Journal
		if !rn_load(path,slot,&old) { return }
	} else if e!=.Not_Exist { return }
	j:=&r.notes.levels[r.stage][r.mode]
	j.magic,j.slot=RN_MAGIC,u32(slot)
	j.digest=rn_digest(j)
	f,e:=os.create_temp_file(dir,"notes-*.tmp")
	if e!=nil { return }
	tmp:=strings.clone(os.name(f))
	defer delete(tmp)
	n,wr:=os.write(f,mem.ptr_to_bytes(j))
	close:=os.close(f)
	if wr!=nil || n!=size_of(Rec_Journal) || close!=nil || os.rename(tmp,path)!=nil { os.remove(tmp) }
}

rn_restore :: proc(r:^Run_Recorder, dir:string) {
	for s in 0..<ROOM_COUNT {
		for m in 0..<3 {
			slot:=s*3+m
			path:=fmt.aprintf("%s/notes-v2-%d.bin",dir,slot)
			defer delete(path)
			rn_load(path,slot,&r.notes.levels[s][m])
		}
	}
}

rn_reset :: proc(r:^Run_Recorder,g:^Game) {
	n:=&r.notes
	j:=&n.levels[r.stage][r.mode]
	n.report,n.baseline,n.previous,n.alternative={},j.best,j.last,{}
	n.seen,n.active,n.split_started,n.turn_notice={},0,0,0
	n.current_checkpoint=g.level.checkpoint
	n.awaiting_return,n.show,n.finished=false,false,false
	n.practice_falls,n.practice_returns={},{}
	n.export_label=""
}

rn_split :: proc(n:^Rec_Debrief, destination:int) {
	i:=int(n.report.splits_n)
	if i>=len(n.report.splits) { return }
	n.report.checkpoints[i],n.report.destinations[i]=u8(n.current_checkpoint),u8(destination)
	n.report.splits[i]=n.active-n.split_started
	n.split_started=n.active
	n.report.splits_n+=1
}

rn_mark :: proc(r:^Run_Recorder,g:^Game, returned:bool) {
	x:=clamp(int(g.hero.body.x*f32(RN_COLS)/max(g.level.width,1)),0,RN_COLS-1)
	y:=clamp(int(g.hero.body.y*f32(RN_ROWS)/H),0,RN_ROWS-1)
	j:=&r.notes.levels[r.stage][r.mode]
	p:=&j.returns[y][x] if returned else &j.falls[y][x]
	if r.practice { p=&r.notes.practice_returns[y][x] if returned else &r.notes.practice_falls[y][x] }
	if p^<max(u16) { p^+=1 }
}

rn_input :: proc(r:^Run_Recorder,g:^Game) {
	n:=&r.notes
	if n.current_checkpoint!=g.level.checkpoint {
		rn_split(n,g.level.checkpoint)
		n.current_checkpoint=g.level.checkpoint
		n.turn_notice=n.active
	}
	if n.awaiting_return {
		n.awaiting_return=false
		rn_mark(r,g,true)
		rn_save(r)
	}
	if n.active<RN_CAP { n.active+=1 }
}

rn_landing :: proc(r:^Run_Recorder,g:^Game) {
	id:=g.hero.ground-ECHO_BASE
	if id<0 || id>=g.count { return }
	box:=g.bodies[id]
	n:=&r.notes
	if box.number<=0 || n.report.landings_n>=MAX_BODIES { return }
	for v in n.seen[:n.report.landings_n] { if v==box.number { return } }
	n.seen[n.report.landings_n]=box.number
	n.report.landings[n.report.landings_n]={i16(box.box.x+PW/2),i16(box.box.y)}
	n.report.landings_n+=1
}

rn_finish :: proc(r:^Run_Recorder,g:^Game) {
	n:=&r.notes
	j:=&n.levels[r.stage][r.mode]
	n.finished=true
	n.report.ticks,n.report.echoes,n.report.rewinds=n.active,u32(g.serial),u32(g.rewinds)
	n.report.high=u8(g.route_high)
	rn_split(n,MAX_TILES)
	if r.stage==3 { n.alternative=j.low if g.route_high else j.high }
	if n.alternative.ticks==0 { n.alternative=n.previous }
	if r.practice || n.active==0 { return }
	j.last=n.report
	if j.best.ticks==0 || n.active<j.best.ticks { j.best=n.report }
	if r.stage==3 {
		target:=&j.high if g.route_high else &j.low
		if target.ticks==0 || n.active<target.ticks { target^=n.report }
	}
	rn_save(r)
}

rn_seconds :: proc(t:u32) -> f32 { return f32(t)*STEP }

rn_delta :: proc(last:^Rec_Outcome, from,to:u8) -> (f32,bool) {
	for i in 0..<last.splits_n {
		if last.checkpoints[i]==from && last.destinations[i]==to { return rn_seconds(last.splits[i]),true }
	}
	return 0,false
}

draw_record_clock :: proc(r:^Run_Recorder) {
	if r==nil { return }
	n:=&r.notes
	if n.active==0 { return }
	buf:[80]byte
	t:=fmt.bprintf(buf[:],"ACTIVE %.2f S",rn_seconds(n.active))
	block(31,75,186,32,alpha(INK,220))
	center_text(t,124,84,1.65,LIGHT)
	if n.report.splits_n>0 && n.active-n.turn_notice<300 {
		i:=n.report.splits_n-1
		line:=fmt.bprintf(buf[:],"SPLIT %.2f S",rn_seconds(n.report.splits[i]))
		block(31,109,186,26,alpha(INK,220))
		center_text(line,124,116,1.5,TEAL)
	}
}

rn_panel :: proc(x,y,w,h:f32, title:string) {
	rl.DrawRectangleRounded({x,y,w,h},0.06,3,rl.Color{19,35,54,255})
	label(title,x+18,y+15,2.1,TEAL)
}

rn_splits_draw :: proc(n:^Rec_Debrief) {
	rn_panel(49,123,581,255,"ACTIVE CONTROL / SPLITS")
	label("SECTIONS",67,170,1.7,LIGHT)
	label("THIS RUN",266,170,1.7,LIGHT)
	label("VS PRIOR BEST",450,170,1.7,LIGHT)
	buf:[80]byte
	for i in 0..<min(int(n.report.splits_n),5) {
		y:=199+f32(i*26)
		dest:=n.report.destinations[i]
		cap:="BEACON" if dest<MAX_TILES else "EXIT"
		label(fmt.bprintf(buf[:],"%d / %s",i+1,cap),67,y,1.7,LIGHT)
		t:=rn_seconds(n.report.splits[i])
		label(fmt.bprintf(buf[:],"%.2f S",t),266,y,1.7,LIGHT)
		if prev,ok:=rn_delta(&n.baseline,n.report.checkpoints[i],n.report.destinations[i]); ok {
			label(fmt.bprintf(buf[:],"%+.2f S",t-prev),450,y,1.7,TEAL if t<=prev else GOLD)
		} else { label("-",450,y,1.7,LIGHT) }
	}
	label("EXCLUDES REWIND / REVIEW / PAUSE",67,348,1.43,LIGHT)
}

rn_compare_draw :: proc(r:^Run_Recorder) {
	n:=&r.notes
	rn_panel(650,123,581,255,"ROUTE COMPARISON")
	buf:[160]byte
	rows:=[2]^Rec_Outcome{&n.report,&n.alternative}
	for row,i in rows {
		y:=177+f32(i*79)
		title:="THIS CLEAR" if i==0 else "PREVIOUS CLEAR"
		if i==1 && r.stage==3 && row.ticks>0 && row.high!=n.report.high {
			title="OTHER ROUTE / HIGH FERRY" if row.high==1 else "OTHER ROUTE / LOW GAP"
		}
		label(title,670,y,1.7,LIGHT)
		if row.ticks==0 {
			label("CLEAR AGAIN TO COMPARE",670,y+20,1.61,TEAL)
		} else {
			s:=fmt.bprintf(buf[:],"%.2f S / %d ECHOES / %d LANDINGS",rn_seconds(row.ticks),row.echoes,row.landings_n)
			label(s,670,y+20,1.6,TEAL if i==0 else GOLD)
		}
	}
	label("OBSERVED RUNS / NOT AN OPTIMAL ROUTE",670,348,1.43,LIGHT)
}

rn_map_markers :: proc(bounds:Rect, width:f32, a:^Rec_Outcome, color:rl.Color, ring:bool) {
	for p,i in a.landings[:a.landings_n] {
		x:=bounds.x+clamp(f32(p.x)/width,0,1)*bounds.width
		y:=bounds.y+clamp(f32(p.y)/H,0,1)*bounds.height
		if ring { rl.DrawRing({x,y},5,7,0,360,12,color) }
		else { rl.DrawCircle(i32(x),i32(y),4,color) }
		number(i+1,x+10,y-5,1,color)
	}
}

rn_heat_draw :: proc(r:^Run_Recorder) {
	n:=&r.notes
	j:=&n.levels[r.stage][r.mode]
	width:=max(r.level.width,1)
	m:=Rect{71,438,1137,147}
	rn_panel(49,392,1182,254,"LOCAL HEAT MAP / THIS ROOM")
	block(m.x,m.y,m.width,m.height,INK)
	sx,sy:=m.width/f32(RN_COLS),m.height/f32(RN_ROWS)
	falls,returns:=&j.falls,&j.returns
	if r.practice { falls,returns=&n.practice_falls,&n.practice_returns }
	total_f,total_r:=0,0
	for y in 0..<RN_ROWS {
		for x in 0..<RN_COLS {
			f,ret:=falls[y][x],returns[y][x]
			total_f+=int(f)
			total_r+=int(ret)
			px,py:=m.x+f32(x)*sx,m.y+f32(y)*sy
			if f>0 { block(px+1,py+1,sx-2,sy-2,alpha(HOT,64+f32(min(f,9))*18)) }
			if ret>0 { rl.DrawCircle(i32(px+sx*0.5),i32(py+sy*0.55),2+f32(min(ret,8))*0.65,TEAL) }
		}
	}
	for t in r.level.tiles[:r.level.count] {
		block(m.x+t.box.x*m.width/width,m.y+t.box.y*m.height/H,t.box.width*m.width/width,2,alpha(LIGHT,135))
	}
	rn_map_markers(m,width,&n.alternative,GOLD,true)
	rn_map_markers(m,width,&n.report,LIGHT,false)
	buf:[120]u8
	right:=fmt.bprintf(buf[:],"%d FALLS  /  %d RETURNS",total_f,total_r)
	label(right,895,406,1.55,LIGHT)
	label("RED CELL / FALL",71,610,1.6,HOT)
	label("TEAL DOT / RETURN",317,610,1.6,TEAL)
	label("WHITE / THIS LANDING",575,610,1.6,LIGHT)
	label("GOLD RING / OTHER LANDING",884,610,1.6,GOLD)
}

draw_run_notes :: proc(r:^Run_Recorder) {
	block(0,0,W,H,INK)
	title:="RUN NOTES"
	if r.practice { title="PRACTICE NOTES / NOT SAVED" }
	center_text(title,W/2,27,4,LIGHT)
	hint:="F5 / HIGHLIGHT       ENTER / NEXT       F6 / EXPORT OFFLINE REPLAY"
	if r.practice { hint="F5 / HIGHLIGHT       ENTER / NEXT" }
	center_text(hint,W/2,83,1.65,TEAL)
	rn_splits_draw(&r.notes)
	rn_compare_draw(r)
	rn_heat_draw(r)
	if r.notes.export_label!="" { center_text(r.notes.export_label,W/2,680,1.6,GOLD) }
}
