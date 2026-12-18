package game

Render_View :: struct {left,right:f32}
perf_reference_render:bool // framebuffer QA only; skips optimizer branches

render_view_at :: proc(scroll:f32) -> Render_View { return {scroll-2,scroll+W+2} }
render_x_seen :: proc(v:Render_View,lo,hi:f32) -> bool {
	return perf_reference_render || (lo<=v.right && hi>=v.left)
}
render_rect_seen :: proc(v:Render_View,b:Rect) -> bool {
	return perf_reference_render || (b.y<=H+2 && b.y+b.height>=-2 && render_x_seen(v,b.x,b.x+b.width))
}
render_tile_seen :: proc(v:Render_View,t:Tile) -> bool {
	r:=t.box
	lo,hi:=r.x,r.x+r.width
	if t.travel>0 {
		// The rails and high-route label are not limited to the deck.
		lo,hi=min(lo-46,t.base),max(hi+46,t.base+t.travel+r.width)
	}
	return render_x_seen(v,lo-3,hi+3)
}
render_echo_seen :: proc(v:Render_View,e:Corpse) -> bool {
	b:=e.box
	// Glow, quoted support, label and icon all travel further than the collider.
	// A huge serial's decimal label extends farther left than the actor.
	margin:=f32(81)
	if e.number>=100_000 { margin=288 }
	return render_rect_seen(v,{b.x-margin,b.y-85,b.width+2*margin,b.height+160})
}
