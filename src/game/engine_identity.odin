package game

import "core:fmt"

// A one-time source boundary bridge from LAN12 to LAN13. Each left-hand
// value seals the actual relocated source and its extracted dependencies.
// Only that exact composition retains the certified predecessor identity;
// editing any covered source changes the raw value, not this allowlist.
// Release verification compares old input, headers and actual resulting
// states; the identity is never a substitute for replaying/validating data.
Replay_Identity :: enum {Campaign,Wind,Tide,Rhythm,Cable,Challenge,Pack}

REORG_IDENTITY :: [Replay_Identity][2]u64{
	.Campaign  = {0xffaadd2e205dd61a,  0x5a225038711e05c6},
	.Wind      = {0x3893ab7cfef08dc9,      0xc33884ece003e370},
	.Tide      = {0xe5c97db97edd2fe6,      0xe51130cd91dc7fb2},
	.Rhythm    = {0xa9c762012d7480bb,    0x48c9370dc2995937},
	.Cable     = {0x789bca613f222f4d,     0x11c16cfb4758dab5},
	.Challenge = {0x826cd101ac852221, 0x273ae9148ab0eb13},
	.Pack      = {0xddbdbe5b1d358120,      0xddbdbe5b1d358120},
}

// LAN14 adds an isolated, explicit arbitration path. Retain the
// prior wire IDs only for this byte-exact ordinary-path source set;
// composed room proofs use their own engine identity and full event digest.
COMPOSE_IDENTITY :: [Replay_Identity][2]u64{
	.Campaign   = {0xaacdfaa5fbe66f8f, 0x5a225038711e05c6},
	.Wind       = {0xc54fd06b23c33afc, 0xc33884ece003e370},
	.Tide       = {0x8dc7b7c1d219f0fd, 0xe51130cd91dc7fb2},
	.Rhythm     = {0x9879473bafbb6a36, 0x48c9370dc2995937},
	.Cable      = {0x02c6aaa0d56dc728, 0x11c16cfb4758dab5},
	.Challenge  = {0xc42232eb4f0fec3e, 0x273ae9148ab0eb13},
	.Pack       = {0x76f89e9765651596, 0xddbdbe5b1d358120},
}


// LAN16 seals the exact ordinary engine after adding an isolated
// Afterimage scope. Old Workshop/Pack boards never enter that scope.
TRACE_LEGACY_IDENTITY :: [Replay_Identity][2]u64{
	.Campaign   = {0xdcb34d41a9a3105c, 0x5a225038711e05c6},
	.Wind       = {0xc54fd06b23c33afc, 0xc33884ece003e370},
	.Tide       = {0x8dc7b7c1d219f0fd, 0xe51130cd91dc7fb2},
	.Rhythm     = {0x9879473bafbb6a36, 0x48c9370dc2995937},
	.Cable      = {0x02c6aaa0d56dc728, 0x11c16cfb4758dab5},
	.Challenge  = {0xc74df75367eb0a9a, 0x273ae9148ab0eb13},
	.Pack       = {0x2597af7a2a7851aa, 0xddbdbe5b1d358120},
}
TRACE_MIXED_IDENTITY :: [2]u64{0x3f37366e0836790a, 0x7d0b13b9d5833d64}

// Exact source compositions certified against LAN16 native packets.
// The new RPK2 engine uses its independent, unaliased fingerprint.
R17_IDENTITY :: [Replay_Identity][2]u64{
	.Campaign   = {0x15d52b6851a86d62, 0x5a225038711e05c6},
	.Wind       = {0xc54fd06b23c33afc, 0xc33884ece003e370},
	.Tide       = {0x8dc7b7c1d219f0fd, 0xe51130cd91dc7fb2},
	.Rhythm     = {0x9879473bafbb6a36, 0x48c9370dc2995937},
	.Cable      = {0x02c6aaa0d56dc728, 0x11c16cfb4758dab5},
	.Challenge  = {0x24255fd448cab014, 0x273ae9148ab0eb13},
	.Pack       = {0xc827d9ee13941886, 0xddbdbe5b1d358120},
}
R17_MIXED_IDENTITY :: [2]u64{0x448d48eacc1e3395, 0x7d0b13b9d5833d64}
R17_STANDALONE_TRACE_IDENTITY :: [2]u64{0xa3ca1681b6ce7cb0, 0x3798ce10b3d05097}

// LAN20 expands the in-memory Player to keep scoped horizontal momentum in
// actual rewind history. None of the preexisting layouts opt into it. These
// exact composition locks are verified by regenerating and replaying native
// LAN19 archives, including both mixed engines; a different raw value is
// never normalized to one of these certified IDs.
R20_CAMPAIGN_IDENTITY :: [2]u64{0x5301207fb7957bb6, 0x5a225038711e05c6}
R20_MIXED_IDENTITY :: [2]u64{0xac17bd58a18fbfd1, 0x7d0b13b9d5833d64}
R20_OPTICAL_IDENTITY :: [2]u64{0x94ffa291dc6e62dc, 0xe797f65be785543f}

// LAN21 adds a role edge and dedicated rail movement only in Ga Đổi Bến.
// Match these three exact raw source compositions, never an arbitrary
// changed physics executable, when regenerating the established proofs.
R21_CAMPAIGN_IDENTITY :: [2]u64{0x0b25cfe32398f582,0x5a225038711e05c6}
R21_MIXED_IDENTITY :: [2]u64{0x0813ad25bb33ac9b,0x7d0b13b9d5833d64}
R21_OPTICAL_IDENTITY :: [2]u64{0x621e5890cfd6bb90,0xe797f65be785543f}

