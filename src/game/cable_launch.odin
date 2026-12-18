package game

launch_cable :: proc(g:^Game,id:int,record:=true) {
	r:=g.rec
	g.rec=nil
	g.time,g.practice=0,true
	load_room(g,0)
	g.cable_id=clamp(id,1,CABLE_ROOMS)
	g.cable_practice=!record
	assert(cable_room_load(g,g.cable_id))
	if record { g.rec=r }
	if g.rec!=nil { record_reset(g.rec,g) }
}
