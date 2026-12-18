package main

import "core:hash"

CHALLENGE_FIRST :: 201
CHALLENGE_COUNT :: 3
CHALLENGE_WORKSHOP :: 299
CHALLENGE_LIMIT :: 144_000 // same maximum active inputs as a saved replay

Challenge_Rules :: struct {
	max_echoes,max_jumps,max_ticks:int, // -1 = unconstrained; zero is a cap
	no_beacon:bool,
}
CHALLENGE_OPEN :: Challenge_Rules{-1,-1,-1,false}

Challenge_Outcome :: struct {
	reached,passed,echo_ok,jump_ok,time_ok,beacon_ok:bool,
	echoes,jumps,ticks,beacons:int,
}
Challenge_State :: struct {
	id:int,
	rules:Challenge_Rules,
	jumps:int,
	layout:u64,
	outcome:Challenge_Outcome,
}
Challenge_Spec :: struct {
	id:int,
	title,title_vi:string,
	stage:int, // Campaign zero-based; Ga Gió one-based
	station:bool,
	rules:Challenge_Rules,
}

CHALLENGES :: [CHALLENGE_COUNT]Challenge_Spec{
	{201,"ONE ECHO / HIGH FERRY","MỘT BÓNG / PHÀ TRÊN",3,false,{1,-1,-1,false}},
	{202,"WIND SPRINT","NƯƠNG GIÓ VƯỢT TỐC",1,true,{-1,-1,520,false}},
	{203,"NO BEACON / CRACKED LEDGE","KHÔNG VỀ CỜ / BỤC NỨT",3,true,{-1,3,-1,true}},
}

challenge_info :: proc(id:int) -> Challenge_Spec {
	if id<CHALLENGE_FIRST || id>=CHALLENGE_FIRST+CHALLENGE_COUNT { return {} }
	specs:=CHALLENGES
	return specs[id-CHALLENGE_FIRST]
}

challenge_rules_valid :: proc(r:Challenge_Rules) -> bool {
	return r.max_echoes>=-1 && r.max_echoes<=CHALLENGE_LIMIT &&
	       r.max_jumps>=-1 && r.max_jumps<=CHALLENGE_LIMIT &&
	       r.max_ticks>=-1 && r.max_ticks<=CHALLENGE_LIMIT
}

challenge_hash_words :: proc(seed:u64,words:[]u32) -> u64 {
	h:=seed
	for v in words {
		raw:=[4]u8{u8(v),u8(v>>8),u8(v>>16),u8(v>>24)}
		h=hash.fnv64a(raw[:],h)
	}
	return h
}

challenge_rules_hash :: proc(r:Challenge_Rules) -> u64 {
	x:=[4]u32{u32(r.max_echoes),u32(r.max_jumps),u32(r.max_ticks),u32(r.no_beacon)}
	return challenge_hash_words(hash.fnv64a(transmute([]byte)string("rewind/rules/1")),x[:])
}

challenge_layout_hash :: proc(g:^Game) -> u64 {
	l:=&g.level
	v:=&g.devices.layout
	h:=challenge_hash_words(0xcbf29ce484222325,[]u32{
		u32(g.stage),u32(g.wind_id),u32(g.editor_room),u32(l.count),u32(l.high_ferry),u32(l.checkpoint),
		transmute(u32)l.width,transmute(u32)l.portal.x,transmute(u32)l.portal.y,
		u32(v.wind_count),u32(v.belt_count),u32(v.crumble_count),
	})
	for t in l.tiles[:l.count] {
		b:=t.box
		h=challenge_hash_words(h,[]u32{transmute(u32)b.x,transmute(u32)b.y,
			transmute(u32)b.width,transmute(u32)b.height,transmute(u32)t.base,
			transmute(u32)t.travel,transmute(u32)t.spikes,u32(t.flag)})
	}
	for b in ([2]Rect{l.editor_switch,l.editor_gate}) {
		h=challenge_hash_words(h,[]u32{transmute(u32)b.x,transmute(u32)b.y,
			transmute(u32)b.width,transmute(u32)b.height})
	}
	for w in v.winds[:v.wind_count] {
		b:=w.box
		h=challenge_hash_words(h,[]u32{transmute(u32)b.x,transmute(u32)b.y,
			transmute(u32)b.width,transmute(u32)b.height,u32(w.dir),u32(w.strong)})
	}
	for b in v.belts[:v.belt_count] { h=challenge_hash_words(h,[]u32{u32(b.tile),transmute(u32)b.speed,u32(b.carry)}) }
	for c in v.crumbles[:v.crumble_count] { h=challenge_hash_words(h,[]u32{u32(c.tile),u32(c.duration)}) }
	return h
}

