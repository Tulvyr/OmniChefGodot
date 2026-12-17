# The 3D battle screen: clicks go through the camera to the right tile, whatever the view, and
# drive the same battle as the 2D screen.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const SCENE: String = "res://scenes/battle3d/party_battle_3d.tscn"


func after_test() -> void:
	GameDataStore.reset_shared()


## The screen in a 1280x720 view, its own test fight swapped for Hero next to a 1-HP Foe.
func _screen(foe_at: String = "F6") -> Node2D:
	var view: SubViewport = auto_free(SubViewport.new()) as SubViewport
	view.size = Vector2i(1280, 720)
	add_child(view)
	var screen: Node2D = (load(SCENE) as PackedScene).instantiate() as Node2D
	TestFight.chosen = TestFight.TABLE
	view.add_child(screen)
	screen.set("battle", KIT.battle([[KIT.hero("Hero", {"Agility": 60}), "E6"]], [[KIT.hero("Foe", {}, {"hp": 1}), foe_at]], KIT.rolls(0.99), {"ai_foes": false}))
	screen.set("_busy", false)
	screen.call("_refresh")
	(screen.get("battle") as PartyBattle).event_logged.connect(Callable(screen, "_on_event"))
	return screen


func _click(screen: Node2D, label: String) -> void:
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen.call("_center", battle.map.grid.cell_of(label)) as Vector2
	screen.call("_unhandled_input", click)


func test_every_tile_can_be_clicked_from_several_views() -> void:
	var screen: Node2D = _screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var camera: BattleCamera = screen.get("camera") as BattleCamera
	for view: Array in [[0.0, 0.0], [70.0, 20.0], [-150.0, -10.0]]:
		camera.reset()
		camera.turn_by(float(view[0]))
		camera.tilt_by(float(view[1]))
		for cell: Vector2i in battle.map.grid.all_cells():
			if battle.map.is_occupied(cell):
				continue
			var found: Vector2i = screen.call("_cell_at", screen.call("_center", cell)) as Vector2i
			# A figure in front of a tile may take the click; nothing else may.
			assert_bool(found == cell or battle.map.is_occupied(found)).override_failure_message("%s gave %s" % [cell, found]).is_true()


func test_the_board_fits_left_of_the_panel_at_the_start() -> void:
	var screen: Node2D = _screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	for label: String in ["A1", "L1", "A12", "L12"]:
		var at: Vector2 = screen.call("_center", battle.map.grid.cell_of(label)) as Vector2
		assert_bool(at.x > 10.0 and at.x < 780.0 and at.y > 60.0 and at.y < 710.0).override_failure_message("%s is at %s" % [label, at]).is_true()


func test_clicking_a_tile_moves_and_clicking_an_enemy_attacks() -> void:
	var screen: Node2D = _screen("H6")
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	_click(screen, "G6")
	assert_str(battle.map.grid.label_of(battle.cell_of(battle.fighter("hero")))).is_equal("G6")
	var figure: BattleFigure = (screen.get("board") as BattleBoard3D).figure_of(battle.fighter("hero"))
	assert_vector(figure.goal).is_equal_approx(HexWorld.top_point(battle.map, battle.map.grid.cell_of("G6")), Vector3.ONE * 0.001)
	_click(screen, "H6")
	assert_str(battle.outcome).is_equal(PartyBattle.OUTCOME_VICTORY)
	assert_bool((screen.get("board") as BattleBoard3D).figure_of(battle.fighter("foe")).left_board).is_true()


func test_the_camera_stays_within_its_limits() -> void:
	var camera: BattleCamera = auto_free(BattleCamera.new()) as BattleCamera
	for _i: int in 60:
		camera.zoom_by(1.2)
		camera.tilt_by(10.0)
		camera.slide(3.0, 3.0)
	assert_float(camera.distance).is_equal(BattleCamera.FARTHEST)
	assert_float(camera.tilt).is_equal(BattleCamera.HIGHEST_TILT)
	assert_float(camera.pivot.x).is_equal(camera.reach.x)
	camera.reset()
	assert_float(camera.distance).is_equal(BattleCamera.START_DISTANCE)
	assert_vector(camera.pivot).is_equal(Vector3.ZERO)


func test_dragging_turns_the_view_and_doesnt_count_as_a_click() -> void:
	var screen: Node2D = _screen()
	var camera: BattleCamera = screen.get("camera") as BattleCamera
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	screen.call("_unhandled_input", press)
	var drag: InputEventMouseMotion = InputEventMouseMotion.new()
	drag.relative = Vector2(100.0, 0.0)
	screen.call("_unhandled_input", drag)
	assert_float(camera.turned).is_less(0.0)
	assert_str((screen.get("battle") as PartyBattle).current().key).is_equal("hero")
