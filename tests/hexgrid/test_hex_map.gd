# Terrain and occupants on a hex map.
extends GdUnitTestSuite


func _map() -> HexMap:
	return HexMap.new(HexGrid.party())


func test_terrain_comes_from_data() -> void:
	var map: HexMap = _map()
	var c4: Vector2i = map.grid.cell_of("C4")
	assert_str(map.terrain_at(c4)).is_equal("open")
	assert_int(map.move_cost(c4)).is_equal(1)
	assert_bool(map.set_terrain_at("C4", "rough").ok).is_true()
	assert_int(map.move_cost(c4)).is_equal(2)
	assert_bool(map.is_passable(c4)).is_true()
	assert_bool(map.blocks_sight(c4)).is_false()
	assert_bool(map.set_terrain_at("D4", "blocking").ok).is_true()
	assert_bool(map.is_passable(map.grid.cell_of("D4"))).is_false()
	assert_bool(map.blocks_sight(map.grid.cell_of("D4"))).is_true()
	assert_bool(map.set_terrain_at("C4", "open").ok).is_true()
	assert_int(map.move_cost(c4)).is_equal(1)


func test_bad_terrain_requests_are_refused() -> void:
	var map: HexMap = _map()
	assert_bool(map.set_terrain_at("C4", "lava").ok).is_false()
	assert_bool(map.set_terrain_at("M14", "rough").ok).is_false()
	map.place_at("hero", "party", "B2")
	var result: ActionResult = map.set_terrain_at("B2", "blocking")
	assert_bool(result.ok).is_false()
	assert_str(result.message).contains("occupied")


func test_one_occupant_per_tile() -> void:
	var map: HexMap = _map()
	assert_bool(map.place_at("hero", "party", "A1").ok).is_true()
	var taken: ActionResult = map.place_at("goblin", "enemy", "A1")
	assert_bool(taken.ok).is_false()
	assert_str(taken.message).contains("already taken by hero")
	assert_bool(map.place_at("hero", "party", "B1").ok).is_false()  # already on the map
	assert_bool(map.place_at("ghost", "enemy", "M14").ok).is_false()
	map.set_terrain_at("C1", "blocking")
	assert_bool(map.place_at("goblin", "enemy", "C1").ok).is_false()
	assert_bool(map.place_at("", "enemy", "D1").ok).is_false()
	assert_str(map.occupant_at(map.grid.cell_of("A1"))).is_equal("hero")
	assert_that(map.cell_of("hero")).is_equal(Vector2i(0, 0))
	assert_that(map.cell_of("nobody")).is_equal(HexGrid.NO_CELL)


func test_relocate_and_remove() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "A1")
	map.place_at("goblin", "enemy", "B1")
	assert_bool(map.relocate("hero", map.grid.cell_of("B1")).ok).is_false()
	assert_bool(map.relocate("hero", map.grid.cell_of("E5")).ok).is_true()
	assert_bool(map.is_occupied(map.grid.cell_of("A1"))).is_false()
	assert_str(map.occupant_at(map.grid.cell_of("E5"))).is_equal("hero")
	assert_bool(map.remove("goblin").ok).is_true()
	assert_bool(map.remove("goblin").ok).is_false()
	assert_bool(map.is_occupied(map.grid.cell_of("B1"))).is_false()
	assert_array(Array(map.occupant_ids())).is_equal(["hero"])


func test_teams_and_zone_of_control() -> void:
	var map: HexMap = _map()
	map.place_at("hero", "party", "C3")
	map.place_at("ally", "party", "D3")
	map.place_at("goblin", "enemy", "F3")
	assert_bool(map.are_enemies("hero", "goblin")).is_true()
	assert_bool(map.are_enemies("hero", "ally")).is_false()
	assert_bool(map.next_to_enemy(map.grid.cell_of("E3"), "party")).is_true()
	assert_bool(map.next_to_enemy(map.grid.cell_of("D3"), "party")).is_false()
	assert_bool(map.next_to_enemy(map.grid.cell_of("D3"), "enemy")).is_true()


func test_map_save_round_trip() -> void:
	var map: HexMap = HexMap.new(HexGrid.army())
	map.set_terrain_at("Q13", "rough")
	map.set_terrain_at("Z26", "blocking")
	map.place_at("troop_1", "red", "A1")
	map.place_at("troop_2", "blue", "M14")
	var data: Dictionary = JSON.parse_string(JSON.stringify(map.to_dict())) as Dictionary
	assert_dict(data["terrain"] as Dictionary).is_equal({"Q13": "rough", "Z26": "blocking"})
	var errors: Array[String] = []
	var loaded: HexMap = HexMap.from_dict(data, errors)
	assert_array(errors).is_empty()
	assert_that(loaded.to_dict()).is_equal(map.to_dict())
	assert_str(loaded.terrain_at(loaded.grid.cell_of("Q13"))).is_equal("rough")
	assert_str(loaded.team_of("troop_2")).is_equal("blue")


func test_broken_map_save_is_refused() -> void:
	var errors: Array[String] = []
	var data: Dictionary = {"columns": 12, "rows": 12, "terrain": {"B2": "blocking"},
		"occupants": {"a": {"cell": "B2", "team": "x"}, "b": {"cell": "M14", "team": "y"}}}
	assert_object(HexMap.from_dict(data, errors)).is_null()
	assert_int(errors.size()).is_equal(2)
