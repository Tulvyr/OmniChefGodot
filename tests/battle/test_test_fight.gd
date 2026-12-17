# The step 3 test fight: three heroes on rows 11-12, three to five goblins on rows 1-2, and a
# seeded scatter of rough and blocking tiles that never cuts anyone off.
extends GdUnitTestSuite

const TABLE: String = "battle/test_fight"


func after_test() -> void:
	GameDataStore.reset_shared()


func test_the_party_and_the_goblins_start_on_their_rows() -> void:
	for seed_value: int in range(1, 9):
		var battle: PartyBattle = TestFight.build(seed_value)
		var heroes: int = 0
		var goblins: int = 0
		for each: BattleUnit in battle.units:
			var row: int = battle.cell_of(each).y + 1
			if each.side == PartyBattle.SIDE_PARTY:
				heroes += 1
				assert_bool(row >= 11 and row <= 12).is_true()
				assert_bool(each.is_character()).is_true()
			else:
				goblins += 1
				assert_bool(row >= 1 and row <= 2).is_true()
				assert_str(each.display_name()).starts_with("Goblin")
		assert_int(heroes).is_equal(3)
		assert_bool(goblins >= 3 and goblins <= 5).is_true()


func test_terrain_stays_between_the_start_rows_and_never_cuts_anyone_off() -> void:
	for seed_value: int in range(1, 9):
		var battle: PartyBattle = TestFight.build(seed_value)
		var rough: int = 0
		var blocking: int = 0
		for cell: Vector2i in battle.map.grid.all_cells():
			var terrain: String = battle.map.terrain_at(cell)
			if terrain != "open":
				assert_bool(cell.y + 1 >= 3 and cell.y + 1 <= 10).is_true()
			rough += 1 if terrain == "rough" else 0
			blocking += 1 if terrain == "blocking" else 0
		assert_bool(rough >= 8 and rough <= 14).is_true()
		assert_bool(blocking >= 5 and blocking <= 9).is_true()
		var starts: Array[Vector2i] = []
		for each: BattleUnit in battle.units:
			starts.append(battle.cell_of(each))
		assert_bool(TestFight.all_connected(battle.map, starts)).is_true()


func test_all_connected_spots_a_walled_off_tile() -> void:
	var map: HexMap = HexMap.new(HexGrid.party())
	for next: Vector2i in map.grid.neighbors(Vector2i(5, 5)):
		map.set_terrain(next, "blocking")
	assert_bool(TestFight.all_connected(map, [Vector2i(0, 0), Vector2i(5, 5)])).is_false()
	assert_bool(TestFight.all_connected(map, [Vector2i(0, 0), Vector2i(11, 11)])).is_true()


func test_the_heroes_are_ready_to_fight() -> void:
	var battle: PartyBattle = TestFight.build(3)
	var hero: BattleUnit = battle.fighter("hero")
	assert_str(hero.class_id()).is_equal("fighter")
	assert_int(hero.level()).is_equal(GameDataStore.shared().int_value(TABLE, "PARTY_LEVEL"))
	assert_object(hero.shield()).is_not_null()
	assert_bool(hero.is_armed()).is_true()
	assert_int(hero.hp()).is_equal(hero.max_hp())
	assert_int(int(hero.consumables()["healing_potion"])).is_equal(2)
	assert_dict(battle.skill_moves(hero)).is_equal({"Heavy Swing": "power_strike"})
	assert_str(battle.fighter("wren").attack_kind()).is_equal(HexReach.RANGED)
	assert_bool(battle.fighter("hero").controlled_by_ai).is_false()
	for each: BattleUnit in battle.units:
		assert_int(BattleRules.speed(each)).is_equal(3)


func test_the_same_seed_builds_the_same_fight() -> void:
	var first: PartyBattle = TestFight.build(21)
	var second: PartyBattle = TestFight.build(21)
	assert_dict(first.map.to_dict()).is_equal(second.map.to_dict())
	var other: PartyBattle = TestFight.build(22)
	assert_bool(first.map.to_dict() == other.map.to_dict()).is_false()


func test_the_fighter_trial_has_every_path_ready_to_go() -> void:
	var errors: Array[String] = []
	var battle: PartyBattle = TestFight.build(5, {}, errors, TestFight.FIGHTER_TRIAL)
	assert_str("; ".join(PackedStringArray(errors))).is_empty()
	if battle == null:
		return
	var ultimates: Array[String] = []
	for each: BattleUnit in battle.units:
		if each.side != PartyBattle.SIDE_PARTY:
			continue
		assert_str(each.character().class_path.exotic_id()).is_not_empty()
		for id: String in battle.abilities(each):
			if BattleAbilities.group_of(id) == "ultimate":
				ultimates.append(id)
	for path: String in ["weapon_savant", "field_marshal", "bulwark", "magebreaker"]:
		assert_array(ultimates).contains(["fighter.%s.ultimate" % path])
	assert_int(ultimates.count("fighter.ultimate")).is_equal(4)
