package game

import "core:bytes"
import "core:fmt"

verify_pack_suite :: proc() {
	verify_pack_core()
	verify_sample_pack()
	verify_pack_recorder()
	verify_pack_visual()
}

pack_test_layout :: proc() -> (layout:Pack_Layout) {
	layout.count=2
	assert(pack_name_set(&layout.name,&layout.name_len,"Test rooms"))
	for &r,i in layout.rooms[:2] {
		assert(pack_name_set(&r.name,&r.name_len,"First" if i==0 else "Second"))
		r.board=editor_default()
		r.meta=editor_default_metadata()
		r.meta.rules.max_echoes=i
	}
	assert(pack_seal(&layout))
	return
}

verify_pack_core :: proc() {
	layout:=pack_test_layout()
	payload,ok:=pack_encode(&layout,context.allocator)
	assert(ok)
	defer delete(payload)
	reopened:Pack_Layout
	assert(pack_decode(payload,&reopened) && reopened.identity==layout.identity && reopened.rooms==layout.rooms)
	stable,valid:=pack_encode(&reopened,context.allocator)
	assert(valid && bytes.equal(stable,payload))
	defer delete(stable)

	reordered:=layout
	reordered.rooms[0],reordered.rooms[1]=reordered.rooms[1],reordered.rooms[0]
	assert(pack_seal(&reordered) && reordered.identity!=layout.identity)
	swapped,ok_swap:=pack_encode(&reordered)
	assert(ok_swap)
	defer delete(swapped)
	copy(swapped[8:40],payload[8:40]) // re-sign the envelope, not the ordered identity
	digest:=pack_envelope_digest(swapped)
	copy(swapped[40:72],digest[:])
	assert(!pack_decode(swapped,&reopened) && reopened.identity==layout.identity)
	rename:=layout
	assert(pack_name_set(&rename.name,&rename.name_len,"Renamed cover") && pack_seal(&rename))
	assert(rename.identity==layout.identity)
	retitled,retitle_ok:=pack_encode(&rename)
	assert(retitle_ok)
	defer delete(retitled)
	retitle_import:Pack_Layout
	assert(pack_decode(retitled,&retitle_import) && retitle_import.identity==layout.identity &&
	       pack_title(&retitle_import)=="Renamed cover")
	for i in ([6]int{4,5,8,40,PACK_HEADER, len(payload)-1}) {
		raw:=append_copy_pack(payload)
		raw[i]~=1
		assert(!pack_decode(raw,&reopened) && reopened.identity==layout.identity)
		delete(raw)
	}
	assert(!pack_decode(payload[:len(payload)-1],&reopened) &&
	       !pack_name_set(&reopened.name,&reopened.name_len,"bad\nlabel"))
	fmt.println("PASS L8 #1/#28: ordered identities, cover is independently sealed, invalid scopes/truncated or changed packages refused")

	s:=new(Pack_Session)
	defer free(s)
	g:=new(Game)
	defer free(g)
	s.layout=layout
	assert(pack_room_unlocked(s,0) && !pack_room_unlocked(s,1))
	assert(pack_launch_room(g,s,0,true))
	run_flat_pack(g)
	assert(g.pack==s && g.mode==.Review && !s.cleared[0] && g.rec==nil)
	advance_room(g)
	assert(g.mode==.Won && s.index==0 && !s.cleared[0])
	assert(pack_launch_room(g,s,0,false))
	g.finished_run=true // Neither an externally claimed flag nor a mode is a portal.
	g.mode=.Review
	advance_room(g)
	assert(s.index==0 && !s.cleared[0])
	assert(pack_launch_room(g,s,0,false))
	run_flat_pack(g)
	assert(g.mode==.Review && s.cleared[0] && s.last.reached && g.unlocked==0)
	assert(pack_launch_room(g,s,0,false) && s.cleared[0])
	run_flat_pack(g)
	advance_room(g)
	assert(g.mode==.Play && s.index==1 && s.cleared[0] && !s.cleared[1] && g.unlocked==0)
	run_flat_pack(g)
	advance_room(g)
	assert(g.mode==.Won && s.cleared[0] && s.cleared[1] && g.unlocked==0)
	fmt.println("PASS L8 #2–6: isolated pack, actual portal-only advances, restart preserves clears and practice remains read-only")
}

append_copy_pack :: proc(src:[]byte) -> []byte {
	out:=make([]byte,len(src))
	copy(out,src)
	return out
}

run_flat_pack :: proc(g:^Game) {
	for _ in 0..<800 {
		if g.mode!=.Play { break }
		step(g,{axis=1})
	}
	assert(g.mode==.Review && g.finished_run)
}
