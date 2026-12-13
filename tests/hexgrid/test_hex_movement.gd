# Movement: speed, terrain cost, blocking, allies, enemies and zone of control.
extends GdUnitTestSuite


func _map() -> HexMap:
	return HexMap.new(HexGrid.party())


func _cell(map: HexMap, label: String) -> Vector2i:
	return map.grid.cell_of(label)


func _labels(map: HexMap, cells: Array) -> Array[String]:
	var result: Array[String] = []
	for cell: Vector2i in cells:
		result.append(map.grid.label_of(cell))
	result.sort()
	return result


func test_default_speed_is_one_tile() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "C3")
	assert_int(HexMovement.default_speed()).is_equal(1)
	var reach: Dictionary = HexMovement.reachable(map, "hero")
	assert_array(_labels(map, reach.keys())).is_equal(["B2", "B3", "B4", "C2", "C4", "D3"])
	for cell: Vector2i in reach:
		assert_int(int(reach[cell])).is_equal(1)


func test_speed_widens_the_reach() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "F6")
	assert_int(HexMovement.reachable(map, "hero", 2).size()).is_equal(18)
	assert_int(HexMovement.reachable(map, "hero", 3).size()).is_equal(36)
	assert_int(HexMovement.reachable(map, "hero", 0).size()).is_equal(0)


func test_path_goes_through_neighbours() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "A1")
	var path: Array[Vector2i] = HexMovement.path_to(map, "hero", _cell(map, "D1"), 3)
	assert_array(_labels(map, path)).is_equal(["B1", "C1", "D1"])
	assert_array(HexMovement.path_to(map, "hero", _cell(map, "E1"), 3)).is_empty()


func test_rough_ground_costs_two() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "A3")
	map.set_terrain_at("B3", "rough")
	assert_int(HexMovement.cost_to(map, "hero", _cell(map, "B3"), 3)).is_equal(2)
	# Around the rough tile is as cheap as through it: C3 costs 3 either way.
	assert_int(HexMovement.cost_to(map, "hero", _cell(map, "C3"), 3)).is_equal(3)
	map.set_terrain_at("A2", "rough")
	map.set_terrain_at("A4", "rough")
	# With every way out rough, 2 points reach only the rough neighbours.
	var reach: Dictionary = HexMovement.reachable(map, "hero", 2)
	assert_bool(reach.has(_cell(map, "C3"))).is_false()


func test_a_fresh_unit_can_always_take_one_step() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "C3")
	map.set_terrain_at("D3", "rough")
	assert_bool(HexMovement.reachable(map, "hero", 1, true).has(_cell(map, "D3"))).is_true()
	# Having already moved this turn, 1 point isn't enough for rough ground.
	assert_bool(HexMovement.reachable(map, "hero", 1, false).has(_cell(map, "D3"))).is_false()
	# The free step is only the first step: nothing beyond the rough tile.
	assert_bool(HexMovement.reachable(map, "hero", 1, true).has(_cell(map, "E3"))).is_false()


func test_blocking_tiles_force_a_detour() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "A5")
	for label: String in ["B3", "B4", "B5", "B6", "B7"]:
		map.set_terrain_at(label, "blocking")
	assert_bool(HexMovement.reachable(map, "hero", 2).has(_cell(map, "B5"))).is_false()
	assert_bool(HexMovement.reachable(map, "hero", 2).has(_cell(map, "C5"))).is_false()
	var path: Array[Vector2i] = HexMovement.path_to(map, "hero", _cell(map, "C5"), 10)
	assert_int(path.size()).is_greater(2)
	for cell: Vector2i in path:
		assert_bool(map.is_passable(cell)).is_true()
	assert_str(HexMovement.move_problem(map, "hero", _cell(map, "B5"), 3)).contains("blocked")


func test_allies_can_be_walked_through_but_not_stood_on() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "A3")
	map.place_at("ally", "party", "B3")
	assert_bool(HexMovement.reachable(map, "hero", 2).has(_cell(map, "B3"))).is_false()
	assert_bool(HexMovement.reachable(map, "hero", 2).has(_cell(map, "C3"))).is_true()
	assert_str(HexMovement.move_problem(map, "hero", _cell(map, "B3"), 2)).contains("taken by ally")


func test_enemies_block_the_way() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "A1")
	map.place_at("goblin", "enemy", "B1")
	map.place_at("orc", "enemy", "A2")
	# A1's only neighbours are enemies, so the hero can't move at all.
	assert_int(HexMovement.reachable(map, "hero", 5).size()).is_equal(0)


func test_zone_of_control_ends_movement() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "B6")
	map.place_at("goblin", "enemy", "F6")
	var reach: Dictionary = HexMovement.reachable(map, "hero", 3)
	# E6 is next to the goblin: the hero can step in but goes no further.
	assert_bool(reach.has(_cell(map, "E6"))).is_true()
	assert_bool(reach.has(_cell(map, "G6"))).is_false()
	# A long way round to G6 avoids every tile next to the goblin until the last step.
	var path: Array[Vector2i] = HexMovement.path_to(map, "hero", _cell(map, "G6"), 12)
	assert_bool(path.is_empty()).is_false()
	for i: int in path.size() - 1:
		assert_bool(map.next_to_enemy(path[i], "party")).is_false()
	assert_int(HexMovement.cost_to(map, "hero", _cell(map, "G6"), 12)).is_greater(HexGrid.distance(_cell(map, "B6"), _cell(map, "G6")))


func test_a_unit_can_walk_out_of_an_enemy_zone() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "E6")
	map.place_at("goblin", "enemy", "F6")
	var reach: Dictionary = HexMovement.reachable(map, "hero", 2)
	assert_bool(reach.has(_cell(map, "C6"))).is_true()


func test_army_grid_paths_work_corner_to_corner() -> void:
	var map: HexMap = HexMap.new(HexGrid.army())
	map.place_at("troop", "red", "A1")
	var path: Array[Vector2i] = HexMovement.path_to(map, "troop", map.grid.cell_of("Z26"), 100)
	assert_int(path.size()).is_equal(HexGrid.distance(Vector2i(0, 0), Vector2i(25, 25)))
	assert_str(map.grid.label_of(path[path.size() - 1])).is_equal("Z26")
