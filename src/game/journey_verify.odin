package game

import "core:fmt"
import "core:bytes"
import "core:mem"

// The deterministic checks can be called by --verify without a window or disk.
verify_journey :: proc() {
	rows:[JOURNEY_COUNT]Journey_Row
	journey_catalog(&rows)
	assert(rows[0].target==(Journey_Target{.Campaign,1,true}))
	verify_journey_evidence()
	verify_journey_query(&rows)
	verify_journey_navigation(&rows)
	fmt.println("PASS Journey #1–8/#29: chapter corpus, correct evidence and lock guard, pin/last codec, Unicode filters, 1600 rows, scroll/focus and return")
}

verify_journey_evidence :: proc() {
	campaign:=Journey_Target{.Campaign,4,true}
	annex:=Journey_Target{.Annex,2,true}
	wind:=Journey_Target{.Wind,7,true}
	assert(journey_target(journey_index(campaign))==campaign && journey_target(journey_index(wind))==wind)
	assert(!journey_target_available(campaign,3) && journey_target_available(campaign,4))
	assert(journey_target_available(annex,1) && journey_target_available(wind,1))
	data:=Journey_Data{magic=JOURNEY_MAGIC}
	assert(journey_toggle_pin(&data,annex) && data.seen==0 && data.last==0)
	assert(journey_note(&data,wind,false) && data.cleared==0 && data.last==u32(journey_index(wind)+1))
	assert(!journey_note(&data,wind,false))
	assert(journey_note(&data,wind,true) && data.cleared==journey_bit(journey_index(wind)))
	data.check=journey_digest(&data)
	assert(journey_data_valid(&data))
	data.cleared|=journey_bit(journey_index(campaign))
	data.check=journey_digest(&data)
	assert(!journey_data_valid(&data)) // No clear without corresponding evidence.
	// Unlock count alone is not a verified completed track.
	r:=new(Run_Recorder)
	defer free(r)
	r.unlocked=5
	assert(!journey_campaign_proved(r,3))
	track:=&r.best[3][0]
	track^={magic=REC_MAGIC,ticks=1,stride=4,n=1,slot=9}
	track.checksum=rec_digest(track)
	assert(journey_campaign_proved(r,3))
	track.ticks=2 // checksum is now corrupt even though room is unlocked
	assert(!journey_campaign_proved(r,3))
}

verify_journey_query :: proc(rows:^[JOURNEY_COUNT]Journey_Row) {
	match:[JOURNEY_COUNT]int
	assert(journey_collect(rows^[:],match[:],.Wind,.All,"ĐỌC HƯỚNG GIÓ")==1)
	assert(journey_collect(rows^[:],match[:],.Wind,.All,"doC HuOnG gio")==1)
	assert(journey_collect(rows^[:],match[:],.Wind,.All,"Đo\u0323c Hu\u031bo\u031b\u0301ng Gio\u0301")==1)
	assert(journey_collect(rows^[:],match[:],.Annex,.All,"đọc hướng gió")==0)
	assert(journey_collect(rows^[:],match[:],.Wind,.Unplayed,"")==WIND_COUNT)
	idx:=journey_index({.Wind,1,true})
	rows[idx].status=.Visited
	assert(journey_collect(rows^[:],match[:],.All,.Seen,"doc")==1)
	assert(journey_collect(rows^[:],match[:],.All,.Completed,"doc")==0)
	rows[idx].status=.Cleared
	assert(journey_collect(rows^[:],match[:],.All,.Completed,"doc")==1)
	rows[idx].pinned=true
	assert(journey_collect(rows^[:],match[:],.All,.Pinned,"")==1)
}

verify_journey_navigation :: proc(rows:^[JOURNEY_COUNT]Journey_Row) {
	large:=make([]Journey_Row,1600)
	defer delete(large)
	ids:=make([]int,len(large))
	defer delete(ids)
	for &r,i in large {
		r=rows^[i%JOURNEY_COUNT]
		r.status=Journey_Status(i%3)
		r.pinned=i%2==0
	}
	n:=journey_collect(large,ids,.All,.Completed,"")
	assert(n==533)
	nav:=Journey_Nav{focus=-1}
	journey_nav_update(&nav,ids[:n],1000,JOURNEY_VISIBLE)
	assert(nav.focus==ids[n-1] && nav.scroll==n-JOURNEY_VISIBLE)
	bookmark:=nav
	// A modal close/open with the same filter preserves exact row and scroll.
	journey_nav_update(&nav,ids[:n],0,JOURNEY_VISIBLE)
	assert(nav==bookmark)
	journey_nav_update(&nav,ids[:n],-1000,JOURNEY_VISIBLE)
	assert(nav.focus==ids[0] && nav.scroll==0)
	journey_nav_update(&nav,ids[:0],0,JOURNEY_VISIBLE)
	assert(nav.focus==-1 && nav.scroll==0)
	g:=new(Game)
	defer free(g)
	g.mode=.Pause
	g.ticks=343
	g.scroll=199
	before:=new(Game)
	defer free(before)
	before^=g^
	v:=Journey_View{open=true,nav={focus=4,scroll=3}}
	assert(!journey_choose(g,&v,0).valid && v.open && v.nav.focus==4 && v.nav.scroll==3)
	assert(bytes.equal(mem.ptr_to_bytes(g),mem.ptr_to_bytes(before)))
}
