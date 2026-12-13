# A party battle on the grid: turn order, moving, attacks, guards, afflictions, items, skills,
# techniques, fleeing, the outcome and the rewards.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")


func after_test() -> void:
	GameDataStore.reset_shared()


## Hero (Agility 5, acts first) on [param hero_at] against Foe on [param foe_at].
func _duel(hero_at: String, foe_at: String, rolls: Array = [], hero_options: Dictionary = {},
		foe_options: Dictionary = {}) -> PartyBattle:
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 5}, hero_options)
	var foe: CharacterState = KIT.hero("Foe", {}, foe_options)
	return KIT.battle([[hero, hero_at]], [[foe, foe_at]], rolls if not rolls.is_empty() else KIT.rolls(0.99))


func _actions(battle: PartyBattle) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for event: Dictionary in battle.events:
		result.append(str(event["action"]))
	return result


func test_turn_order_is_by_initiative() -> void:
	var slow: CharacterState = KIT.hero("Slow", {"Agility": 1})
	var fast: CharacterState = KIT.hero("Fast", {"Agility": 6})
	var sharp: CharacterState = KIT.hero("Sharp", {"Agility": 1, "Sense": 9})
	var battle: PartyBattle = KIT.battle([[slow, "B6"], [fast, "C6"]], [[sharp, "J6"]])
	var keys: PackedStringArray = PackedStringArray()
	for each: BattleUnit in battle.order:
		keys.append(each.key)
	assert_array(Array(keys)).is_equal(["sharp", "fast", "slow"])
	assert_str(battle.current().key).is_equal("sharp")
	assert_str(str(battle.events[0]["text"])).contains("Turn order: Sharp 5.8, Fast 2.4, Slow 0.4")


func test_a_battle_needs_both_sides() -> void:
	var errors: Array[String] = []
	var battle: PartyBattle = PartyBattle.create(HexMap.new(), [], [], GameRng.from_seed(1), {}, errors)
	assert_object(battle).is_null()
	assert_str(errors[0]).contains("each side")


func test_move_then_attack_ends_the_turn() -> void:
	var battle: PartyBattle = _duel("B6", "F6")
	var foe: BattleUnit = battle.fighter("foe")
	assert_bool(battle.attack("foe").ok).is_false()
	assert_str(battle.current().key).is_equal("hero")
	assert_bool(battle.move(battle.map.grid.cell_of("E6")).ok).is_true()
	var hit: ActionResult = battle.attack("foe")
	assert_bool(hit.ok).is_true()
	var dealt: int = int((hit.details["event"] as Dictionary)["amount"])
	assert_int(dealt).is_greater(0)
	assert_int(foe.hp()).is_equal(foe.max_hp() - dealt)
	assert_str(battle.current().key).is_equal("foe")


func test_a_failed_action_uses_nothing_up() -> void:
	var battle: PartyBattle = _duel("B6", "F6")
	var result: ActionResult = battle.attack("foe")
	assert_str(result.message).contains("too far")
	assert_str(battle.current().key).is_equal("hero")
	assert_bool(battle.use_item("healing_potion").ok).is_false()
	assert_bool(battle.attack("hero").ok).is_false()
	assert_str(battle.current().key).is_equal("hero")


func test_a_dodged_attack_deals_nothing() -> void:
	var rolls: Array = [0.9, 0.1]
	rolls.append_array(KIT.rolls(0.0))
	var battle: PartyBattle = _duel("E6", "F6", rolls)
	var result: ActionResult = battle.attack("foe")
	assert_str(result.message).contains("dodges")
	assert_int(battle.fighter("foe").hp()).is_equal(battle.fighter("foe").max_hp())


func test_a_critical_physical_hit_makes_the_target_bleed() -> void:
	var rolls: Array = [0.9, 0.1, 0.99, 0.5, 0.0]
	rolls.append_array(KIT.rolls(0.99))
	var battle: PartyBattle = _duel("E6", "F6", rolls)
	var result: ActionResult = battle.attack("foe")
	assert_bool(bool((result.details["event"] as Dictionary)["critical"])).is_true()
	assert_str(result.message).contains("bleeds")
	# The bleed ticks at once, as the foe's turn starts.
	assert_array(Array(_actions(battle))).contains(["affliction"])
	assert_int(int((battle.fighter("foe").afflictions["bleed"] as Dictionary)["rounds_left"])).is_equal(2)


func test_defending_halves_the_damage_taken() -> void:
	var waited: PartyBattle = _duel("E6", "F6")
	waited.wait()
	var hit_hard: int = int((waited.attack("hero").details["event"] as Dictionary)["amount"])
	var braced: PartyBattle = _duel("E6", "F6")
	braced.defend()
	var hit_soft: int = int((braced.attack("hero").details["event"] as Dictionary)["amount"])
	assert_int(hit_soft).is_greater(0)
	assert_int(hit_soft).is_less(hit_hard)


