class_name GameSession
extends RefCounted
## Everything about one running game that changes during play and gets saved.
##
## The GameState autoload holds the current GameSession. Later steps add their parts here
## (characters, armies, towns, the clock), each with its own to_dict/from_dict.
## Data from res://data is never saved, only what changed, so balance changes reach old saves.

## Bump this when the save layout changes, and teach [method from_dict] to upgrade older saves.
const SAVE_VERSION: int = 1

## The number the whole game was started from.
var seed_value: int = 0
## The game's main random stream. Rules are handed this (or a stream made from a key).
var rng: GameRng = GameRng.from_seed(0)


static func create(seed_value_: int) -> GameSession:
	var session: GameSession = GameSession.new()
	session.seed_value = seed_value_
	session.rng = GameRng.from_seed(seed_value_)
	return session


func to_dict() -> Dictionary:
	return {
		"save_version": SAVE_VERSION,
		"seed": str(seed_value),
		"rng": rng.to_dict(),
	}


## Rebuild a session from [method to_dict]'s output. Returns null, with an error, for a save
## from a newer version of the game or one without a version number.
static func from_dict(data: Dictionary) -> GameSession:
	var version: int = int(data.get("save_version", 0))
	if version < 1 or version > SAVE_VERSION:
		push_error("Save version %d can't be loaded (this game reads 1 to %d)." % [version, SAVE_VERSION])
		return null
	var session: GameSession = GameSession.new()
	session.seed_value = int(str(data.get("seed", "0")))
	session.rng = GameRng.from_dict(data.get("rng", {}) as Dictionary)
	return session
