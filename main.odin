package main

import game "src/game"

// The root is an executable entry only; it owns no game state or UI.
main :: proc() {
	game.Run_App()
}
