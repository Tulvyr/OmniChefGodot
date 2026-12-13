class_name WorldSession
extends RefCounted
## Keeps the world being played while the game switches screens (world map → army battle → back).
## Saving it to disk comes with step 10.

## The world on the map now, or null before one is made.
static var world: WorldState = null
## A battle the world map sent to the battle screen: {"player": id, "enemy": id, "seed": int};
## {} when the battle screen was opened from the menu.
static var battle: Dictionary = {}


## Make a new world and keep it. Returns false (with messages in [param errors]) if it fails.
static func start_new(seed_value: int, size_name: String = "", errors: Array = []) -> bool:
	var made: WorldState = WorldState.create(seed_value, size_name, errors)
	if made == null:
		return false
	world = made
	battle = {}
	return true


## Send the waiting encounter to the battle screen (you chose Fight).
static func fight() -> bool:
	if world == null or world.encounter.is_empty():
		return false
	battle = {"player": world.encounter["player"], "enemy": world.encounter["enemy"], "seed": world.encounter["seed"]}
	return true


## The battle screen is done: settle the battle on the map. Returns what happened.
static func finish_battle(outcome: String) -> ActionResult:
	battle = {}
	if world == null:
		return ActionResult.failure("There's no world to go back to.")
	return world.after_battle(outcome)
