package game

TRACE_ROOMS :: 7
TRACE_CHANNELS :: 4
TRACE_LINKS :: 4
TRACE_GATES :: 4
TRACE_POSES :: 240
TRACE_EVENTS :: 64
TRACE_BASE :: RHYTHM_BASE+RHYTHM_SOLIDS

Trace_Link :: struct {box:Rect,channel:int}
Trace_Gate :: struct {box:Rect,channel,ticks:int,latch:bool}
Trace_Layout :: struct {
    zones,buttons,sensors:[TRACE_LINKS]Trace_Link,
    gates:[TRACE_GATES]Trace_Gate,
    zone_ticks:[TRACE_LINKS]int,
    zone_count,button_count,sensor_count,gate_count:int,
}
Trace_Pose :: struct {pos:Vec,face:i8}
Trace_Phase :: enum {Empty,Ready,Playing,Spent}
Trace_Track :: struct {
    state:Trace_Phase,
    samples:[TRACE_POSES]Trace_Pose,
    count,cursor:int,
    seen:u8,
}
Trace_Event_Kind :: enum {Capture,Activate,Sense,Gate_Open,Gate_Close,Expire,Busy}
Trace_Event :: struct {kind:Trace_Event_Kind,index,channel,value,tick:int}
Trace_State :: struct {
    layout:Trace_Layout,
    tracks:[TRACE_CHANNELS]Trace_Track,
    open,held,latched:[TRACE_GATES]bool,
    until:[TRACE_GATES]int,
    sensor_hits:[TRACE_LINKS]int,
    event_seq:int,
    digest:u64,
    events:[TRACE_EVENTS]Trace_Event,
}

trace_box :: proc(p:Trace_Pose) -> Rect { return {p.pos.x,p.pos.y,PW,PH} }
trace_from_player :: proc(p:Player) -> Trace_Pose { return {{p.body.x,p.body.y},i8(p.face)} }
trace_pose :: proc(g:^Game,channel:int) -> (Trace_Pose,bool) {
    if channel<0 || channel>=TRACE_CHANNELS { return {},false }
    t:=&g.trace.tracks[channel]
    if t.state!=.Playing || t.cursor<0 || t.cursor>=t.count { return {},false }
    return t.samples[t.cursor],true
}

trace_area_ok :: proc(level:^Level,b:Rect) -> bool {
    return b.x>=0 && b.y>=0 && b.width>0 && b.height>0 && b.x+b.width<=level.width && b.y+b.height<=H
}

trace_layout_ok :: proc(level:^Level,l:^Trace_Layout) -> bool {
    if l.zone_count<0 || l.zone_count>TRACE_LINKS || l.button_count<0 || l.button_count>TRACE_LINKS ||
       l.sensor_count<0 || l.sensor_count>TRACE_LINKS || l.gate_count<0 || l.gate_count>TRACE_GATES { return false }
    zones,buttons,sensors,gates:[TRACE_CHANNELS]bool
    for z,i in l.zones[:l.zone_count] {
        d:=l.zone_ticks[i]
        if z.channel<0 || z.channel>=TRACE_CHANNELS || zones[z.channel] ||
           !trace_area_ok(level,z.box) || (d!=0 && (d<24 || d>TRACE_POSES)) { return false }
        for other in l.zones[:i] { if overlap(z.box,other.box) { return false } }
        zones[z.channel]=true
    }
    for b in l.buttons[:l.button_count] {
        if b.channel<0 || b.channel>=TRACE_CHANNELS || buttons[b.channel] || !trace_area_ok(level,b.box) { return false }
        buttons[b.channel]=true
    }
    for s in l.sensors[:l.sensor_count] {
        if s.channel<0 || s.channel>=TRACE_CHANNELS || !trace_area_ok(level,s.box) { return false }
        sensors[s.channel]=true
    }
    for b,i in l.gates[:l.gate_count] {
        if b.channel<0 || b.channel>=TRACE_CHANNELS || !trace_area_ok(level,b.box) { return false }
        if (b.latch && b.ticks!=0) || (!b.latch && (b.ticks<1 || b.ticks>480)) { return false }
        for p in l.gates[:i] { if overlap(p.box,b.box) { return false } }
        gates[b.channel]=true
    }
    return zones==buttons && zones==sensors && zones==gates
}

