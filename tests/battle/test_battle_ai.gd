# The enemy AI on the grid: it closes in for melee, keeps its distance with a bow, drinks
# potions when hurt, and whole AI-against-AI fights finish.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")


func after_test() -> void:
	GameDataStore.reset_shared()


func _last_action(battle: PartyBattle, actor_key: String) -> String:
	for i: int in range(battle.events.size() - 1, -1, -1):
		var event: Dictionary = battle.events[i]
		if str(event["actor"]) == actor_key and str(event["action"]) not in ["turn", "move", "regenerate", "passive"]:
			return str(event["action"])
	return ""


func test_a_melee_fighter_walks_up_and_attacks() -> void:
	var goblin: CharacterState = KIT.hero("Goblin", {"Agility": 6})
	var hero: CharacterState = KIT.hero("Hero")
	var battle: PartyBattle = KIT.battle([[hero, "E9"]], [[goblin, "E6"]], KIT.rolls(0.99))
	assert_str(battle.current().key).is_equal("goblin")
	assert_bool(BattleAI.take_turn(battle).ok).is_true()
	assert_int(HexGrid.distance(battle.map.cell_of("goblin"), battle.map.cell_of("hero"))).is_equal(1)
	assert_str(_last_action(battle, "goblin")).is_equal("attack")


func test_a_fighter_out_of_reach_walks_closer_and_defends() -> void:
	var goblin: CharacterState = KIT.hero("Goblin", {"Agility": 6})
	var hero: CharacterState = KIT.hero("Hero")
	var battle: PartyBattle = KIT.battle([[hero, "E12"]], [[goblin, "E1"]], KIT.rolls(0.99))
	BattleAI.take_turn(battle)
	assert_int(HexGrid.distance(battle.map.cell_of("goblin"), battle.map.cell_of("hero"))).is_equal(8)
	assert_str(_last_action(battle, "goblin")).is_equal("defend")


func test_an_archer_steps_back_before_shooting() -> void:
	var archer: CharacterState = KIT.hero("Archer", {"Agility": 6}, {"weapon": KIT.BOW})
	var hero: CharacterState = KIT.hero("Hero")
	var battle: PartyBattle = KIT.battle([[hero, "E6"]], [[archer, "F6"]], KIT.rolls(0.99))
	BattleAI.take_turn(battle)
	var gap: int = HexGrid.distance(battle.map.cell_of("archer"), battle.map.cell_of("hero"))
	assert_int(gap).is_equal(GameDataStore.shared().int_value("battle/battle_grid", "AI_RANGED_PREFERRED_DISTANCE"))
	assert_str(_last_action(battle, "archer")).is_equal("attack")


func test_a_hurt_fighter_drinks_a_healing_potion() -> void:
	var goblin: CharacterState = KIT.hero("Goblin", {"Agility": 6}, {"hp": 5, "consumables": {"healing_potion": 1}})
	var battle: PartyBattle = KIT.battle([[KIT.hero("Hero"), "E9"]], [[goblin, "E6"]], KIT.rolls(0.99))
	BattleAI.take_turn(battle)
	assert_str(_last_action(battle, "goblin")).is_equal("use_item")
	assert_int(goblin.hp).is_greater(5)


func test_the_ai_focuses_the_weakest_target_it_can_reach() -> void:
	var goblin: CharacterState = KIT.hero("Goblin", {"Agility": 6})
	var sturdy: CharacterState = KIT.hero("Sturdy")
	var weak: CharacterState = KIT.hero("Weak", {}, {"hp": 5})
	var far_weaker: CharacterState = KIT.hero("Faraway", {}, {"hp": 2})
	var battle: PartyBattle = KIT.battle([[sturdy, "E7"], [weak, "F7"], [far_weaker, "L12"]], [[goblin, "E5"]], KIT.rolls(0.99))
	BattleAI.take_turn(battle)
	assert_int(weak.hp).is_less(5)
	assert_int(far_weaker.hp).is_equal(2)


func test_ai_fights_run_to_the_end() -> void:
	for seed_value: int in range(1, 6):
		var battle: PartyBattle = TestFight.build(seed_value, {"ai_party": true})
		BattleAI.run_ai_turns(battle, 3000)
		assert_bool(battle.is_over()).is_true()
		assert_str(battle.outcome).is_not_equal(PartyBattle.OUTCOME_ONGOING)


func test_the_ai_stops_at_a_player_turn() -> void:
	var battle: PartyBattle = TestFight.build(4)
	BattleAI.run_ai_turns(battle)
	assert_bool(battle.is_over() or not battle.current().controlled_by_ai).is_true()
