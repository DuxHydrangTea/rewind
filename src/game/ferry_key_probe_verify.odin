package game

import "core:fmt"

ferry_probe_test_poll :: proc(s:^Ferry_Probe_State,axis:=0,jump:=false,held:[3]bool={},pressed:[3]bool={},docks:=3) {
	ferry_probe_step(s,{axis=axis,jump=jump,held=held,pressed=pressed,focused=true,docks=docks})
}

verify_ferry_key_probes :: proc() {
	assert(ferry_operator_pick(3,{true,true,true})==1)
	assert(ferry_operator_pick(3,{false,true,true})==2)
	assert(ferry_operator_pick(3,{false,false,true})==3)
	assert(ferry_operator_pick(2,{false,true,true})==2)
	assert(ferry_operator_pick(2,{false,false,true})==0)
	assert(ferry_operator_pick(1,{true,true,true})==0 && ferry_operator_pick(4,{true,true,true})==0)

	s:Ferry_Probe_State
	// An opening poll and a wrong declaration of neutral may not yield a pass.
	ferry_probe_test_poll(&s,1,false,{true,false,false},{true,false,false})
	assert(!s.armed && s.observed=={})
	ferry_probe_step(&s,{focused=true,neutral=true,held={true,false,false},docks=3})
	assert(!s.armed)
	ferry_probe_step(&s,{focused=true,neutral=true,docks=3})
	assert(s.armed && s.last==0)

	ferry_probe_test_poll(&s,1) // P1 alone on this poll
	ferry_probe_test_poll(&s,0,false,{true,false,false},{true,false,false}) // P2 alone on the next
	assert(s.observed=={} && s.last==1)
	ferry_probe_test_poll(&s,1,false,{true,false,false}) // holding number is not a fresh edge
	assert(s.observed=={})
	ferry_probe_test_poll(&s,1,false,{false,true,false},{false,true,false}) // wrong number
	assert(s.observed=={} && s.last==2)
	ferry_probe_test_poll(&s,1,false,{true,true,false},{true,true,false})
	assert(s.observed=={true,false,false} && s.last==1)
	ferry_probe_test_poll(&s,-1,false,{true,true,false},{true,true,false})
	assert(s.observed=={true,false,false} && s.last==1)
	ferry_probe_test_poll(&s,-1,false,{false,true,false},{false,true,false})
	assert(s.observed=={true,true,false} && s.last==2)
	ferry_probe_test_poll(&s,0,true,{false,false,true},{false,false,true}) // net neutral / opposed steering
	assert(!s.observed[2])
	ferry_probe_test_poll(&s,1,false,{false,false,true},{false,false,true})
	ferry_probe_test_poll(&s,1,true,{false,false,true}) // split across polls does not fuse
	assert(!s.observed[2] && s.last==3)
	ferry_probe_test_poll(&s,1,true,{false,false,true},{false,false,true})
	assert(s.observed=={true,true,true})
	ferry_probe_step(&s,{axis=1,jump=true,held={true,true,true},pressed={true,true,true},docks=3})
	assert(s=={}) // focus loss clears prior observations, states, and re-arms only after release
	ferry_probe_step(&s,{axis=1,focused=true,neutral=true,pressed={true,false,false},docks=2})
	assert(s=={})
	ferry_probe_step(&s,{focused=true,neutral=true,docks=2})
	assert(s.armed)
	ferry_probe_test_poll(&s,1,true,{false,false,true},{false,false,true},2)
	assert(s.observed=={} && !s.held[2] && s.last==0)
	ferry_probe_test_poll(&s,1,true,{false,true,false},{false,true,false},2)
	assert(s.observed=={false,false,true} && s.last==2)
	ferry_probe_step(&s,{focused=true,neutral=true,conflict=true,docks=2})
	assert(s=={})
	fmt.println("PASS Ferry probe: same-frame rows, native lowest exact eligible dock, no invalid berth/split poll/held edge, focus and neutral gating")
}
