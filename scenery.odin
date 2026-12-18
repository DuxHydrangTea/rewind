package main

import "core:math"
import rl "vendor:raylib"

// Screen space, before BeginMode2D. Only the sky and its reflection share a
// vanishing point; three closer layers slide at different fractions of scroll.
draw_scenery :: proc(clock, scroll: f32, stage: int) {
	moon := rl.Vector2{910 - scroll * 0.026, 177}
	horizon := [5]rl.Color{
		{53, 118, 132, 255}, {58, 106, 136, 255}, {52, 124, 126, 255},
		{72, 104, 139, 255}, {91, 100, 129, 255},
	}
	rl.DrawRectangleGradientV(0, 0, 1280, 525, {7, 14, 37, 255}, horizon[stage])
	scn_stars(clock, scroll)
	scn_eclipse(moon, clock, stage)
	scn_ridge(scroll * 0.085, 322, {35, 72, 96, 200}, {91, 149, 162, 51})
	rl.DrawRectangleGradientV(0, 300, 1280, 224, {94, 186, 178, 0}, {94, 186, 178, 76})
	scn_temples(scroll * 0.129)
	scn_ridge(scroll * 0.17 + 214, 395, {21, 51, 74, 255}, {77, 124, 140, 52})
	scn_aqueduct(scroll * 0.29)
	scn_tide(moon.x, clock)
}

// Deterministic positions: revisiting a section never reshuffles the sky.
scn_stars :: proc(clock, scroll: f32) {
	for i in 0..<90 {
		seed := i * (i + 37)
		x := f32((seed * 11 + i * 97) % 1451) - 35 - scroll * 0.015
		y := f32((seed * 17 + i * 31) % 338) + 16
		alpha := u8(98 + 56 * math.sin(clock * 0.9 + f32(i)))
		tint := rl.Color{194, 226, 231, alpha}
		if i % 13 == 0 {
			rl.DrawLineEx({x - 3, y}, {x + 3, y}, 1, tint)
			rl.DrawLineEx({x, y - 5}, {x, y + 5}, 1, tint)
			rl.DrawCircleGradient({x, y}, 12, {144, 227, 225, 67}, {144, 227, 225, 0})
		} else {
			rl.DrawRectangleRec({x, y, 1.4, 1.4}, tint)
		}
	}
}

// A broken orrery. The shadow recedes one step for each restored chapter.
scn_eclipse :: proc(p: rl.Vector2, clock: f32, stage: int) {
	shine := rl.Color{255, 223, 151, 255}
	pulse := math.sin(clock * 0.58)
	rl.DrawCircleGradient(p, 242 + 6 * pulse, {255, 217, 130, 91}, {250, 210, 144, 0})
	rl.DrawCircleGradient(p, 102, {255, 240, 185, 125}, {255, 212, 133, 0})
	rl.DrawRing(p, 94, 95, -40, 195, 96, {244, 214, 147, 75})
	rl.DrawRing(p, 94, 95, 212, 298, 45, {244, 214, 147, 75})
	rl.DrawRing(p, 115, 116, 186, 337, 70, {167, 217, 213, 50})
	for i in 0..<24 {
		a := f32(i) * math.PI / 12 + clock * 0.016
		d := rl.Vector2{math.cos(a), math.sin(a)}
		size: f32 = 3
		if i % 6 == 0 {size = 10}
		rl.DrawLineEx(p + d * 82, p + d * (82 + size), 1.3, {243, 229, 182, 106})
	}
	a := clock * -0.08 + 0.24
	satellite := p + rl.Vector2{math.cos(a), math.sin(a)} * 95
	rl.DrawCircleGradient(satellite, 12, {255, 225, 140, 128}, {255, 225, 140, 0})
	rl.DrawCircle(i32(satellite.x), i32(satellite.y), 2.8, shine)
	rl.DrawRing(p, 59, 61, 0, 360, 96, shine)
	rl.DrawCircleGradient(p, 60, {254, 247, 202, 255}, {255, 223, 151, 255})
	// Keep the occulting disk inside the rim, even as the phase changes.
	shadow_r := 51 - f32(stage) * 7
	shadow := p + rl.Vector2{(59 - shadow_r) * 0.8, (59 - shadow_r) * -0.6}
	rl.DrawCircleGradient(shadow, shadow_r, {24, 40, 68, 255}, {39, 64, 83, 255})
}

scn_ridge :: proc(shift, top: f32, rock, edge: rl.Color) {
	peaks := [?]f32{0, 55, -33, 84, 63, 105, 23, 91, -8, 68, 30, 111, 50, 78, 12, 91}
	// Each overlapping peak is one silhouette and one lit facet.
	period :: 166
	first := int(math.floor(shift / period))
	for i in first - 1 ..= first + 9 {
		x := f32(i * period) - shift
		y := top + peaks[(i + 64) % len(peaks)]
		rl.DrawTriangle({x, y}, {x - 200, 524}, {x + 181, 524}, rock)
		rl.DrawTriangle({x, y}, {x + 83, 524}, {x + 181, 524}, edge)
	}
}

