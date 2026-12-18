package workshop

Route_Cell :: struct {x,y:int}
Route_Cell_Test :: #type proc(x,y:int,user:rawptr) -> bool
ROUTE_SIDE_CAP :: 128
ROUTE_CELL_CAP :: 8192

// Cardinal flood fill over an authored advisory grid. The caller provides
// point-specific occupancy (not jump physics, hazards or timing); the
// source is seeded exactly once even for one-point queries. Nil allows all
// cells. Neither endpoint can be outside the declared grid.
Cardinal_Route :: proc(cols,rows:int,start,goal:Route_Cell,passable:Route_Cell_Test,user:rawptr) -> bool {
	if cols<1 || rows<1 || cols>ROUTE_SIDE_CAP || rows>ROUTE_SIDE_CAP || cols*rows>ROUTE_CELL_CAP ||
	   start.x<0 || start.x>=cols || start.y<0 || start.y>=rows ||
	   goal.x<0 || goal.x>=cols || goal.y<0 || goal.y>=rows { return false }
	target:=goal.y*cols+goal.x
	queue:[ROUTE_CELL_CAP]u16
	seen:[ROUTE_CELL_CAP]bool
	n:=1
	start_key:=start.y*cols+start.x
	queue[0]=u16(start_key)
	seen[start_key]=true
	for at:=0; at<n; at+=1 {
		i:=int(queue[at])
		if i==target { return true }
		x,y:=i%cols,i/cols
		xs:=[4]int{x-1,x+1,x,x}
		ys:=[4]int{y,y,y-1,y+1}
		for xx,j in xs {
			yy:=ys[j]
			if xx<0 || xx>=cols || yy<0 || yy>=rows { continue }
			key:=yy*cols+xx
			if seen[key] { continue }
			seen[key]=true
			if passable==nil || passable(xx,yy,user) {
				queue[n]=u16(key)
				n+=1
			}
		}
	}
	return false
}
