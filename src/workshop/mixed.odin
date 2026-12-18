package workshop

// An eligible player-center rectangle, optionally rounded by a Euclidean
// reach radius (used by valves). Geometry between the player and the target
// is deliberately not treated as a claim that the target is reachable.
Action_Region :: struct {left,right,top,bottom,radius:f32}
Action_Regions_Overlap :: proc(a,b:Action_Region) -> bool {
	x:=max(0,max(a.left-b.right,b.left-a.right))
	y:=max(0,max(a.top-b.bottom,b.top-a.bottom))
	r:=a.radius+b.radius
	if r>0 { return x*x+y*y<=r*r }
	return a.left<b.right && b.left<a.right && a.top<b.bottom && b.top<a.bottom
}