func test_a_guard_takes_the_hit_for_an_ally() -> void:
	var guard_hero: CharacterState = KIT.hero("Guard", {"Agility": 6})
	var ally: CharacterState = KIT.hero("Ally", {"Agility": 5})
	var foe: CharacterState = KIT.hero("Foe")
	var battle: PartyBattle = KIT.battle([[guard_hero, "D6"], [ally, "E6"]], [[foe, "F6"]], KIT.rolls(0.99))
	assert_bool(battle.guard("ally").ok).is_true()
	battle.wait()
	var result: ActionResult = battle.attack("ally")
	assert_str(result.message).contains("Guard guards them")
	assert_int(battle.fighter("ally").hp()).is_equal(battle.fighter("ally").max_hp())
	assert_int(battle.fighter("guard").hp()).is_less(battle.fighter("guard").max_hp())


func test_guarding_needs_an_ally_on_the_next_tile() -> void:
	var guard_hero: CharacterState = KIT.hero("Guard", {"Agility": 6})
	var ally: CharacterState = KIT.hero("Ally", {"Agility": 5})
	var battle: PartyBattle = KIT.battle([[guard_hero, "B6"], [ally, "E6"]], [[KIT.hero("Foe"), "J6"]])
	assert_bool(battle.guard("ally").ok).is_false()
	assert_bool(battle.guard("foe").ok).is_false()


func test_afflictions_tick_at_the_start_of_a_turn_and_wear_off() -> void:
	var battle: PartyBattle = _duel("B6", "J6")
	assert_bool(battle.afflict("foe", "poison", 2, 1, "hero").ok).is_true()
	assert_bool(battle.afflict("foe", "rot", 2).ok).is_false()
	battle.wait()
	var foe: BattleUnit = battle.fighter("foe")
	assert_int(foe.hp()).is_equal(foe.max_hp() - 2)
	assert_bool(foe.afflictions.is_empty()).is_true()


func test_a_healing_potion_heals_and_is_used_up() -> void:
	var battle: PartyBattle = _duel("B6", "J6", [], {"hp": 10, "consumables": {"healing_potion": 1}})
	var hero: BattleUnit = battle.fighter("hero")
	var result: ActionResult = battle.use_item("healing_potion")
	assert_bool(result.ok).is_true()
	assert_int(hero.hp()).is_greater(10)
	assert_bool(hero.consumables().has("healing_potion")).is_false()
	battle.wait()
	assert_str(battle.use_item("healing_potion").message).contains("has no")


func test_items_reach_only_the_next_tile() -> void:
	var medic: CharacterState = KIT.hero("Medic", {"Agility": 6}, {"consumables": {"healing_potion": 2}})
	var far: CharacterState = KIT.hero("Far", {}, {"hp": 10})
	var battle: PartyBattle = KIT.battle([[medic, "B6"], [far, "F6"]], [[KIT.hero("Foe"), "J1"]])
	assert_str(battle.use_item("healing_potion", "far").message).contains("tiles away")
	assert_bool(battle.move(battle.map.grid.cell_of("E6")).ok).is_true()
	assert_bool(battle.use_item("healing_potion", "far").ok).is_true()
	assert_int(battle.fighter("far").hp()).is_greater(10)


func test_second_wind_heals_and_goes_on_cooldown() -> void:
	var skill: Dictionary = {"name": "Second Breath", "associated_stat": "Vitality", "rank": 1}
	var battle: PartyBattle = _duel("B6", "J6", [], {"hp": 10, "skills": [skill]})
	var hero: BattleUnit = battle.fighter("hero")
	var heal: int = ceili(hero.max_hp() * 12.0 / 100.0)
	assert_bool(battle.use_skill("Second Breath").ok).is_true()
	assert_int(hero.hp()).is_greater_equal(10 + heal)
	battle.wait()
	assert_bool(battle.skill_ready(hero, "Second Breath")).is_false()
	assert_str(battle.use_skill("Second Breath").message).contains("isn't ready")


func test_power_strike_needs_an_opponent_in_reach() -> void:
	var skill: Dictionary = {"name": "Heavy Swing", "associated_stat": "Strength", "rank": 1}
	var battle: PartyBattle = _duel("B6", "F6", [], {"skills": [skill]})
	assert_bool(battle.use_skill("Heavy Swing", "foe").ok).is_false()
	battle.move(battle.map.grid.cell_of("E6"))
	var result: ActionResult = battle.use_skill("Heavy Swing", "foe")
	assert_bool(result.ok).is_true()
	assert_str(result.message).contains("uses Heavy Swing")
	assert_int(battle.fighter("foe").hp()).is_less(battle.fighter("foe").max_hp())


func test_a_dazed_fighter_loses_its_next_turn() -> void:
	var controller: EnemyState = EnemyGenerator.generate_enemy("Controller", 3, "Standard", GameRng.from_seed(5))
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 0})
	var rolls: Array = [0.5, 0.5, 0.0]
	rolls.append_array(KIT.rolls(0.99))
	var battle: PartyBattle = KIT.battle([[hero, "E9"]], [[controller, "E6"]], rolls)
	var caster_key: String = battle.current().key
	assert_str(caster_key).is_not_equal("hero")
	assert_str(battle.use_technique("power_word", "hero").message).contains("doesn't know")
	var result: ActionResult = battle.use_technique("daze", "hero")
	assert_bool(result.ok).is_true()
	assert_str(result.message).contains("dazes Hero")
	assert_array(Array(_actions(battle))).contains(["stunned"])
	assert_str(battle.current().key).is_equal(caster_key)
	assert_int(battle.round_number).is_equal(2)


