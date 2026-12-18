package main

import "core:fmt"
import "core:time"

WEEKLY_COUNT :: 4
WEEKLY_NAMES :: [WEEKLY_COUNT]string{"THE LONG STEP","THE LOWER RETURN","GLASS TIDE","THE SWITCHBACK"}

week_variant :: proc(unix_seconds:i64) -> int {
	// Monday 00:00 UTC. No network or randomized data.
	week := (unix_seconds-4*86400)/604800
	if unix_seconds<4*86400 && (unix_seconds-4*86400)%604800!=0 { week-=1 }
	return int((week%WEEKLY_COUNT+WEEKLY_COUNT)%WEEKLY_COUNT)+1
}

weekly_now :: proc() -> int { return week_variant(time.time_to_unix(time.now())) }

load_weekly :: proc(g:^Game, variant:int) {
	g.rec=nil
	g.practice=true
	load_room(g,0)
	g.remix_id=clamp(variant,1,WEEKLY_COUNT)
	g.level=Level{high_ferry=-1}
	switch g.remix_id {
	case 1:
		build(&g.level, []Row{{0,570,480,90,0,1},{480,432,278,0,0,0},{873,413,445,0,0,0}})
	case 2:
		build(&g.level, []Row{{0,602,440,108,0,1},{440,463,262,0,0,0},
			{831,474,393,110,0,1},{1224,335,250,0,0,0},{1595,353,321,0,0,0}})
	case 3:
		build(&g.level, []Row{{0,578,279,0,0,1},{315,558,130,0,239,0},
			{739,545,412,114,0,1},{1151,410,268,0,0,0},{1560,410,320,0,0,0}})
	case 4:
		build(&g.level, []Row{{0,558,222,0,0,1},{340,520,427,112,0,1},
			{767,378,235,0,0,0},{1136,397,364,0,0,0}})
	}
	spawn(g)
}

weekly_name :: proc(g:^Game) -> string {
	names:=WEEKLY_NAMES
	return names[g.remix_id-1]
}

verify_weekly :: proc() {
	assert(week_variant(4*86400)==1 && week_variant(4*86400+604799)==1)
	assert(week_variant(4*86400+604800)==2 && week_variant(4*86400+WEEKLY_COUNT*604800)==1)
	assert(week_variant(4*86400-1)==WEEKLY_COUNT)
	for variant in 1..=WEEKLY_COUNT {
		g:Game
		load_weekly(&g,variant)
		start:=g.level
		for _ in 0..<11000 {
			if g.mode==.Won { break }
			replay_step(&g,navigator(&g))
			assert(g.mode!=.Over)
		}
		if g.mode!=.Won { fmt.println("Weekly stalled",variant,g.hero.body,g.hero.ground,g.serial) }
		assert(g.mode==.Won && g.count>=1 && g.rec==nil)
		load_weekly(&g,variant)
		assert(g.level==start)
	}
	fmt.println("PASS: UTC weekly selection and all 4 deterministic offline remixes")
}
