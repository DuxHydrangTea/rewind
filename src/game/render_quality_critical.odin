package game

import "core:math"
import rl "vendor:raylib"

// Repaint only readable geometry in the native-size frame after a reduced
// scene. The original actor renderer is also used here, never a proxy for the
// collider or predicted future pose. No extra work or pixel changes at 100%.
draw_world_critical :: proc(g:^Game) {
	scroll:=ui_room_scroll(g)
	vw:=render_view_at(scroll)
	rl.BeginMode2D({target={scroll,0},zoom=1})
	defer rl.EndMode2D()
	if g.momentum_id>0 { draw_momentum_surfaces(g,true) }
	if g.ferry_id>0 { draw_dispatch_ferry(g); draw_dispatch_pads(g); draw_dispatch_interlock(g) }
	for tile,i in g.level.tiles[:g.level.count] {
		if g.devices.layout.crumble_count>0 && !device_tile_live(g,i) { continue }
		if tile.travel>0 || tile.spikes<=0 { continue }
		b:=tile.box
		x:=b.x+b.width-tile.spikes
		if b.height==0 && custom_physics(g) { x=b.x }
		render_quality_thorns(vw,x,b.y,tile.spikes)
	}
	if g.trace.layout.zone_count>0 { draw_trace_marks(g) }
	for e in g.bodies[:g.count] {
		if !render_echo_seen(vw,e) { continue }
		b:=e.box
		// Preserve canonical top and inward boundary, no edge painted into air.
		block(b.x,b.y,b.width,2,TEAL)
		draw_echo_top(b,1)
		if ui_high_contrast() { ui_high_rail(b,true) }
	}
	draw_world_actor(g,beacon_rest_index(g))
}

render_quality_thorns :: proc(vw:Render_View,x,y,w:f32) {
	if w<=0 || !render_x_seen(vw,x,x+w) { return }
	count:=max(1,int(w/18))
	dx:=w/f32(count)
	first:=clamp(int(math.floor((vw.left-x)/dx)),0,count)
	last:=clamp(int(math.ceil((vw.right-x)/dx))+1,first,count)
	for i in first..<last {
		l:=x+f32(i)*dx
		a:=Vec{l+2,y-1}
		b:=Vec{l+dx/2,y-SPIKE_H+2}
		c:=Vec{l+dx-2,y-1}
		// Stay inside the asset's tooth, not beyond its apparent boundary.
		rl.DrawLineEx(a,b,2,INK)
		rl.DrawLineEx(b,c,2,INK)
		if ui_high_contrast() { rl.DrawLineEx(b,c,1.6,LIGHT) }
		rl.DrawLineEx({a.x+1,a.y},{b.x+1,b.y+1},1.8,LIGHT)
	}
}
