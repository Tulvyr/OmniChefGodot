# Turn order, speed and the chance formulas of a party battle (golden values from Python).
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")


func after_test() -> void:
	GameDataStore.reset_shared()


func _unit(hero: CharacterState, side: String = "party", notes: Dictionary = {}) -> BattleUnit:
	var data: Dictionary = {"key": hero.character_id, "side": side}
	data.merge(notes, true)
	return BattleUnit.from_dict(data, hero)


## The two characters the Python golden values were made with.
func _golden_a() -> CharacterState:
	return KIT.hero("A", {"Strength": 6, "Agility": 6, "Vitality": 5, "Intellect": 8, "Will": 3,
		"Sense": 4, "Luck": 10, "Mastery": 4, "Versatility": 5, "Resilience": 20}, {"level": 3})


func _golden_b() -> CharacterState:
	return KIT.hero("B", {"Strength": 3, "Agility": 2, "Vitality": 5, "Intellect": 2, "Will": 3,
		"Sense": 1, "Luck": 0, "Mastery": 0, "Versatility": 10, "Resilience": 20}, {"weapon": {}})


func test_initiative_is_sixty_percent_sense_and_forty_percent_agility() -> void:
	assert_float(BattleRules.initiative(_unit(_golden_a()))).is_equal_approx(0.6 * 4 + 0.4 * 6, 0.0001)
	assert_float(BattleRules.initiative(_unit(_golden_b()))).is_equal_approx(0.6 * 1 + 0.4 * 2, 0.0001)


func test_initiative_weights_come_from_data() -> void:
	var store: GameDataStore = GameDataStore.load_from("res://data")
	store.table("battle/battle_grid")["INITIATIVE_WEIGHTS"] = {"Agility": 1.0}
	GameDataStore.set_shared(store)
	assert_float(BattleRules.initiative(_unit(_golden_a()))).is_equal_approx(6.0, 0.0001)


func test_foresight_adds_initiative() -> void:
	var oracle: CharacterState = KIT.hero("Seer", {"Agility": 5}, {"class_id": "oracle"})
	assert_float(BattleRules.initiative(_unit(oracle))).is_equal_approx(0.4 * 5 + 10.0, 0.0001)


func test_ties_go_to_agility_then_sense_then_the_seeded_tiebreak() -> void:
	# Same initiative 3.0: Sense 5 / Agility 0 against Sense 1 / Agility 6.
	var sharp_hero: CharacterState = KIT.hero("Sharp", {"Sense": 5, "Agility": 0})
	var quick_hero: CharacterState = KIT.hero("Quick", {"Sense": 1, "Agility": 6})
	var sharp: BattleUnit = _unit(sharp_hero, "party", {"initiative": BattleRules.initiative(_unit(sharp_hero))})
	var quick: BattleUnit = _unit(quick_hero, "party", {"initiative": BattleRules.initiative(_unit(quick_hero))})
	assert_float(sharp.initiative).is_equal_approx(quick.initiative, 0.0001)
	assert_bool(BattleRules.acts_before(quick, sharp)).is_true()
	var twin_a: BattleUnit = _unit(KIT.hero("TwinA"))
	var twin_b: BattleUnit = _unit(KIT.hero("TwinB"), "party", {"tiebreak": 0.5})
	assert_bool(BattleRules.acts_before(twin_b, twin_a)).is_true()
	assert_bool(BattleRules.acts_before(twin_a, twin_b)).is_false()


func test_characters_move_three_tiles() -> void:
	assert_int(BattleRules.speed(_unit(KIT.hero("Walker")))).is_equal(3)


func test_dodge_chance_matches_python() -> void:
	var a: BattleUnit = _unit(_golden_a())
	var b: BattleUnit = _unit(_golden_b(), "foes")
	assert_float(BattleRules.dodge_chance(b, a)).is_equal_approx(0.5555555555555554, 0.000001)
	assert_float(BattleRules.dodge_chance(a, b)).is_equal_approx(9.444444444444445, 0.000001)


func test_dodge_chance_adds_monk_evasion() -> void:
	var monk: BattleUnit = _unit(KIT.hero("Monk", {}, {"class_id": "monk"}))
	var other: BattleUnit = _unit(KIT.hero("Other"))
	assert_float(BattleRules.dodge_chance(monk, other)).is_equal_approx(5.0 + 8.0, 0.000001)


func test_daze_chance_matches_python() -> void:
	var a: BattleUnit = _unit(_golden_a())
	var b: BattleUnit = _unit(_golden_b(), "foes")
	assert_float(BattleRules.daze_chance(a, b)).is_equal_approx(40.95238095238095, 0.000001)
	assert_float(BattleRules.daze_chance(b, a, "Strength")).is_equal_approx(35.0, 0.000001)