trace_init :: proc(g:^Game,layout:Trace_Layout) {
    l:=layout
    assert(trace_layout_ok(&g.level,&l))
    g.trace={layout=l}
}

trace_word :: proc(seed:u64,value:u32) -> u64 {
    h:=seed
    for shift in 0..<4 { h=(h~u64(u8(value>>u32(shift*8))))*1099511628211 }
    return h
}
trace_rect_hash :: proc(seed:u64,b:Rect) -> u64 {
    h:=trace_word(seed,transmute(u32)b.x)
    h=trace_word(h,transmute(u32)b.y)
    h=trace_word(h,transmute(u32)b.width)
    return trace_word(h,transmute(u32)b.height)
}
trace_layout_hash :: proc(l:^Trace_Layout) -> u64 {
    h:=u64(0xcbf29ce484222325)
    sizes:=[4]int{l.zone_count,l.button_count,l.sensor_count,l.gate_count}
    for n in sizes { h=trace_word(h,u32(n)) }
    for links in ([3][]Trace_Link{l.zones[:l.zone_count],l.buttons[:l.button_count],l.sensors[:l.sensor_count]}) {
        for q in links { h=trace_word(trace_rect_hash(h,q.box),u32(q.channel)) }
    }
    for i in 0..<l.zone_count { h=trace_word(h,u32(l.zone_ticks[i])) }
    for g in l.gates[:l.gate_count] {
        h=trace_word(trace_rect_hash(h,g.box),u32(g.channel))
        h=trace_word(h,u32(g.ticks))
        h=trace_word(h,u32(g.latch))
    }
    return h
}
trace_code_hash :: proc(seed:u64) -> u64 {
    raw:=engine_source_fingerprint(#load("trace_launch.odin"),engine_source_fingerprint(#load("trace.odin"),seed))
    if seed==TRACE_LEGACY_IDENTITY[.Campaign][1] && raw==R17_STANDALONE_TRACE_IDENTITY[0] {
        return R17_STANDALONE_TRACE_IDENTITY[1]
    }
    return raw
}

trace_mark :: proc(g:^Game,k:Trace_Event_Kind,i,ch,v:int) {
    s:=&g.trace
    h:=s.digest if s.event_seq>0 else 0xcbf29ce484222325
    fields:=[5]int{int(k),i,ch,v,g.ticks}
    for n in fields { h=trace_word(h,u32(n)) }
    s.digest=h
    s.events[s.event_seq%TRACE_EVENTS]={k,i,ch,v,g.ticks}
    s.event_seq+=1
    pk_optical_emit(g,k,i,ch,v)
}

trace_event :: proc(g:^Game,seq:int) -> (Trace_Event,bool) {
    s:=&g.trace
    if seq<1 || seq>s.event_seq || s.event_seq-seq>=TRACE_EVENTS { return {},false }
    return s.events[(seq-1)%TRACE_EVENTS],true
}

// Exact pre-step positions, ordered oldest to newest, plus the actual fatal
// body as the final sample. This does not consume or alter rewind history.
trace_capture :: proc(g:^Game) {
    s:=&g.trace
    for z,i in s.layout.zones[:s.layout.zone_count] {
        if !overlap(z.box,g.hero.body) { continue }
        t:=&s.tracks[z.channel]
        if t.state==.Playing {
            trace_mark(g,.Busy,z.channel,z.channel,t.count)
            return
        }
        cap_n:=s.layout.zone_ticks[i]
        if cap_n==0 { cap_n=TRACE_POSES }
        n:=min(g.history_count,cap_n-1)
        t^={state=.Ready,count=n+1}
        for j in 0..<n { t.samples[j]=trace_from_player(past_frame(g,n-1-j).player) }
        t.samples[n]=trace_from_player(g.hero)
        trace_mark(g,.Capture,z.channel,z.channel,t.count)
        return
    }
}

trace_button_near :: proc(g:^Game,b:Rect,ready_only:=false) -> int {
    x,y:=b.x+b.width/2,b.y+b.height/2
    near:=-1
    best:=f32(48*48+1)
    for a,i in g.trace.layout.buttons[:g.trace.layout.button_count] {
        if ready_only && g.trace.tracks[a.channel].state!=.Ready { continue }
        dx:=x-clamp(x,a.box.x,a.box.x+a.box.width)
        dy:=y-clamp(y,a.box.y,a.box.y+a.box.height)
        d:=dx*dx+dy*dy
        if d<=48*48 && d<best { near,best=i,d }
    }
    return near
}

trace_sense :: proc(g:^Game,ch:int,b:Rect) {
    s:=&g.trace
    t:=&s.tracks[ch]
    for sensor,i in s.layout.sensors[:s.layout.sensor_count] {
        bit:=u8(1)<<uint(i)
        if sensor.channel!=ch || t.seen&bit!=0 || !overlap(b,sensor.box) { continue }
        t.seen|=bit
        s.sensor_hits[i]+=1
        trace_mark(g,.Sense,i,ch,t.cursor)
        for leaf,j in s.layout.gates[:s.layout.gate_count] {
            if leaf.channel!=ch { continue }
            if leaf.latch { s.latched[j]=true }
            else { s.until[j]=max(s.until[j],g.ticks+leaf.ticks) }
        }
    }
}

trace_gate_refresh :: proc(g:^Game) {
    s:=&g.trace
    for gate,i in s.layout.gates[:s.layout.gate_count] {
        want:=s.latched[i] || g.ticks<s.until[i]
        held:=false
        if !want && s.open[i] {
            held=overlap(gate.box,g.hero.body)
            for e in g.bodies[:g.count] {
                if overlap(e.box,gate.box) { held=true; break }
            }
        }
        live:=want || held
        s.held[i]=held
        if live!=s.open[i] {
            s.open[i]=live
            if live && g.hero.ground==TRACE_BASE+i { g.hero.ground=GROUND_AIR }
            trace_mark(g,.Gate_Open if live else .Gate_Close,i,gate.channel,s.until[i])
        }
    }
}

trace_step :: proc(g:^Game,cmd:Controls,target:Mixed_Target={}) -> bool {
    s:=&g.trace
    activated:=false
    near:=-1
    if g.mixed.enabled {
        // This is the only opted-in console E. Eligibility belongs to the
        // same pre-world-step pose used by mixed_pick and the visible cue.
        if target.kind==.Trace_Console { near=target.index }
    } else if cmd.action { near=trace_button_near(g,g.hero.body,true) }
    if near>=0 && near<s.layout.button_count {
        channel:=s.layout.buttons[near].channel
        t:=&s.tracks[channel]
        if t.state==.Ready {
            if g.mixed.enabled { mixed_applied(g,target) }
            t.state,t.cursor,t.seen=.Playing,-1,0
            trace_mark(g,.Activate,channel,channel,t.count)
            activated=true
        }
    }
    for &t,ch in s.tracks {
        if t.state!=.Playing { continue }
        t.cursor+=1
        if t.cursor==t.count {
            t.state=.Spent
            trace_mark(g,.Expire,ch,ch,t.count)
            continue
        }
        trace_sense(g,ch,trace_box(t.samples[t.cursor]))
    }
    trace_gate_refresh(g)
    return activated
}

trace_solid_boxes :: proc(g:^Game) -> (out:[TRACE_GATES]Rect) {
    for gate,i in g.trace.layout.gates[:g.trace.layout.gate_count] {
        if !g.trace.open[i] { out[i]=gate.box }
    }
    return
}

trace_restore_clear :: proc(g:^Game,p:Player,projected:Rect) -> bool {
    for gate,i in g.trace.layout.gates[:g.trace.layout.gate_count] {
        if !g.trace.open[i] || g.trace.held[i] {
            if overlap(p.body,gate.box) || overlap(projected,gate.box) { return false }
        }
        if g.trace.open[i] && p.ground==TRACE_BASE+i { return false }
    }
    return true
}
