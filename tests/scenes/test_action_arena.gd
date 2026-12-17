# The real-time arena, played for a moment at a time: weapons hit what they touch and nothing
# else, goblins come to you, and the lock picks and changes targets.
extends GdUnitTestSuite

const SCENE: String = "res://scenes/action/action_arena.tscn"


func after_test() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameDataStore.reset_shared()


func _arena() -> Node3D:
	var arena: Node3D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node3D
	add_child(arena)
	arena.call("start", 11)
	return arena


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().physics_frame


func _enemies(arena: Node3D) -> Array[ActionBody]:
	return arena.get("enemies") as Array[ActionBody]


func test_a_swing_hits_the_goblin_in_front_and_not_the_one_behind() -> void:
	var arena: Node3D = _arena()
	var hero: ActionBody = arena.get("hero") as ActionBody
	var front: ActionBody = _enemies(arena)[2]
	var behind: ActionBody = _enemies(arena)[1]
	front.global_position = hero.global_position + Vector3(0.0, 0.0, -1.7)
	behind.global_position = hero.global_position + Vector3(0.0, 0.0, 1.9)
	await _frames(2)
	hero.fighter.ask("light")
	await _frames(30)
	assert_int(front.fighter.unit.hp()).is_less(front.fighter.unit.max_hp())
	assert_int(behind.fighter.unit.hp()).is_equal(behind.fighter.unit.max_hp())


func test_goblins_come_to_you_and_fight() -> void:
	var arena: Node3D = _arena()
	var hero: ActionBody = arena.get("hero") as ActionBody
	for _i: int in 60 * 15:
		await get_tree().physics_frame
		if hero.fighter.unit.hp() < hero.fighter.unit.max_hp():
			break
	assert_int(hero.fighter.unit.hp()).is_less(hero.fighter.unit.max_hp())


func test_a_roll_goes_its_full_distance() -> void:
	var arena: Node3D = _arena()
	var hero: ActionBody = arena.get("hero") as ActionBody
	var from: Vector3 = hero.global_position
	hero.fighter.ask("roll")
	await _frames(45)
	assert_float(hero.global_position.distance_to(from)).is_equal_approx(ActionFighter._rule("ROLL", "distance"), 0.35)


func test_the_lock_takes_the_enemy_ahead_and_moves_on() -> void:
	var arena: Node3D = _arena()
	arena.call("toggle_lock")
	var first: ActionBody = arena.get("locked") as ActionBody
	assert_object(first).is_not_null()
	arena.call("switch_target", 1)
	assert_object(arena.get("locked")).is_not_same(first)
	arena.call("switch_target", -1)
	assert_object(arena.get("locked")).is_same(first)
	first.fighter.die()
	await _frames(3)
	assert_object(arena.get("locked")).is_not_null()
	assert_object(arena.get("locked")).is_not_same(first)


func test_the_testing_panel_changes_the_hero_on_the_spot() -> void:
	var arena: Node3D = _arena()
	arena.call("set_paused", true)
	var tester: ActionStatTester = arena.find_child("ActionStatTester", true, false) as ActionStatTester
	assert_bool(tester.visible).is_true()
	var at: Vector3 = (arena.get("hero") as ActionBody).global_position
	(tester.find_child("Agility", true, false) as HSlider).value = 60.0
	var hero: ActionBody = arena.get("hero") as ActionBody
	assert_int(hero.fighter.unit.stat("Agility")).is_equal(60)
	assert_float(hero.fighter.swing_speed()).is_equal_approx(1.3, 0.001)
	assert_vector(hero.global_position).is_equal_approx(at, Vector3.ONE * 0.01)
	var weapons: OptionButton = tester.find_child("Weapon", true, false) as OptionButton
	weapons.select(3)
	weapons.item_selected.emit(3)
	hero = arena.get("hero") as ActionBody
	assert_str(hero.fighter.unit.weapon().weapon_type).is_equal("Greatsword")
	assert_object(hero.fighter.unit.shield()).is_null()
	arena.call("start", 12)
	assert_int((arena.get("hero") as ActionBody).fighter.unit.stat("Agility")).is_equal(60)


func test_without_the_editor_there_is_no_testing_panel() -> void:
	var arena: Node3D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node3D
	arena.set("testing_tools", false)
	add_child(arena)
	assert_object(arena.find_child("ActionStatTester", true, false)).is_null()
	assert_bool(ActionStatTester.available()).is_equal(OS.has_feature("editor"))
