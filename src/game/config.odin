package game

import rl "vendor:raylib"
import geometry "../geometry"
import timing "../timing"

W :: 1280
H :: 720
LIVES :: 5
ROOM_COUNT :: 5
MAX_TILES :: 10
MAX_BODIES :: 12
GROUND_AIR :: -1
ECHO_BASE :: MAX_TILES
STEP :: timing.Step
PW :: 36
PH :: 48
SPEED :: 288
GRAVITY :: 1730
JUMP :: 620
FALL_LIMIT :: 860
COYOTE :: 0.10
BUFFER :: 0.10
SPIKE_H :: 20
MAX_PUSH :: 12
HEAD_CORNER :: 4
RETURN_HINT :: f32(0.20)
AUX_BASE :: ECHO_BASE+MAX_BODIES
ANNEX_BASE :: AUX_BASE+4
MAX_ANNEX_SOLIDS :: 12
REWIND_TICKS :: timing.Rewind_Ticks
PAST_CAP :: timing.History_Capacity
REWIND_TIME :: f32(0.75)
REWIND_TRANSFER :: f32(0.16)
Death_Kind :: enum {None, Thorns, Laser, Void, Ferry, Annex, Belt, Drown, Water, Rhythm, Cable}
Difficulty :: enum {Standard, Assist, Hard}
Mode :: enum {Menu, Play, Rewinding, Over, Won, Pause, Practice_Menu, Annex_Menu, Review, Wind_Menu, Challenge_Menu, Challenge_Countdown, Water_Menu, Pack_Menu, Rhythm_Menu, Cable_Menu, Trace_Menu, Momentum_Menu, Ferry_Menu}
Past_Frame :: struct {player: Player, tick: int}

INK   :: rl.Color{10, 20, 36, 255}
SLATE :: rl.Color{47, 72, 91, 255}
TEAL  :: rl.Color{113, 238, 220, 255}
LIGHT :: rl.Color{246, 245, 220, 255}
GOLD  :: rl.Color{255, 199, 103, 255}
HOT   :: rl.Color{255, 104, 94, 255}

Rect :: rl.Rectangle
Vec :: rl.Vector2

overlap :: proc(a,b:Rect) -> bool { return geometry.Overlap(hitbox(a),hitbox(b)) }

Controls :: struct {
	axis: f32,
	jump, held, push, action: bool,
	dock:u8, // independent disjoint ferry operator edge; zero elsewhere
}

Game :: struct {
	mode: Mode,
	difficulty: Difficulty,
	practice, ghost_enabled, skip_fx, restore_ok, debug_hitboxes, lore_enabled: bool,
	checkpoint_drill, death_seen: bool,
	death_tick: int,
	return_landing_time, echo_alert: f32,
	death_kind: Death_Kind,
	last_axis, return_axis, return_timer, camera_look: f32,
	return_blocked: bool,
	remix_id, editor_room, annex_id, wind_id, water_id, rhythm_id: int,
	rhythm_practice:bool,
	rhythm:Rhythm_State,
	cable_id:int,
	cable_practice:bool,
	cable:Cable_State,
	trace_id:int,
	trace_practice:bool,
	trace:Trace_State,
	momentum_id:int,
	momentum_practice:bool,
	momentum:Momentum_Layout,
	ferry_id:int,
	ferry_mode:Ferry_Play_Mode,
	ferry_practice:bool,
	ferry:Ferry_State,
	pack: ^Pack_Session,
	pack_jumps:int,
	mixed:Mixed_State,
	pack_events:PK_Mixed_Trace,
	water: Water_State,
	devices: Devices,
	challenge: Challenge_State,
	annex: Annex_State,
	unlocked, rewinds, beacon_returns: int,
	route_high, finished_run: bool,
	ticks, history_at, history_count: int,
	history: [PAST_CAP]Past_Frame,
	preview: Player,
	preview_ago, rewind_ago, rewind_count: int,
	rewind_route: [PAST_CAP+1]i16,
	rewind_trail:[REWIND_DRAW_POINTS]Vec,
	rewind_trail_count:int,
	beacon_notice: f32,
	preview_exact: bool,
	mechanisms: Mechanisms,
	rec: ^Run_Recorder,
	stage, lives, serial: int,
	hero: Player,
	level: Level,
	bodies: [MAX_BODIES]Corpse,
	count: int,
	fading: Corpse,
	fade, timer, time, scroll: f32,
}