func test_crit_chance_grows_with_luck_and_is_capped() -> void:
	assert_float(BattleRules.crit_chance(_unit(_golden_a()))).is_equal_approx(10.0, 0.0001)
	assert_float(BattleRules.crit_chance(_unit(_golden_a()), 30.0)).is_equal_approx(40.0, 0.0001)
	assert_float(BattleRules.crit_chance(_unit(KIT.hero("Lucky", {"Luck": 400})))).is_equal_approx(50.0, 0.0001)
	assert_float(BattleRules.crit_multiplier(_unit(_golden_a()))).is_equal_approx(1.5, 0.0001)
	assert_float(BattleRules.crit_multiplier(_unit(KIT.hero("Sorc", {}, {"class_id": "sorcerer"})))).is_equal_approx(1.75, 0.0001)


func test_block_needs_a_shield_and_defending_helps() -> void:
	assert_float(BattleRules.block_chance(_unit(KIT.hero("Bare")))).is_equal(0.0)
	var guard_hero: CharacterState = KIT.hero("Guard", {}, {"offhand": KIT.SHIELD})
	assert_float(BattleRules.block_chance(_unit(guard_hero))).is_equal_approx(15.0, 0.0001)
	assert_float(BattleRules.block_chance(_unit(guard_hero, "party", {"defending": true}))).is_equal_approx(30.0, 0.0001)


func test_parry_needs_a_melee_weapon() -> void:
	assert_float(BattleRules.parry_chance(_unit(KIT.hero("Fencer")))).is_equal_approx(5.0, 0.0001)
	assert_float(BattleRules.parry_chance(_unit(KIT.hero("Archer", {}, {"weapon": KIT.BOW})))).is_equal(0.0)
	assert_float(BattleRules.parry_chance(_unit(KIT.hero("Fists", {}, {"weapon": {}})))).is_equal(0.0)


func test_bound_units_cannot_dodge_block_parry_or_move() -> void:
	var held: BattleUnit = _unit(KIT.hero("Held", {}, {"offhand": KIT.SHIELD}), "party", {"binding": 10.0})
	assert_float(BattleRules.dodge_chance(held, _unit(KIT.hero("Other")))).is_equal(0.0)
	assert_float(BattleRules.block_chance(held)).is_equal(0.0)
	assert_float(BattleRules.parry_chance(held)).is_equal(0.0)
	assert_int(BattleRules.speed(held)).is_equal(0)


func test_flee_chance_is_fifty_plus_the_agility_gap() -> void:
	var runner: BattleUnit = _unit(KIT.hero("Runner", {"Agility": 6}))
	assert_float(BattleRules.flee_chance(runner, 2)).is_equal_approx(54.0, 0.0001)
	assert_float(BattleRules.flee_chance(runner, 200)).is_equal_approx(10.0, 0.0001)
	assert_float(BattleRules.flee_chance(runner, -200)).is_equal_approx(90.0, 0.0001)


func test_outgoing_damage_matches_python() -> void:
	var a: BattleUnit = _unit(_golden_a())
	assert_float(a.outgoing_damage(10, "physical", false)).is_equal_approx(11.130000000000003, 0.000001)
	assert_float(a.outgoing_damage(10, "physical", true)).is_equal_approx(11.554000000000002, 0.000001)
	assert_float(a.outgoing_damage(10, "magical", true)).is_equal_approx(11.772000000000002, 0.000001)
	assert_float(a.outgoing_damage(10, "physical", false, "Will")).is_equal_approx(10.815000000000001, 0.000001)
	assert_float(StatFormulas.weapon_damage_pacing_multiplier(3)).is_equal_approx(1.591797649239974, 0.000001)


func test_damage_taken_matches_python() -> void:
	var b: BattleUnit = _unit(_golden_b(), "foes")
	assert_int(b.max_hp()).is_equal(100)
	assert_int(b.receive_damage(50, "magical")).is_equal(44)
	assert_int(b.receive_damage(30, "hybrid")).is_equal(28)
	assert_int(b.hp()).is_equal(28)


func test_bows_make_ranged_attacks() -> void:
	assert_str(_unit(KIT.hero("Archer", {}, {"weapon": KIT.BOW})).attack_kind()).is_equal(HexReach.RANGED)
	assert_str(_unit(KIT.hero("Knight")).attack_kind()).is_equal(HexReach.MELEE)
