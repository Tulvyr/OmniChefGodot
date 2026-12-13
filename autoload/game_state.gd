extends Node
## Always-on helper: the game being played right now, as a GameSession.
##
## Reach it from anywhere as GameState.session. Starting or loading a game replaces the session
## and announces it on the EventBus.

var session: GameSession = GameSession.create(0)


## Start a fresh game from [param seed_value]. The same seed and the same choices replay the same.
func new_game(seed_value: int) -> void:
	session = GameSession.create(seed_value)
	EventBus.game_started.emit()


## Replace the current game with a saved one. Returns false if the save can't be read.
func load_game(data: Dictionary) -> bool:
	var loaded: GameSession = GameSession.from_dict(data)
	if loaded == null:
		return false
	session = loaded
	EventBus.game_loaded.emit()
	return true