challenge_attach :: proc(g:^Game,id:int,rules:Challenge_Rules) -> bool {
	if g.mode!=.Play || g.ticks!=0 || g.challenge.id!=0 || !challenge_rules_valid(rules) { return false }
	if id==CHALLENGE_WORKSHOP {
		if g.editor_room==0 { return false }
	} else {
		spec:=challenge_info(id)
		if spec.id==0 || spec.rules!=rules || g.editor_room!=0 || g.annex_id!=0 || g.remix_id!=0 { return false }
		if spec.station {
			if g.wind_id!=spec.stage { return false }
		} else if g.wind_id!=0 || g.stage!=spec.stage { return false }
	}
	g.practice=true
	g.challenge={id=id,rules=rules,layout=challenge_layout_hash(g)}
	return true
}

launch_challenge :: proc(g:^Game,id:int) -> bool {
	spec:=challenge_info(id)
	if spec.id==0 { return false }
	r:=g.rec
	g.rec=nil
	g.practice=true
	g.time=0
	if spec.station { launch_wind(g,spec.stage) }
	else { load_room(g,spec.stage) }
	ok:=challenge_attach(g,id,spec.rules)
	assert(ok)
	g.rec=r
	if r!=nil { record_reset(r,g) }
	return true
}

challenge_metric_ok :: proc(limit,value:int) -> bool { return limit<0 || value<=limit }

challenge_evaluate :: proc(g:^Game,reached:bool) -> Challenge_Outcome {
	r:=g.challenge.rules
	out:=Challenge_Outcome{reached=reached,echoes=g.serial,jumps=g.challenge.jumps,ticks=g.ticks,beacons=g.beacon_returns}
	out.echo_ok=challenge_metric_ok(r.max_echoes,out.echoes)
	out.jump_ok=challenge_metric_ok(r.max_jumps,out.jumps)
	out.time_ok=challenge_metric_ok(r.max_ticks,out.ticks)
	out.beacon_ok=!r.no_beacon || out.beacons==0
	out.passed=reached && out.echo_ok && out.jump_ok && out.time_ok && out.beacon_ok
	return out
}

challenge_outcome :: proc(g:^Game) -> Challenge_Outcome {
	if g.challenge.id==0 { return {} }
	if g.challenge.outcome.reached { return g.challenge.outcome }
	return challenge_evaluate(g,false)
}

challenge_seal :: proc(g:^Game) {
	if g.challenge.id!=0 { g.challenge.outcome=challenge_evaluate(g,true) }
}

challenge_terminal :: proc(g:^Game,id:int,sig:u64,expected:Challenge_Outcome) -> bool {
	// Call only after replaying the bounded tape with the layout selected at
	// launch. A true goal without all conditions is never a proof.
	if id==0 || g.challenge.id!=id || !g.challenge.outcome.reached ||
	   (g.mode!=.Review && g.mode!=.Won) || !expected.passed ||
	   challenge_rules_hash(g.challenge.rules)!=sig { return false }
	return g.challenge.outcome==expected && challenge_evaluate(g,true)==expected
}
