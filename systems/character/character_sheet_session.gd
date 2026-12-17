class_name CharacterSheetSession
extends RefCounted
## Whom the character sheet shows and where its Back button goes. A screen that opens the sheet
## calls [method show_characters] and then changes to [constant SCENE].

const SCENE: String = "res://scenes/character/character_sheet.tscn"
const MENU_SCENE: String = "res://scenes/battle/battle_menu.tscn"
const TEST_TABLE: String = "rpg/test_character"

static var characters: Array[CharacterState] = []
static var back_scene: String = MENU_SCENE
## The test menu's hero. It keeps its levels and choices until the game is closed.
static var _test_character: CharacterState = null


static func show_characters(shown: Array[CharacterState], back: String) -> void:
	characters = shown
	back_scene = back


static func show_test_character(back: String = MENU_SCENE) -> void:
	if _test_character == null:
		_test_character = make_test_character()
	var shown: Array[CharacterState] = []
	if _test_character != null:
		shown.append(_test_character)
	show_characters(shown, back)


## The level 1 hero from data/rpg/test_character.json.
static func make_test_character(errors: Array[String] = []) -> CharacterState:
	var data: GameDataStore = GameDataStore.shared()
	var rng: GameRng = GameRng.from_seed(data.int_value(TEST_TABLE, "SEED"))
	var hero: CharacterState = TestFight.make_hero(data.dict_value(TEST_TABLE, "CHARACTER"), rng, errors)
	if hero != null:
		for word: String in data.string_list(TEST_TABLE, "TRUE_WORDS"):
			hero.learn_true_word(word)
	return hero


## Forget everything (for tests).
static func reset() -> void:
	characters = []
	back_scene = MENU_SCENE
	_test_character = null
