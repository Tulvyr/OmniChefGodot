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


func test_an_archer_steps_back_from_an_archer_before_shooting() -> void:
	var archer: CharacterState = KIT.hero("Archer", {"Agility": 6}, {"weapon": KIT.BOW})
	var hero: CharacterState = KIT.hero("Hero", {}, {"weapon": KIT.BOW})  # can't strike it for leaving
	var battle: PartyBattle = KIT.battle([[hero, "E6"]], [[archer, "F6"]], KIT.rolls(0.99))
	BattleAI.take_turn(battle)
	var gap: int = HexGrid.distance(battle.map.cell_of("archer"), battle.map.cell_of("hero"))
	assert_int(gap).is_equal(GameDataStore.shared().int_value("battle/battle_grid", "AI_RANGED_PREFERRED_DISTANCE"))
	assert_str(_last_action(battle, "archer")).is_equal("attack")


func _enemy(type: String, rank: String) -> EnemyState:
	var enemy: EnemyState = EnemyGenerator.generate_enemy(type, 1, rank, GameRng.from_seed(1), {"name": "Goblin"})
	enemy.enemy_id = "goblin"
	return enemy


func test_an_archer_next_to_a_swordsman_shoots_rather_than_be_struck_for_leaving() -> void:
	var archer: CharacterState = KIT.hero("Archer", {"Agility": 6}, {"weapon": KIT.BOW})
	var battle: PartyBattle = KIT.battle([[KIT.hero("Hero"), "E6"]], [[archer, "F6"]], KIT.rolls(0.99))
	BattleAI.take_turn(battle)
	assert_str(battle.map.grid.label_of(battle.map.cell_of("archer"))).is_equal("F6")
	assert_str(_last_action(battle, "archer")).is_equal("attack")


func test_it_sticks_to_the_enemy_in_reach_unless_it_is_heedless() -> void:
	# The weak hero is worth chasing, but the sturdy one next to the goblin would strike it.
	for rank: String in ["Standard", "Minion"]:
		var battle: PartyBattle = KIT.battle([[KIT.hero("Sturdy"), "E6"], [KIT.hero("Weak", {}, {"hp": 5}), "H7"]],
			[[_enemy("Tank", rank), "E7"]], KIT.rolls(0.99, 200))
		while battle.current().key != "goblin":
			battle.wait()
		BattleAI.take_turn(battle)
		assert_bool(battle.map.grid.label_of(battle.map.cell_of("goblin")) == "E7").override_failure_message(rank).is_equal(rank == "Standard")


func test_it_steps_off_marked_tiles_and_still_attacks() -> void:
	var hero: CharacterState = KIT.hero("Hero", {"Vitality": 60})
	var battle: PartyBattle = KIT.battle([[hero, "E7"]], [[_enemy("Brute", "Elite"), "E6"]], KIT.rolls(0.99, 300), {"ai_party": true, "ai_foes": false})
	while battle.current().key != "goblin":
		battle.wait()
	assert_bool(battle.wind_up("ground_slam", battle.cell_of(battle.fighter("hero"))).ok).is_true()
	BattleAI.take_turn(battle)
	assert_array(battle.telegraphs_on(battle.fighter("hero"), battle.cell_of(battle.fighter("hero")))).is_empty()


func test_a_big_enemy_announces_an_attack_that_catches_two() -> void:
	var battle: PartyBattle = KIT.battle([[KIT.hero("Hero"), "E9"], [KIT.hero("Friend"), "F9"]], [[_enemy("Brute", "Elite"), "E6"]], KIT.rolls(0.99, 300))
	while battle.current().key != "goblin":
		battle.wait()
	BattleAI.take_turn(battle)
	assert_array(battle.telegraphs).has_size(1)
	for key: String in ["hero", "friend"]:
		assert_array(battle.telegraphs_on(battle.fighter(key), battle.cell_of(battle.fighter(key)))).has_size(1)


func test_a_challenger_draws_the_enemy() -> void:
	var bold: CharacterState = KIT.hero("Bold", {"Agility": 50}, {"level": 50, "class_id": "fighter", "exotic": "martial.presence"})
	var battle: PartyBattle = KIT.battle([[bold, "E6"], [KIT.hero("Weak", {}, {"hp": 5}), "F8"]], [[KIT.hero("Goblin"), "E7"]], KIT.rolls(0.99, 200))
	battle.use_ability("martial.presence.challenge")
	battle.wait()
	while battle.current().key != "goblin":
		battle.wait()
	BattleAI.take_turn(battle)
	assert_str(str(battle.events.filter(func(event: Dictionary) -> bool: return event["action"] == "attack")[0]["target"])).is_equal("bold")


func test_a_fighter_on_auto_uses_its_abilities() -> void:
	var battle: PartyBattle = TestFight.build(3, {"ai_party": true}, [], TestFight.FIGHTER_TRIAL)
	BattleAI.run_ai_turns(battle)
	assert_bool(battle.is_over()).is_true()
	var used: Dictionary = {}
	for event: Dictionary in battle.events:
		used[str(event["action"])] = true
	for action: String in ["maneuver", "presence", "finisher", "ultimate", "wind_up"]:
		assert_bool(used.has(action)).override_failure_message(action).is_true()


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
