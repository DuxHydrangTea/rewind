package geometry

// Axis-aligned geometry has no renderer, player state or room dependency.
Box :: struct { x,y,width,height:f32 }
Contact :: enum { None, Top, Bottom, Interior }

Overlap :: proc(a,b:Box) -> bool {
	return a.width>0 && a.height>0 && b.width>0 && b.height>0 &&
	       a.x < b.x+b.width && b.x < a.x+a.width &&
	       a.y < b.y+b.height && b.y < a.y+a.height
}

X_Candidate :: proc(a,b:Box) -> bool {
	return b.height>0 && b.width>0 && b.y<a.y+a.height && a.y<b.y+b.height
}
Y_Candidate :: proc(a,b:Box) -> bool {
	return b.height>0 && b.width>0 && b.x<a.x+a.width && a.x<b.x+b.width
}

Resolve_X :: proc(a,b:Box,delta:f32) -> f32 {
	if !Overlap(a,b) { return a.x }
	if delta>0 { return b.x-a.width }
	if delta<0 { return b.x+b.width }
	return a.x
}

Resolve_Y :: proc(a,b:Box,velocity:f32) -> (f32,Contact) {
	if !Overlap(a,b) { return a.y,.None }
	if velocity>0 { return b.y-a.height,.Top }
	if velocity<0 { return b.y+b.height,.Bottom }
	return a.y,.Interior
}
