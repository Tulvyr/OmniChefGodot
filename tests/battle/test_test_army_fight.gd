# The step 4 test army battle and auto-resolve: the armies match the data, everyone starts on
# their own rows and can reach the enemy, and the AI can fight a whole battle on its own, the
# same way every time for the same seed.
extends GdUnitTestSuite


func test_the_test_battle_matches_the_data() -> void:
	var errors: Array[String] = []
	var battle: ArmyBattle = TestArmyFight.build(5, {}, errors)
	assert_array(errors).is_empty()
	var player: ArmyState = battle.army_of(ArmyBattle.SIDE_A)
	assert_str(player.commander().name).is_equal("Hero")
	assert_int(player.troops.size()).is_equal(6)
	assert_str(player.assembly_problem()).is_empty()
	assert_str(battle.army_of(ArmyBattle.SIDE_B).name).is_equal("Goblin Warband")
	var starts: Array[Vector2i] = []
	for each: ArmyFighter in battle.units:
		var cell: Vector2i = battle.cell_of(each)
		starts.append(cell)
		if each.side == ArmyBattle.SIDE_A:
			assert_int(cell.y).is_between(21, 23)
			assert_bool(each.controlled_by_ai).is_false()
		else:
			assert_int(cell.y).is_between(2, 4)
			assert_bool(each.controlled_by_ai).is_true()
	assert_bool(TestFight.all_connected(battle.map, starts)).is_true()


func test_auto_resolve_fights_to_the_end_and_repeats_with_the_seed() -> void:
	var outcomes: Array = []
	for _run: int in range(2):
		var rng: GameRng = GameRng.from_seed(11)
		var player: ArmyState = TestArmyFight.make_army("a", GameDataStore.shared().dict_value(TestArmyFight.TABLE, "PLAYER_ARMY"), rng)
		var goblins: ArmyState = TestArmyFight.make_army("b", GameDataStore.shared().dict_value(TestArmyFight.TABLE, "ENEMY_ARMY"), rng)
		var battle: ArmyBattle = TestArmyFight.auto_resolve(player, goblins, 99)
		assert_bool(battle.is_over()).is_true()
		assert_str(battle.outcome).is_not_equal(ArmyBattle.OUTCOME_ONGOING)
		outcomes.append([battle.outcome, battle.round_number, battle.events.size()])
	assert_array(outcomes[0]).is_equal(outcomes[1])