// Sunken shrines peek out of the haze on the far side of the valley.
scn_temples :: proc(shift: f32) {
	dark := rl.Color{32, 66, 87, 255}
	first := int(math.floor(shift / 397))
	for i in first - 1 ..= first + 3 {
		x := f32(i * 397) + 106 - shift
		y := f32(327 + (i * i * 29) % 67)
		sides := [?]f32{-1, 1}
		for side in sides {
			dx := x + side * 30
			rl.DrawTriangle({dx, y - 23}, {dx - 5, y + 23}, {dx + 5, y + 23}, dark)
			rl.DrawRectangleRec({dx - 5, y + 23, 10, 490 - y}, dark)
			rl.DrawRectangleRec({x + side * 41 - 4, y + 65, 8, 452 - y}, dark)
		}
		rl.DrawRectangleRec({x - 22, y + 36, 44, 480 - y}, dark)
		rl.DrawRectangleRec({x - 8, y + 15, 16, 23}, dark)
		rl.DrawRing({x, y + 15}, 14, 18, 0, 360, 32, dark)
		rl.DrawRectangleRec({x - 1, y + 9, 2, 12}, {248, 221, 149, 99})
	}
}

scn_aqueduct :: proc(scroll: f32) {
	stone := rl.Color{19, 46, 67, 255}
	spacing :: 184
	first := int(math.floor(scroll / spacing))
	for i in first - 1 ..= first + 8 {
		x := f32(i * spacing) - scroll
		// Broken spans leave breathing room behind the action.
		if i % 5 != 2 && i % 5 != 3 {
			rl.DrawRing({x + 92, 485}, 74, 95, 180, 360, 40, stone)
			rl.DrawRectangleRec({x, 385, 185, 20}, stone)
			rl.DrawRectangleRec({x, 384, 185, 2}, {54, 93, 106, 172})
		}
		rl.DrawRectangleRec({x - 18, 377, 36, 147}, stone)
		rl.DrawRectangleRec({x - 23, 377, 46, 8}, stone)
		rl.DrawRectangleRec({x - 13, 394, 3, 116}, {30, 57, 77, 255})
		if i % 4 == 1 || i % 4 == 0 {scn_spire(x, 230 + f32((i * i * 47 + 23) % 85), stone)}
	}
	rl.DrawRectangleGradientV(0, 382, 1280, 142, {60, 146, 152, 0}, {60, 146, 152, 101})
}

// Negative space between the two prongs echoes the eclipse.
scn_spire :: proc(x, y: f32, dark: rl.Color) {
	light := rl.Color{80, 151, 155, 128}
	rl.DrawRectangleRec({x - 10, y + 45, 20, 337 - y}, dark)
	rl.DrawTriangle({x - 14, y}, {x - 17, y + 53}, {x - 3, y + 53}, dark)
	rl.DrawTriangle({x + 14, y}, {x + 3, y + 53}, {x + 17, y + 53}, dark)
	rl.DrawRing({x, y + 27}, 10, 14, 0, 360, 24, dark)
	rl.DrawRectangleRec({x - 16, y + 52, 32, 6}, dark)
	rl.DrawRectangleRec({x - 5, y + 61, 2, 44}, light)
	rl.DrawLineEx({x, y + 23}, {x, y + 31}, 2, {240, 210, 145, 125})
}

// Horizon glints narrow near the waterline and dissolve towards the player.
scn_tide :: proc(moon_x, clock: f32) {
	rl.DrawRectangleGradientV(0, 524, 1280, 196, {22, 57, 75, 255}, {5, 13, 32, 255})
	rl.DrawRectangle(0, 524, 1280, 1, {125, 202, 198, 93})
	for i in 0..<26 {
		depth := f32(i)
		wave := math.sin(clock * 0.75 + depth * 1.7)
		x := moon_x + wave * (13 + depth * 3)
		y := 527 + depth * (2 + depth * 0.13)
		w := 10 + f32((i * 23) % 54)
		rl.DrawRectangleRec({x - w / 2, y, w, 1.5}, {252, 228, 163, u8(85 - 3 * i)})
	}
	for i in 0..<44 {
		x := f32((i * i * 17 + i * 283) % 1289) + 7 * math.sin(clock * 0.6 + f32(i))
		y := f32(531 + (i * 79) % 142)
		rl.DrawRectangleRec({x, y, f32(9 + (i * 17) % 59), 1}, {100, 197, 192, 38})
	}
}
