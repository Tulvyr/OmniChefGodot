# Melee and ranged reach, and line of sight.
extends GdUnitTestSuite


func _map() -> HexMap:
	return HexMap.new(HexGrid.party())


func _cell(map: HexMap, label: String) -> Vector2i:
	return map.grid.cell_of(label)


func test_melee_reaches_neighbouring_tiles_only() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "C3")
	map.place_at("goblin", "enemy", "D3")
	map.place_at("orc", "enemy", "E3")
	assert_bool(HexReach.can_attack(map, "hero", "goblin", HexReach.MELEE)).is_true()
	assert_str(HexReach.attack_problem(map, "hero", "orc", HexReach.MELEE)).contains("too far")
	assert_array(Array(HexReach.targets(map, "hero", HexReach.MELEE))).is_equal(["goblin"])


func test_ranged_reaches_four_tiles() -> void:
	var map: HexMap = _map()
	map.place_at("archer", "party", "A6")
	map.place_at("near", "enemy", "B6")
	map.place_at("four", "enemy", "E6")
	map.place_at("five", "enemy", "F6")
	assert_bool(HexReach.can_attack(map, "archer", "near", HexReach.RANGED)).is_true()
	assert_bool(HexReach.can_attack(map, "archer", "four", HexReach.RANGED)).is_true()
	assert_str(HexReach.attack_problem(map, "archer", "five", HexReach.RANGED)).contains("5 tiles away")
	assert_array(Array(HexReach.targets(map, "archer", HexReach.RANGED))).is_equal(["four", "near"])


func test_blocking_terrain_blocks_ranged_but_units_do_not() -> void:
	var map: HexMap = _map()
	map.place_at("archer", "party", "A3")
	map.place_at("goblin", "enemy", "E3")
	map.place_at("ally", "party", "B3")
	map.place_at("orc", "enemy", "C3")
	assert_bool(HexReach.can_attack(map, "archer", "goblin", HexReach.RANGED)).is_true()
	map.remove("orc")
	map.set_terrain_at("D3", "blocking")
	assert_str(HexReach.attack_problem(map, "archer", "goblin", HexReach.RANGED)).contains("can't see")
	# Rough ground doesn't block sight.
	map.set_terrain_at("D3", "rough")
	assert_bool(HexReach.can_attack(map, "archer", "goblin", HexReach.RANGED)).is_true()


func test_a_line_along_an_edge_is_clear_if_either_side_is() -> void:
	var map: HexMap = _map()
	var a1: Vector2i = _cell(map, "A1")
	var b2: Vector2i = _cell(map, "B2")
	map.set_terrain_at("A2", "blocking")
	assert_bool(HexReach.has_line_of_sight(map, a1, b2)).is_true()
	map.set_terrain_at("B1", "blocking")
	assert_bool(HexReach.has_line_of_sight(map, a1, b2)).is_false()


func test_line_of_sight_works_both_ways() -> void:
	var map: HexMap = _map()
	for label: String in ["C3", "F4", "E7", "H6", "D9", "I10", "B6"]:
		map.set_terrain_at(label, "blocking")
	var cells: Array[Vector2i] = map.grid.all_cells()
	for a: Vector2i in cells:
		for b: Vector2i in map.grid.cells_within(a, 4):
			assert_bool(HexReach.has_line_of_sight(map, a, b)).is_equal(HexReach.has_line_of_sight(map, b, a))


func test_the_ends_of_the_line_do_not_block() -> void:
	var map: HexMap = _map()
	map.set_terrain_at("A1", "blocking")
	map.set_terrain_at("C1", "blocking")
	assert_bool(HexReach.has_line_of_sight(map, _cell(map, "A1"), _cell(map, "C1"))).is_true()


func test_only_enemies_can_be_attacked() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "C3")
	map.place_at("ally", "party", "D3")
	assert_str(HexReach.attack_problem(map, "hero", "ally", HexReach.MELEE)).contains("same side")
	assert_str(HexReach.attack_problem(map, "hero", "hero", HexReach.MELEE)).contains("itself")
	assert_str(HexReach.attack_problem(map, "hero", "ghost", HexReach.MELEE)).contains("isn't on the map")
	assert_str(HexReach.attack_problem(map, "hero", "ally", "magic")).contains("isn't an attack kind")
	assert_int(HexReach.targets(map, "hero", HexReach.MELEE).size()).is_equal(0)
