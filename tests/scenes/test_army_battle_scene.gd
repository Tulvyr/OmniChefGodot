# The army battle screen and the battle menu: Attack waits for a target (Esc cancels), clicking
# an enemy attacks it, Rally waits for a friendly regiment, and the menu offers both battles.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const SCENE: String = "res://scenes/battle/army_battle.tscn"


func after_test() -> void:
	GameDataStore.reset_shared()


## The screen (not in the tree, so the AI doesn't move) with your hero and militia next to an
## enemy militia; it's your militia's turn (your hero has waited).
func _screen() -> Node2D:
	var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
	screen.call("_build_ui")
	var a: ArmyState = ArmyState.create("a", "Yours")
	a.add_hero(KIT.hero("Lead"), ArmyState.KIND_PLAYER)
	a.add_troop(TroopState.create("militia"))
	var b: ArmyState = ArmyState.create("b", "Theirs")
	b.add_troop(TroopState.create("militia"))
	var map: HexMap = HexMap.new(HexGrid.army())
	var dice: Array[float] = [0.5, 0.9, 0.1]
	for roll: Variant in KIT.rolls(0.5):
		dice.append(float(roll))
	var battle: ArmyBattle = ArmyBattle.create(map, a, [map.grid.cell_of("J8"), map.grid.cell_of("J10")], b,
		[map.grid.cell_of("J11")], GameRng.scripted(dice), {"ai_b": false})
	if battle.current().key == "lead":
		battle.wait()  # your hero goes first, then your regiments
	screen.set("battle", battle)
	return screen


func _click(screen: Node2D, label: String) -> void:
	var battle: ArmyBattle = screen.get("battle") as ArmyBattle
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen.call("_center", battle.map.grid.cell_of(label)) as Vector2
	screen.call("_unhandled_input", click)


func test_attack_waits_for_a_target_and_esc_cancels() -> void:
	var screen: Node2D = _screen()
	var battle: ArmyBattle = screen.get("battle") as ArmyBattle
	screen.call("_on_button", "attack")
	assert_str(str(screen.get("mode"))).is_equal("attack")
	assert_int(battle.fighter("militia_2").soldiers()).is_equal(80)
	var escape: InputEventKey = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	screen.call("_unhandled_input", escape)
	assert_str(str(screen.get("mode"))).is_equal("")
	_click(screen, "J11")
	assert_int(battle.fighter("militia_2").soldiers()).is_less(80)


func test_rally_waits_for_a_friendly_regiment() -> void:
	var screen: Node2D = _screen()
	var battle: ArmyBattle = screen.get("battle") as ArmyBattle
	_click(screen, "J11")  # your militia attacks and takes a hit back
	battle.wait()          # the enemy militia
	assert_str(battle.current().key).is_equal("lead")
	screen.call("_on_button", "rally")
	assert_str(str(screen.get("mode"))).is_equal("rally")
	var before: int = battle.fighter("militia").soldiers()
	_click(screen, "J10")
	assert_int(battle.fighter("militia").soldiers()).is_greater(before)


func test_the_menu_offers_both_battles() -> void:
	var menu: Control = auto_free((load("res://scenes/battle/battle_menu.tscn") as PackedScene).instantiate()) as Control
	menu.call("_ready")
	var texts: Array = []
	for button: Node in menu.find_children("*", "Button", true, false):
		texts.append((button as Button).text)
	assert_array(texts).contains(["Party fight (12×12)", "Army battle (26×26)"])
	assert_str(ProjectSettings.get_setting("application/run/main_scene")).is_equal("res://scenes/battle/battle_menu.tscn")
