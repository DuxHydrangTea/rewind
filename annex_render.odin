package main

import "core:fmt"
import rl "vendor:raylib"

ANNEX_TAGS :: [annex_count]string{"TEACH / MASS","VARY / CONDUCTION","COMBINE / RETURN"}
ANNEX_TIPS :: [annex_count]string{
    "An imprint weighs down the plate. Use the lift to reach the ledge.",
    "Magnetize an echo onto both contacts. Leap through its top from below.",
    "A mirror echo redirects the signal. Reach the relay and cross back.",
}

annex_picker :: proc(g:^Game,selected:int) {
    rl.DrawRectangleGradientV(0,0,W,H,alpha(INK,208),alpha(INK,248))
    label("REWIND / OPTIONAL ROOMS",77,69,1.8,TEAL)
    label("THE ANNEX",74,104,7.8,LIGHT)
    rw_text("Three short laboratories. Campaign progress and records stay unchanged.",77,182,22,LIGHT)
    names,tags,tips:=ANNEX_NAMES,ANNEX_TAGS,ANNEX_TIPS
    for i in 0..<annex_count {
        x:=76+f32(i)*382
        c:=GOLD if selected==i+1 else TEAL
        rw_card({x,244,356,188},c,234)
        label("ROOM",x+18,268,1.5,c)
        number(i+1,x+74,267,1.8,c)
        annex_picker_icon(i,x+175,325,c)
        center_text(names[i],x+178,366,2.25,LIGHT)
        center_text(tags[i],x+178,398,1.45,c)
    }
    rw_card({76,457,1120,83},TEAL,241)
    rw_text(tips[clamp(selected,1,annex_count)-1],93,484,23,LIGHT)
    rw_key("LEFT / RIGHT",76,586,150,TEAL)
    label("CHOOSE",240,594,1.5,LIGHT)
    rw_key("ENTER",414,586,87,GOLD)
    label("PLAY ROOM",514,594,1.5,LIGHT)
    rw_key("F4",758,586,52,TEAL)
    label("BACK",826,594,1.5,LIGHT)
}

annex_picker_icon :: proc(i:int,x,y:f32,c:rl.Color) {
    switch i {
    case 0:
        line(x-39,y+16,x+37,y+16,3,c)
        block(x-22,y-19,17,31,c)
        block(x+5,y-30,17,42,c)
        annex_arrow(x+46,y+10,x+46,y-20,c)
    case 1:
        line(x-49,y,x-26,y,3,c)
        line(x+26,y,x+49,y,3,c)
        rl.DrawRectangleRounded({x-25,y-19,50,39},0.24,5,alpha(c,94))
        line(x-24,y,x+24,y,4,c)
        rl.DrawCircle(i32(x-27),i32(y),4,LIGHT)
        rl.DrawCircle(i32(x+27),i32(y),4,LIGHT)
    case 2:
        line(x-52,y+15,x-8,y+15,3,c)
        annex_arrow(x-8,y+15,x+26,y-21,c)
        line(x+29,y-26,x+46,y-26,4,LIGHT)
    }
}

annex_arrow :: proc(x0,y0,x1,y1:f32,c:rl.Color) {
    a,b:=Vec{x0,y0},Vec{x1,y1}
    d:=b-a
    mag:=max(1.0,rl.Vector2Length(d))
    u:=d/mag
    n:=Vec{-u.y,u.x}
    rl.DrawLineEx(a,b,2.2,c)
    rl.DrawLineEx(b,b-u*7+n*4,2.1,c)
    rl.DrawLineEx(b,b-u*7-n*4,2.1,c)
}

annex_label_pad :: proc(r:Rect,hint:string,c:rl.Color) {
    x:=r.x+r.width*0.5
    line(r.x,r.y+r.height,r.x+r.width,r.y+r.height,3,alpha(c,162))
    rl.DrawCircle(i32(x),i32(r.y+r.height-2),3,c)
    center_text(hint,x,r.y-22,1.25,c)
}

