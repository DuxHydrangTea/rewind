package game

import geometry "../geometry"

hitbox :: proc(b:Rect) -> geometry.Box {
	return {b.x,b.y,b.width,b.height}
}
