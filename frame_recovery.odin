package main

Frame_Recovery :: struct {width,height:i32,discard_next:bool}
frame_discard_time :: proc(f:^Frame_Recovery,w,h:i32,blocked,reported_resize:bool) -> bool {
	geometry:=reported_resize || (f.width>0 && (w!=f.width || h!=f.height))
	discard:=blocked || geometry || f.discard_next
	f.width,f.height,f.discard_next=w,h,blocked || geometry
	return discard
}