annex_draw :: proc(g:^Game) {
    if g.annex_id==0 { return }
    a:=&g.annex
    block(g.scroll+31,114,452,32,alpha(INK,218))
    label("ANNEX /",g.scroll+45,124,1.35,TEAL)
    label(annex_title(g.annex_id),g.scroll+123,123,1.62,LIGHT)
    key:[96]u8
    annex_label_pad(annex_stamp(g),ui_interact_caption("LEAVE IMPRINT",key[:]),GOLD)
    annex_label_pad(annex_archive(g),ui_interact_caption("ARCHIVE",key[:]),TEAL)
    if a.imprint_flash>0 {
        p:=annex_stamp(g)
        rl.DrawCircleGradient({p.x+p.width*0.5,p.y+p.height},76,alpha(GOLD,108*a.imprint_flash),alpha(GOLD,0))
    }
    switch g.annex_id {
    case 1: annex_draw_weight(g)
    case 2: annex_draw_conduct(g)
    case 3: annex_draw_combo(g)
    }
    if g.annex_id>=2 { annex_draw_rail(g) }
    if a.reclaim_time>0 { annex_draw_reclaim(g) }
    if a.lore>0 { annex_draw_lore(g) }
}

annex_draw_weight :: proc(g:^Game) {
    lift:=g.annex.solids[0]
    x:=lift.x+lift.width*0.5
    stops:=[3]f32{441,509,575}
    for s in stops {
        line(lift.x-8,s,lift.x-23,s,2,alpha(LIGHT,97))
    }
    line(x-47,430,x-47,578,2,alpha(TEAL,109))
    line(x+47,430,x+47,578,2,alpha(TEAL,109))
    block(lift.x,lift.y,lift.width,lift.height,SLATE)
    block(lift.x,lift.y,lift.width,3,GOLD)
    center_text("WEIGHT LIFT",x,lift.y+20,1.2,GOLD)
    number(annex_weight(g),x-12,lift.y-19,1.35,TEAL)
    label("/ 2",x+1,lift.y-18,1.25,TEAL)
    center_text("ONE ECHO LIFTS / TWO LIFT MORE",902,405,1.25,LIGHT)
}

annex_draw_rail :: proc(g:^Game) {
    a:=&g.annex
    key:[96]u8
    annex_label_pad(annex_lever(g),ui_interact_caption("MAGNET",key[:]),TEAL if annex_power(g) else GOLD)
    dst:=annex_anchor(g)
    x,y:=dst.x+PW*0.5,dst.y+PH*0.5
    start:=annex_stamp(g)
    from:=start.x+start.width*0.5
    for i in 0..<25 {
        t:=f32(i)/25
        px:=from+(x-from)*t
        py:=y+83*(1-t)
        line(px,py,px+4,py-1,1,alpha(TEAL,91))
    }
    rw_brackets({dst.x-4,dst.y-5,PW+8,PH+10},alpha(TEAL,168))
    if a.rail_flash>0 {
        t:=clamp(1-a.rail_flash/1.10,0,1)
        p:=a.rail_from+(a.rail_to-a.rail_from)*t
        rl.DrawCircleGradient(p,37,alpha(GOLD,137*a.rail_flash),alpha(GOLD,0))
        line(a.rail_from.x,a.rail_from.y,p.x,p.y,2,alpha(GOLD,114*a.rail_flash))
    }
}

annex_draw_conduct :: proc(g:^Game) {
    p:=annex_power(g)
    x:=655
    gate:=g.annex.solids[1]
    if gate.width>0 {
        rw_card(gate,TEAL,234)
        for i in 0..<10 { line(gate.x,gate.y+f32(i*20),gate.x+gate.width,gate.y+f32(i*20+9),2,alpha(GOLD,155)) }
    }
    color:=TEAL if p else GOLD
    center_text("CIRCUIT OPEN" if p else "TWO CONTACTS TO OPEN",1008,199,1.24,color)
    for i in 0..<2 {
        r:=annex_contact(i)
        block(r.x,r.y,r.width,r.height,color)
        rl.DrawCircle(i32(r.x+2),i32(r.y+1),3,LIGHT)
    }
    center_text("ONE WAY / JUMP THROUGH",f32(x)-52,426,1.25,GOLD)
    push,action:[24]u8
    caption:[96]u8
    msg:=fmt.bprintf(caption[:],"%s + %s / PREVIEW RECLAIM",ui_input_label(.Push,push[:]),ui_input_label(.Action,action[:]))
    center_text(msg,888,403,1.35,TEAL)
}

