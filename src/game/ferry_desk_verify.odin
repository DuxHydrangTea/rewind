package game

import "core:testing"

@(test)
verify_desk_declared_docks_equal_authored :: proc(_:^testing.T) {
	g:=new(Game)
	defer free(g)
	for i in 1..=FERRY_COUNT {
		assert(launch_ferry(g,FERRY_FIRST+i-1,.Duo))
		assert(ferry_desk_docks(i)==g.ferry.layout.count)
	}
	assert(ferry_desk_docks(0)==0 && ferry_desk_docks(5)==0)
}

@(test)
verify_desk_focus_requires_local_rearm :: proc(_:^testing.T) {
	g:=new(Game)
	defer free(g)
	g.mode=.Ferry_Menu
	ferry_session={session=uintptr(g),pick=.Duo}
	defer ferry_session={}
	defer ferry_desk={}
	assert(ferry_desk_open(g,1))
	assert(!ferry_desk.rearm)
	ferry_desk.sample={armed=true,last=1,observed={true,false,false}}
	ferry_desk_focus_lost(g)
	assert(ferry_desk.rearm && !ferry_desk.sample.armed && ferry_desk.sample.last==0)
	assert(ferry_desk.sample.observed==[3]bool{})
}
