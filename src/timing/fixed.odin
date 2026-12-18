package timing

// Simulation time never comes from the renderer's animation clock.
Ticks_Per_Second :: 120
Step :: f32(1.0/Ticks_Per_Second)
Rewind_Ticks :: 5*Ticks_Per_Second
History_Capacity :: 6*Ticks_Per_Second

Ring_Back :: proc(next,ago,capacity:int) -> int {
	assert(capacity>0 && next>=0 && next<capacity && ago>=0 && ago<capacity)
	return (next-1-ago+capacity)%capacity
}

// Releasing focus or resizing discards stale wall time without changing a
// simulation tick or requiring any active window/frontend.
Frame_Recovery :: struct {width,height:i32,discard_next:bool}
Discard_Frame :: proc(f:^Frame_Recovery,w,h:i32,blocked,reported_resize:bool) -> bool {
	geometry:=reported_resize || (f.width>0 && (w!=f.width || h!=f.height))
	discard:=blocked || geometry || f.discard_next
	f.width,f.height,f.discard_next=w,h,blocked || geometry
	return discard
}
