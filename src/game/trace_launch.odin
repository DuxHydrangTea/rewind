package game

launch_trace :: proc(g:^Game,id:int,record:=true) {
    r:=g.rec
    g.rec=nil
    g.time,g.practice=0,true
    load_room(g,0)
    g.trace_id=clamp(id,1,TRACE_ROOMS)
    g.trace_practice=!record
    assert(trace_room_load(g,g.trace_id))
    if record { g.rec=r }
    if g.rec!=nil { record_reset(g.rec,g) }
}
