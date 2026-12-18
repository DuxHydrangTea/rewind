// Pack gameplay is a deliberate scope. It uses the Workshop collision
// interpreter without opening Workshop, touching its globals, or unlocking
// anything in the five-room campaign.
package game

import "core:unicode/utf8"

PACK_ROOMS :: 7
PACK_VERSION :: 1
PACK_OPTICAL_VERSION :: 2
PACK_NAME_CAP :: 64
Pack_Digest :: [32]u8
Pack_Room :: struct {
	name:[PACK_NAME_CAP]u8,
	name_len:int,
	board:Editor_Room,
	meta:Editor_Metadata,
}
Pack_Layout :: struct {
	rooms:[PACK_ROOMS]Pack_Room,
	count:int,
	name:[PACK_NAME_CAP]u8,
	name_len:int,
	identity:Pack_Digest,
}
Pack_Session :: struct {
	layout:Pack_Layout,
	cleared:[PACK_ROOMS]bool,
	results:[PACK_ROOMS]PK_Result,
	index:int,
	practice,bundled,district,echo_links,allow_saves,portal,scope_only:bool,
	last:Challenge_Outcome,
	notice:string,
}

pack_valid_name :: proc(text:string) -> bool {
	if len(text)==0 || len(text)>PACK_NAME_CAP || !utf8.valid_string(text) || text[0]==' ' || text[len(text)-1]==' ' { return false }
	for c in text {
		if c<32 || (c>=127 && c<=159) || (c>=0x200b && c<=0x200f) ||
		   (c>=0x2028 && c<=0x202e) || (c>=0x2060 && c<=0x206f) { return false }
	}
	return true
}
pack_name_set :: proc(dst:^[PACK_NAME_CAP]u8,n:^int,text:string) -> bool {
	if !pack_valid_name(text) { return false }
	temporary:[PACK_NAME_CAP]u8
	copy(temporary[:],transmute([]u8)text)
	dst^=temporary
	n^=len(text)
	return true
}
pack_title :: proc(l:^Pack_Layout) -> string { return string(l.name[:clamp(l.name_len,0,PACK_NAME_CAP)]) }
pack_room_name :: proc(r:^Pack_Room) -> string { return string(r.name[:clamp(r.name_len,0,PACK_NAME_CAP)]) }

pack_room_unlocked :: proc(s:^Pack_Session,i:int) -> bool {
	if s==nil || i<0 || i>=s.layout.count { return false }
	for prev in 0..<i { if !s.cleared[prev] { return false } }
	return true
}
pack_complete :: proc(s:^Pack_Session) -> bool {
	if s==nil || s.layout.count<1 || s.layout.count>PACK_ROOMS { return false }
	for clear in s.cleared[:s.layout.count] { if !clear { return false } }
	return true
}
pack_session_open :: proc(s:^Pack_Session,l:^Pack_Layout,bundled,allow_saves:bool) -> bool {
	sealed:=l^
	if !pack_seal(&sealed) || sealed.identity!=l.identity { return false }
	district:=lien_khu_recognize(&sealed)
	s^=Pack_Session{layout=sealed,index=-1,bundled=bundled,district=district,echo_links=echo_links_recognize(&sealed),allow_saves=allow_saves}
	if allow_saves { pk_progress_restore(s) }
	return true
}

custom_physics :: proc(g:^Game) -> bool { return g.editor_room>0 || g.pack!=nil }

pack_launch_room :: proc(g:^Game,s:^Pack_Session,i:int,practice:bool) -> bool {
	if !pack_room_unlocked(s,i) { return false }
	room:=&s.layout.rooms[i]
	if editor_check(&room.board).problem!="" { return false }
	r:=g.rec
	g.rec=nil
	g.practice=practice
	g.time=0
	load_room(g,0)
	if !editor_room_load(g,&room.board) { return false }
	g.pack=s
	s.index,s.practice,s.portal,s.last,s.notice=i,practice,false,{},""
	if !practice { g.rec=r }
	if g.rec!=nil { record_reset(g.rec,g) }
	return true
}

pack_outcome :: proc(g:^Game,reached:bool) -> Challenge_Outcome {
	s:=g.pack
	if s==nil || s.index<0 || s.index>=s.layout.count { return {} }
	r:=s.layout.rooms[s.index].meta.rules
	o:=Challenge_Outcome{reached=reached,echoes=g.serial,jumps=g.pack_jumps,ticks=g.ticks,beacons=g.beacon_returns}
	o.echo_ok=challenge_metric_ok(r.max_echoes,o.echoes)
	o.jump_ok=challenge_metric_ok(r.max_jumps,o.jumps)
	o.time_ok=challenge_metric_ok(r.max_ticks,o.ticks)
	o.beacon_ok=!r.no_beacon || o.beacons==0
	o.passed=reached && o.echo_ok && o.jump_ok && o.time_ok && o.beacon_ok
	return o
}

pack_portal :: proc(g:^Game) -> bool {
	s:=g.pack
	if s==nil || g.mode!=.Play || !pack_room_unlocked(s,s.index) { return false }
	pos:=g.level.portal
	b:=g.hero.body
	if !overlap(b,{pos.x-26,pos.y-40,52,90}) || hazard_kind(g,b)!=.None { return false }
	s.portal,s.last=true,pack_outcome(g,true)
	if !s.practice { s.cleared[s.index]=true }
	g.finished_run,g.mode=true,.Review
	if !s.practice && g.rec!=nil { record_finish(g.rec,g) }
	return true
}

pack_advance :: proc(g:^Game) {
	s:=g.pack
	if s==nil || g.mode!=.Review || !g.finished_run || !s.portal || !s.last.reached { return }
	g.finished_run=false
	s.portal=false
	if s.practice || s.index+1>=s.layout.count {
		g.mode=.Won
		return
	}
	if !pack_launch_room(g,s,s.index+1,false) { g.mode=.Won }
}
