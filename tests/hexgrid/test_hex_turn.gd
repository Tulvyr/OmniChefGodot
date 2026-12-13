# One unit's turn: move, then attack; attacking ends the turn.
extends GdUnitTestSuite


func _map() -> HexMap:
	var map: HexMap = HexMap.new(HexGrid.party())
	map.place_at("hero", "party", "B6")
	map.place_at("goblin", "enemy", "F6")
	return map


func test_move_then_attack() -> void:
	var map: HexMap = _map()
	var turn: HexTurn = HexTurn.begin("hero", 3)
	var moved: ActionResult = turn.move_to_label(map, "E6")
	assert_bool(moved.ok).is_true()
	assert_array(Array(moved.details["path"] as PackedStringArray)).is_equal(["C6", "D6", "E6"])
	assert_str(map.grid.label_of(map.cell_of("hero"))).is_equal("E6")
	var hit: ActionResult = turn.attack(map, "goblin", HexReach.MELEE)
	assert_bool(hit.ok).is_true()
	assert_dict(hit.details).is_equal({"attacker": "hero", "target": "goblin", "kind": "melee"})
	assert_bool(turn.ended).is_true()


func test_no_moving_after_attacking() -> void:
	var map: HexMap = _map()
	map.relocate("hero", map.grid.cell_of("E6"))
	var turn: HexTurn = HexTurn.begin("hero", 3)
	assert_bool(turn.attack(map, "goblin", HexReach.MELEE).ok).is_true()
	var result: ActionResult = turn.move_to_label(map, "D6")
	assert_bool(result.ok).is_false()
	assert_str(result.message).contains("turn is over")
	assert_bool(turn.attack(map, "goblin", HexReach.MELEE).ok).is_false()
	assert_str(map.grid.label_of(map.cell_of("hero"))).is_equal("E6")


func test_moving_in_several_hops_shares_the_speed() -> void:
	var map: HexMap = _map()
	var turn: HexTurn = HexTurn.begin("hero", 3)
	assert_bool(turn.move_to_label(map, "B5").ok).is_true()
	assert_int(turn.movement_left).is_equal(2)
	assert_bool(turn.move_to_label(map, "B3").ok).is_true()
	assert_int(turn.movement_left).is_equal(0)
	assert_bool(turn.can_move()).is_false()
	assert_str(turn.move_to_label(map, "B2").message).contains("no movement left")


func test_entering_an_enemy_zone_ends_movement() -> void:
	var map: HexMap = _map()
	var turn: HexTurn = HexTurn.begin("hero", 6)
	assert_bool(turn.move_to_label(map, "E6").ok).is_true()
	assert_int(turn.movement_left).is_equal(0)
	assert_bool(turn.can_attack()).is_true()


func test_out_of_reach_moves_and_attacks_are_refused() -> void:
	var map: HexMap = _map()
	var turn: HexTurn = HexTurn.begin("hero")
	assert_int(turn.speed).is_equal(1)
	assert_str(turn.move_to_label(map, "D6").message).contains("can't reach")
	assert_str(turn.move_to_label(map, "M14").message).contains("off the map")
	assert_str(turn.attack(map, "goblin", HexReach.MELEE).message).contains("too far")
	# Failed actions leave the turn as it was.
	assert_bool(turn.has_moved).is_false()
	assert_bool(turn.ended).is_false()
	assert_str(map.grid.label_of(map.cell_of("hero"))).is_equal("B6")


func test_ranged_attack_from_where_it_stands() -> void:
	var map: HexMap = _map()
	var turn: HexTurn = HexTurn.begin("hero", 1)
	assert_bool(turn.move_to_label(map, "C6").ok).is_true()
	assert_bool(turn.attack(map, "goblin", HexReach.RANGED).ok).is_true()


func test_rough_first_step_uses_all_movement() -> void:
	var map: HexMap = _map()
	map.set_terrain_at("C6", "rough")
	var turn: HexTurn = HexTurn.begin("hero", 1)
	assert_bool(turn.move_to_label(map, "C6").ok).is_true()
	assert_int(turn.movement_left).is_equal(0)


func test_ending_the_turn() -> void:
	var map: HexMap = _map()
	var turn: HexTurn = HexTurn.begin("hero", 2)
	turn.end_turn()
	assert_bool(turn.can_move()).is_false()
	assert_bool(turn.can_attack()).is_false()
	assert_bool(turn.reachable(map).is_empty()).is_true()
