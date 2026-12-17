class_name GameSession
extends RefCounted
## Everything about one running game that changes during play and gets saved.
##
## The GameState autoload holds the current GameSession. Later steps add their parts here
## (characters, armies, towns, the clock), each with its own to_dict/from_dict.
## Data from res://data is never saved, only what changed, so balance changes reach old saves.

## Bump this when the save layout changes, and teach [method from_dict] to upgrade older saves.
const SAVE_VERSION: int = 2
## The oldest save that still loads. Version 1 had the old classes; those saves are wiped.
const OLDEST_VERSION: int = 2

## The number the whole game was started from.
var seed_value: int = 0
## The game's main random stream. Rules are handed this (or a stream made from a key).
var rng: GameRng = GameRng.from_seed(0)
## Every character in the game (player, Adventurers, Champions), by character_id.
var characters: Dictionary = {}
var _next_character_number: int = 1


static func create(seed_value_: int) -> GameSession:
	var session: GameSession = GameSession.new()
	session.seed_value = seed_value_
	session.rng = GameRng.from_seed(seed_value_)
	return session


## Give [param character] an id (if it has none) and add it to the game. Returns the id.
func add_character(character: CharacterState) -> String:
	if character.character_id.is_empty() or characters.has(character.character_id):
		while characters.has("char_%d" % _next_character_number):
			_next_character_number += 1
		character.character_id = "char_%d" % _next_character_number
		_next_character_number += 1
	characters[character.character_id] = character
	return character.character_id


func get_character(character_id: String) -> CharacterState:
	return characters.get(character_id) as CharacterState


func to_dict() -> Dictionary:
	var saved_characters: Array = []
	for id: String in characters:
		saved_characters.append((characters[id] as CharacterState).to_dict())
	return {
		"save_version": SAVE_VERSION,
		"seed": str(seed_value),
		"rng": rng.to_dict(),
		"characters": saved_characters,
		"next_character_number": _next_character_number,
	}


## Rebuild a session from [method to_dict]'s output. Returns null, with an error, for a save
## from a newer version of the game, one that is too old, or one without a version number.
static func from_dict(data: Dictionary) -> GameSession:
	var version: int = int(data.get("save_version", 0))
	if version < OLDEST_VERSION or version > SAVE_VERSION:
		push_error("Save version %d can't be loaded (this game reads %d to %d)." % [version, OLDEST_VERSION, SAVE_VERSION])
		return null
	var session: GameSession = GameSession.new()
	session.seed_value = int(str(data.get("seed", "0")))
	session.rng = GameRng.from_dict(data.get("rng", {}) as Dictionary)
	for entry: Variant in data.get("characters", []):
		var character: CharacterState = CharacterState.from_dict(entry as Dictionary)
		session.characters[character.character_id] = character
	session._next_character_number = maxi(1, int(data.get("next_character_number", 1)))
	return session
