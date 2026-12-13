# The world map screen: it paints the map, a click plans a way and a second click sets off, End
# Turn moves the day on, a meeting shows the battle panel with the preview and Auto-resolve
# settles it, Fight hands the same armies and seed to the army battle screen, and the menu offers
# a new world.
extends GdUnitTestSuite

const SCENE: String = "res://scenes/world/world_map.tscn"
const BATTLE_SCENE: String = "res://scenes/battle/army_battle.tscn"
const MENU_SCENE: String = "res://scenes/battle/battle_menu.tscn"


func after_test() -> void:
	WorldSession.world = null
	WorldSession.battle = {}
	GameDataStore.reset_shared()


func _screen(seed_value: int = 21) -> Node2D:
	assert_bool(WorldSession.start_new(seed_value, "small")).is_true()
	var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
	add_child(screen)
	return screen


## A land hex [param gap] hexes or so from [param walker] that it can reach.
func _reachable(world: WorldState, walker: WorldMover, gap: int) -> Vector2i:
	for index: int in world.map.within(world.map.index_of(walker.cell), gap):
		var cell: Vector2i = world.map.cell_of(index)
		if HexGrid.distance(cell, walker.cell) == gap and world.mover_at(cell) == null \
				and not WorldTravel.find_path(world.map, walker, cell, world._blocked_for(walker)).is_empty():
			return cell
	return walker.cell


## Walk the army next to the nearest warband and end days until they meet.
func _meet(world: WorldState) -> void:
	var army: WorldMover = world.mover("army_1")
	var nearest: WorldMover = null
	for each: WorldMover in world.movers:
		if not each.is_player() and (nearest == null or HexGrid.distance(each.cell, army.cell) < HexGrid.distance(nearest.cell, army.cell)):
			nearest = each
	for index: int in world.map.within(world.map.index_of(nearest.cell), 1):
		var cell: Vector2i = world.map.cell_of(index)
		if cell != nearest.cell and world.mover_at(cell) == null and not WorldTravel.find_path(world.map, army, cell, world._blocked_for(army)).is_empty():
			world.set_destination("army_1", cell)
			break
	for _day: int in 40:
		if not world.encounter.is_empty():
			return
		world.end_turn()


func test_the_map_is_painted_with_your_army_selected() -> void:
	var screen: Node2D = _screen()
	var world: WorldState = WorldSession.world
	var terrain: TileMapLayer = screen.get("_terrain") as TileMapLayer
	assert_int(terrain.get_used_cells().size()).is_equal(world.map.count())
	assert_str(str(screen.get("_selected_id"))).is_equal("army_1")
	var fog: TileMapLayer = screen.get("_fog") as TileMapLayer
	assert_int(fog.get_cell_source_id(world.mover("army_1").cell)).is_equal(-1)


func test_click_plans_and_a_second_click_sets_off_then_end_turn() -> void:
	var screen: Node2D = _screen()
	var world: WorldState = WorldSession.world
	var party: WorldMover = world.mover("party_1")
	screen.call("_click_cell", party.cell)
	assert_str(str(screen.get("_selected_id"))).is_equal("party_1")
	var goal: Vector2i = _reachable(world, party, 9)
	screen.call("_click_cell", goal)
	assert_array(screen.get("_plan_path") as Array).is_not_empty()
	assert_that(party.cell).is_equal(world.mover("party_1").cell)
	var start: Vector2i = party.cell
	screen.call("_click_cell", goal)
	assert_that(party.cell).is_not_equal(start)
	screen.call("_on_button", "end")
	assert_int(world.day()).is_equal(2)


func test_a_meeting_shows_the_preview_and_auto_resolve_settles_it() -> void:
	var screen: Node2D = _screen(22)
	var world: WorldState = WorldSession.world
	_meet(world)
	assert_dict(world.encounter).is_not_empty()
	screen.call("_refresh")
	var panel: PanelContainer = screen.get("_battle_panel") as PanelContainer
	assert_bool(panel.visible).is_true()
	var preview: Dictionary = world.encounter["preview"]
	var shown: String = (screen.get("_battle_text") as Label).text
	assert_str(shown).contains(str((preview["player"] as Array)[0]))
	screen.call("_on_button", "auto")
	assert_dict(world.encounter).is_empty()
	assert_bool(panel.visible).is_false()


func test_fight_hands_the_same_armies_and_seed_to_the_battle_screen() -> void:
	assert_bool(WorldSession.start_new(22, "small")).is_true()
	var world: WorldState = WorldSession.world
	_meet(world)
	var seed_value: int = int(world.encounter["seed"])
	assert_bool(WorldSession.fight()).is_true()
	var battle_screen: Node2D = auto_free((load(BATTLE_SCENE) as PackedScene).instantiate()) as Node2D
	battle_screen.call("_build_ui")
	battle_screen.call("_start_from_world")
	var battle: ArmyBattle = battle_screen.get("battle") as ArmyBattle
	assert_object(battle).is_not_null()
	assert_object(battle.army_of(ArmyBattle.SIDE_A)).is_same(world.mover("army_1").army)
	assert_int(int(battle_screen.get("seed_value"))).is_equal(seed_value)
	# Finishing it settles the meeting on the map.
	var settled: ActionResult = WorldSession.finish_battle(ArmyBattle.OUTCOME_RETREATED)
	assert_bool(settled.ok).is_true()
	assert_dict(world.encounter).is_empty()


func test_the_menu_offers_a_new_world() -> void:
	var menu: Control = auto_free((load(MENU_SCENE) as PackedScene).instantiate()) as Control
	add_child(menu)
	assert_object(menu.find_child("WorldButton", true, false)).is_not_null()
