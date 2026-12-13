# The battle screen's Attack button: it always waits for you to click a target, even when only
# one enemy is in reach, and Esc cancels it. Clicking an enemy directly still attacks at once.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const SCENE: String = "res://scenes/battle/party_battle.tscn"


func after_test() -> void:
	GameDataStore.reset_shared()


## The screen (not added to the tree, so no AI turns run) showing Hero next to a 1-HP Foe.
func _screen(foe_at: String = "F6") -> Node2D:
	var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
	screen.call("_build_ui")
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 5})
	var foe: CharacterState = KIT.hero("Foe", {}, {"hp": 1})
	screen.set("battle", KIT.battle([[hero, "E6"]], [[foe, foe_at]], KIT.rolls(0.99)))
	return screen


func _click(screen: Node2D, label: String) -> void:
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen.call("_center", battle.map.grid.cell_of(label)) as Vector2
	screen.call("_unhandled_input", click)


func _press_escape(screen: Node2D) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	screen.call("_unhandled_input", key)


func test_attack_waits_for_a_target_even_with_one_enemy_in_reach() -> void:
	var screen: Node2D = _screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var before: int = battle.events.size()
	screen.call("_on_button", "attack")
	assert_str(str(screen.get("mode"))).is_equal("attack")
	assert_int(battle.events.size()).is_equal(before)
	assert_int(battle.fighter("foe").hp()).is_equal(1)
	_press_escape(screen)
	assert_str(str(screen.get("mode"))).is_equal("")
	screen.call("_on_button", "attack")
	_click(screen, "F6")
	assert_str(battle.outcome).is_equal(PartyBattle.OUTCOME_VICTORY)


func test_attack_mode_ignores_clicks_on_empty_tiles() -> void:
	var screen: Node2D = _screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	screen.call("_on_button", "attack")
	_click(screen, "D6")
	assert_str(battle.map.grid.label_of(battle.cell_of(battle.fighter("hero")))).is_equal("E6")
	assert_str(str(screen.get("mode"))).is_equal("attack")


func test_attack_with_no_enemy_in_reach_stays_out_of_target_mode() -> void:
	var screen: Node2D = _screen("J6")
	screen.call("_on_button", "attack")
	assert_str(str(screen.get("mode"))).is_equal("")


func test_clicking_an_enemy_directly_still_attacks() -> void:
	var screen: Node2D = _screen()
	_click(screen, "F6")
	assert_str((screen.get("battle") as PartyBattle).outcome).is_equal(PartyBattle.OUTCOME_VICTORY)
