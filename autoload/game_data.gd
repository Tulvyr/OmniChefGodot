extends Node
## Always-on helper: the game's data from res://data, loaded and checked once when the game starts.
##
## Reach it from anywhere as GameData.store. Rules code uses GameDataStore.shared(), which is the
## same object, so the rules also work in tests that run without autoloads.

var store: GameDataStore


func _ready() -> void:
	store = GameDataStore.shared()
	if store.is_ok():
		print("Game data loaded: %d files." % store.table_names().size())
	else:
		push_error("Game data has %d problem(s); see the errors above." % store.errors.size())
	for problem: String in ClassPathValidator.check_store(store).errors:
		push_error("Class path data: " + problem)