annex_draw_combo :: proc(g:^Game) {
    a:=&g.annex
    power:=annex_power(g)
    box:=ANNEX_FIELD
    block(box.x,box.y,box.width,box.height,alpha(TEAL,25 if power else 11))
    for i in 0..<4 {
        x:=box.x+27+f32(i*55)
        for j in 0..<3 {
            y:=box.y+112+f32(j*80)
            annex_arrow(x,y,x,y-25,alpha(TEAL,128 if power else 43))
        }
    }
    cap:=g.annex.solids[2]
    gate:=g.annex.solids[3]
    block(cap.x,cap.y,cap.width,cap.height,SLATE)
    block(cap.x,cap.y+cap.height-3,cap.width,3,TEAL)
    block(gate.x,gate.y,gate.width,gate.height,SLATE)
    block(gate.x,gate.y,gate.width,3,GOLD)
    center_text("LOCAL GRAVITY",1024,187,1.35,TEAL)
    b:=ANNEX_BOUNCE
    block(b.x,b.y,b.width,b.height,GOLD)
    for i in 0..<3 {
        x:=b.x+14+f32(i*19)
        annex_arrow(x,b.y-12,x,b.y-34,GOLD)
    }
    r:=ANNEX_RELAY
    annex_label_pad(r,"RELAY / RETURN",TEAL if a.relay else GOLD)
    annex_draw_reflection(g)
    if a.relay {
        line(434,490,720,490,1.2,alpha(TEAL,92))
        for i in 0..<4 {
            x:=465+f32(i*72)
            annex_arrow(x,486,x-22,486,TEAL)
        }
        center_text("CROSS BACK ON THE SAME ECHO",550,456,1.35,TEAL)
    }
}

annex_draw_reflection :: proc(g:^Game) {
    power:=annex_power(g)
    mirror:=ANNEX_MIRROR+Vec{PW*0.5,PH*0.5}
    c:=TEAL if power else GOLD
    rl.DrawCircleGradient(ANNEX_EMITTER,17,alpha(GOLD,171),alpha(GOLD,0))
    rl.DrawCircleGradient(ANNEX_RECEIVER,23,alpha(c,181),alpha(c,0))
    line(ANNEX_EMITTER.x,ANNEX_EMITTER.y,mirror.x,mirror.y,2,alpha(GOLD,110))
    if !power { return }
    line(mirror.x,mirror.y,ANNEX_RECEIVER.x,ANNEX_RECEIVER.y,11,alpha(TEAL,55))
    annex_arrow(mirror.x,mirror.y,ANNEX_RECEIVER.x,ANNEX_RECEIVER.y,TEAL)
    line(mirror.x-9,mirror.y+4,mirror.x+9,mirror.y-4,2,LIGHT)
    center_text("REFLECTED / RECEIVER LIVE",792,270,1.24,TEAL)
}

annex_draw_reclaim :: proc(g:^Game) {
    for e in g.bodies[:g.count] {
        if e.number!=g.annex.reclaim_serial { continue }
        b:=e.box
        rw_brackets({b.x-5,b.y-5,b.width+10,b.height+10},GOLD)
        center_text("SHIFT E AGAIN / REMOVE",b.x+PW*0.5,b.y-45,1.35,GOLD)
        center_text("NO LIFE REFUND",b.x+PW*0.5,b.y-29,1.1,LIGHT)
        return
    }
}

annex_draw_lore :: proc(g:^Game) {
    text:=[annex_count]string{
        "Debt was once measured in weight. We built a lift that remembered.",
        "A fallen echo does not speak, but it can carry a signal.",
        "The first return taught us that the crossing, not the exit, was the lesson.",
    }
    x:=g.scroll+202
    rw_card({x,157,878,73},TEAL,244)
    label("OPTIONAL / ARCHIVE RECORD",x+18,172,1.25,GOLD)
    rw_text(text[g.annex_id-1],i32(x+18),198,20,LIGHT)
}