replay_identity :: proc(scope:Replay_Identity) -> u64 {
	raw:=raw_replay_identity(scope)
	if scope==.Campaign && raw==R21_CAMPAIGN_IDENTITY[0] { return R21_CAMPAIGN_IDENTITY[1] }
	if scope==.Campaign && raw==R20_CAMPAIGN_IDENTITY[0] { return R20_CAMPAIGN_IDENTITY[1] }
	allow:=REORG_IDENTITY
	if raw==allow[scope][0] { return allow[scope][1] }
	compose:=COMPOSE_IDENTITY
	if raw==compose[scope][0] { return compose[scope][1] }
	trace:=TRACE_LEGACY_IDENTITY
	if raw==trace[scope][0] { return trace[scope][1] }
	visual_machine:=R17_IDENTITY
	return visual_machine[scope][1] if raw==visual_machine[scope][0] else raw
}

raw_replay_identity :: proc(scope:Replay_Identity) -> u64 {
	#partial switch scope {
	case .Campaign:
		h:=engine_source_fingerprint(#load("config.odin"))
		h=engine_source_fingerprint(#load("game.odin"),h)
		h=engine_source_fingerprint(#load("level.odin"),h)
		h=engine_source_fingerprint(#load("corpse.odin"),h)
		h=engine_source_fingerprint(#load("player.odin"),h)
		h=engine_source_fingerprint(#load("puzzles.odin"),h)
		h=engine_source_fingerprint(#load("rewind.odin"),h)
		h=engine_source_fingerprint(#load("geometry_adapter.odin"),h)
		h=engine_source_fingerprint(#load("../geometry/hitbox.odin"),h)
		h=engine_source_fingerprint(#load("../timing/fixed.odin"),h)
		h=engine_source_fingerprint(#load("chapter_catalog.odin"),h)
		h=engine_source_fingerprint(#load("../chapters/catalog.odin"),h)
		h=engine_source_fingerprint(#load("mixed.odin"),h)
		return engine_source_fingerprint(#load("trace.odin"),h)
	case .Pack:
		h:=engine_source_fingerprint(#load("pack.odin"),replay_identity(.Challenge))
		h=engine_source_fingerprint(#load("water.odin"),h)
		h=engine_source_fingerprint(#load("rhythm.odin"),h)
		return engine_source_fingerprint(#load("pack_file.odin"),h)
	}
	core:=replay_identity(.Campaign)
	switch scope {
	case .Wind:
		h:=engine_source_fingerprint(#load("devices.odin"),core)
		return engine_source_fingerprint(#load("station_rooms.odin"),h)
	case .Tide:
		h:=engine_source_fingerprint(#load("water.odin"),core)
		return engine_source_fingerprint(#load("water_rooms.odin"),h)
	case .Rhythm:
		h:=engine_source_fingerprint(#load("rhythm.odin"),core)
		return engine_source_fingerprint(#load("rhythm_rooms.odin"),h)
	case .Cable:
		return engine_source_fingerprint(#load("cable_rooms.odin"),cable_code_hash(core))
	case .Challenge:
		h:=engine_source_fingerprint(#load("devices.odin"),core)
		h=engine_source_fingerprint(#load("station_rooms.odin"),h)
		h=engine_source_fingerprint(#load("editor_checks.odin"),h)
		h=engine_source_fingerprint(#load("../workshop/layout.odin"),h)
		h=engine_source_fingerprint(#load("../workshop/wire.odin"),h)
		h=engine_source_fingerprint(#load("../workshop/markers.odin"),h)
		h=engine_source_fingerprint(#load("../workshop/route.odin"),h)
		h=engine_source_fingerprint(#load("../workshop/text.odin"),h)
		h=engine_source_fingerprint(#load("../workshop/trace.odin"),h)
		h=cable_code_hash(h)
		return engine_source_fingerprint(#load("challenge.odin"),h)
	case .Campaign,.Pack:
		unreachable()
	}
	unreachable()
}

verify_source_fingerprints :: proc() {
	identities:=R17_IDENTITY
	identities[.Campaign]=R21_CAMPAIGN_IDENTITY
	for id in Replay_Identity {
		raw,certified:=raw_replay_identity(id),replay_identity(id)
		assert(raw==identities[id][0] && certified==identities[id][1])
		fmt.printf("SOURCE_IDENTITY %v %016x %016x\n",id,raw,certified)
	}
	m:=pk_mixed_engine_raw()
	assert(m==R21_MIXED_IDENTITY[0] && pk_mixed_engine()==R21_MIXED_IDENTITY[1])
	fmt.printf("MIXED_IDENTITY %016x %016x\n",m,pk_mixed_engine())
	t:=trace_code_hash(identities[.Campaign][1])
	assert(t==R17_STANDALONE_TRACE_IDENTITY[1] && pk_optical_engine_raw()==R21_OPTICAL_IDENTITY[0] &&
	       pk_optical_engine()==R21_OPTICAL_IDENTITY[1] && pk_optical_engine()!=pk_mixed_engine())
	fmt.printf("TRACE_IDENTITY %016x / distinct optical Pack %016x\n",t,pk_optical_engine())
}