func test_fleeing_works_only_from_the_edge() -> void:
	var rolls: Array = [0.9, 0.1]
	rolls.append_array(KIT.rolls(0.0))
	var stuck: PartyBattle = _duel("E6", "J6", rolls.duplicate())
	assert_str(stuck.flee().message).contains("edge")
	var runner: PartyBattle = _duel("A6", "J6", rolls.duplicate())
	var result: ActionResult = runner.flee()
	assert_str(result.message).contains("escapes")
	assert_bool(runner.map.has_occupant("hero")).is_false()
	assert_str(runner.outcome).is_equal(PartyBattle.OUTCOME_ESCAPED)
	assert_bool(runner.attack("foe").ok).is_false()


func test_victory_gives_the_survivors_experience() -> void:
	var battle: PartyBattle = _duel("E6", "F6", [], {}, {"hp": 1})
	var before: int = (battle.fighter("hero").unit as CharacterState).experience
	assert_bool(battle.attack("foe").ok).is_true()
	assert_str(battle.outcome).is_equal(PartyBattle.OUTCOME_VICTORY)
	var gained: int = int(battle.experience_awards["hero"])
	assert_int(gained).is_equal(Progression.enemy_experience(1, "Standard", 1))
	assert_int((battle.fighter("hero").unit as CharacterState).experience).is_equal(before + gained)
	assert_bool(battle.map.has_occupant("foe")).is_false()
	var outcome: Dictionary = battle.result()
	assert_str(str(outcome["outcome"])).is_equal("victory")
	assert_array(Array(outcome["injured"] as PackedStringArray)).is_empty()


func test_defeat_leaves_the_fallen_injured() -> void:
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 0}, {"hp": 1})
	var foe: CharacterState = KIT.hero("Foe", {"Agility": 6})
	var battle: PartyBattle = KIT.battle([[hero, "E6"]], [[foe, "F6"]], KIT.rolls(0.99))
	assert_bool(battle.attack("hero").ok).is_true()
	assert_str(battle.outcome).is_equal(PartyBattle.OUTCOME_DEFEAT)
	assert_array(Array(battle.injured)).is_equal(["hero"])
	assert_bool(battle.experience_awards.is_empty()).is_true()


func test_loot_goes_to_the_heroes_still_standing() -> void:
	var goblin: EnemyState = EnemyGenerator.generate_enemy("Rogue", 1, "Standard", GameRng.from_seed(3))
	var data: Dictionary = goblin.to_dict()
	data["hp"] = 1
	var weak: EnemyState = EnemyState.from_dict(data)
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 9})
	var battle: PartyBattle = KIT.battle([[hero, "E6"]], [[weak, "F6"]], [], {"award_loot": true})
	battle.attack(battle.order[1].key if battle.order[0].key == "hero" else battle.order[0].key)
	assert_str(battle.outcome).is_equal(PartyBattle.OUTCOME_VICTORY)
	for key: Variant in battle.loot_awards:
		var drop: Loot.LootDrop = battle.loot_awards[key] as Loot.LootDrop
		for consumable_id: Variant in drop.consumables:
			assert_int(int(hero.consumables.get(consumable_id, 0))).is_greater_equal(int(drop.consumables[consumable_id]))


func test_heroes_regenerate_at_the_end_of_a_round() -> void:
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 5, "Will": 30}, {"hp": 10})
	var battle: PartyBattle = KIT.battle([[hero, "B6"]], [[KIT.hero("Foe"), "J6"]], KIT.rolls(0.99))
	battle.wait()
	battle.wait()
	assert_int(battle.round_number).is_equal(2)
	assert_array(Array(_actions(battle))).contains(["regenerate"])
	assert_int(battle.fighter("hero").hp()).is_greater(10)


func test_actions_fail_once_the_battle_is_over() -> void:
	var battle: PartyBattle = _duel("E6", "F6", [], {}, {"hp": 1})
	battle.attack("foe")
	assert_bool(battle.is_over()).is_true()
	assert_object(battle.current()).is_null()
	for result: ActionResult in [battle.wait(), battle.defend(), battle.flee(), battle.move(Vector2i(1, 1))]:
		assert_bool(result.ok).is_false()
		assert_str(result.message).contains("over")


func test_the_same_seed_plays_the_same_battle() -> void:
	var first: PartyBattle = TestFight.build(11, {"ai_party": true})
	var second: PartyBattle = TestFight.build(11, {"ai_party": true})
	BattleAI.run_ai_turns(first, 3000)
	BattleAI.run_ai_turns(second, 3000)
	assert_bool(first.is_over()).is_true()
	assert_int(first.events.size()).is_equal(second.events.size())
	for i: int in range(first.events.size()):
		assert_str(str(first.events[i]["text"])).is_equal(str(second.events[i]["text"]))
