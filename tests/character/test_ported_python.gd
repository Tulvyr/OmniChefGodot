# Key stat and level tests ported from the Python game (tests/test_balance_pacing.py,
# tests/test_phase5a_character_actions.py, tests/test_class_passives.py). Each test names
# the Python test it comes from. Where Python raised an error, the port checks for a failed
# ActionResult that leaves the character unchanged.
extends GdUnitTestSuite


func after_test() -> void:
	GameDataStore.reset_shared()


func _mean_hit(rank: String, level: int) -> float:
	var rng: GameRng = GameRng.from_seed(1)
	var total: float = 0.0
	var count: int = 0
	for seed_value: int in 25:
		var enemy: EnemyState = EnemyGenerator.generate_enemy("Soldier", level, rank, GameRng.from_seed(seed_value))
		for i: int in 10:
			total += enemy.roll_weapon_damage(rng)
			count += 1
	return total / count


# test_balance_pacing.py::test_bosses_hit_harder_than_elites
func test_bosses_hit_harder_than_elites() -> void:
	for level: int in [5, 10, 25, 50, 75, 100]:
		var boss: float = _mean_hit("Boss", level)
		var elite: float = _mean_hit("Elite", level)
		var standard: float = _mean_hit("Standard", level)
		assert_bool(boss > elite).override_failure_message("Boss vs Elite at level %d" % level).is_true()
		assert_bool(elite > standard).override_failure_message("Elite vs Standard at level %d" % level).is_true()


# test_balance_pacing.py::test_low_level_boost_fades_out_by_level_ten
func test_low_level_boost_fades_out_by_level_ten() -> void:
	var data: GameDataStore = GameDataStore.shared()
	var boost: float = data.float_value("rpg/constants", "LOW_LEVEL_DAMAGE_BOOST")
	var until: int = data.int_value("rpg/constants", "LOW_LEVEL_DAMAGE_BOOST_UNTIL_LEVEL")
	assert_float(StatFormulas.low_level_damage_boost(1)).is_equal_approx(1.0 + boost, 0.000001)
	assert_bool(1.0 < StatFormulas.low_level_damage_boost(5)).is_true()
	assert_bool(StatFormulas.low_level_damage_boost(5) < StatFormulas.low_level_damage_boost(1)).is_true()
	for level: int in [until, 50, 100]:
		assert_float(StatFormulas.low_level_damage_boost(level)).is_equal(1.0)
	var previous: float = INF
	for level: int in range(1, until + 1):
		var multiplier: float = StatFormulas.weapon_damage_pacing_multiplier(level)
		assert_bool(multiplier <= previous).override_failure_message("bump at level %d" % level).is_true()
		previous = multiplier
	assert_float(StatFormulas.weapon_damage_pacing_multiplier(100)).is_equal_approx(0.65, 0.000001)


# test_balance_pacing.py::test_spell_power_and_cost_scale_with_caster_level (the level curves;
# the spell itself comes with True Words in step 3b)
func test_spell_power_and_cost_scale_with_caster_level() -> void:
	assert_float(StatFormulas.spell_power_level_multiplier(1)).is_equal(1.0)
	assert_float(StatFormulas.spell_power_level_multiplier(100)).is_equal_approx(4.0, 0.000001)
	assert_float(StatFormulas.spell_cost_level_multiplier(1)).is_equal(1.0)
	assert_float(StatFormulas.spell_cost_level_multiplier(100)).is_equal_approx(4.0, 0.000001)
	var mid: float = StatFormulas.spell_power_level_multiplier(50)
	assert_bool(1.0 < mid and mid < 4.0).is_true()


# test_balance_pacing.py::test_secondary_stats_are_worth_about_a_primary_point
func test_secondary_stats_are_worth_about_a_primary_point() -> void:
	assert_float(StatFormulas.versatility_out(10)).is_equal_approx(0.10, 0.000001)
	assert_float(StatFormulas.mastery_bonus(10)).is_equal_approx(0.10, 0.000001)
	assert_float(StatFormulas.mastery_bonus(10, false)).is_equal(0.0)
	assert_float(StatFormulas.versatility_in(10)).is_equal_approx(10.0 / 410.0, 0.000001)
	assert_float(StatFormulas.versatility_in(400)).is_equal_approx(0.5, 0.000001)
	assert_bool(StatFormulas.versatility_in(100000) < 1.0).is_true()
	assert_float(StatFormulas.magic_dr(100)).is_equal_approx(1.0 / 3.0, 0.000001)


# test_balance_pacing.py::test_versatility_reduces_incoming_damage_on_both_sides
func test_versatility_reduces_incoming_damage_on_both_sides() -> void:
	var hero: CharacterState = CharacterState.from_dict({"name": "Versatile", "free_points": 400,
		"base_stats": {"Versatility": 7}})
	var total: int = hero.total_stat("Versatility")
	assert_int(total).is_equal(7)
	assert_float(hero.versatility_in()).is_equal_approx(StatFormulas.versatility_in(total), 0.000001)
	assert_bool(hero.spend_free_points({"Versatility": 400}).ok).is_true()
	assert_float(hero.versatility_in()).is_equal_approx(StatFormulas.versatility_in(total + 400), 0.000001)
	assert_bool(hero.versatility_in() >= 0.5).is_true()
	var enemy: EnemyState = EnemyGenerator.generate_enemy("Soldier", 10, "Standard", GameRng.from_seed(1))
	assert_float(enemy.versatility_in()).is_equal_approx(StatFormulas.versatility_in(enemy.total_stat("Versatility")), 0.000001)


# test_phase5a_character_actions.py::test_level_up_needs_no_skills_by_default
func test_level_up_needs_no_skills_by_default() -> void:
	var c: CharacterState = CharacterState.new("Free")
	var result: ActionResult = c.level_up(1)
	assert_int(int(result.details["gained"])).is_equal(1)
	assert_int(c.level).is_equal(2)


# test_phase5a_character_actions.py::test_level_up_result_and_blocked_error
func test_level_up_blocked_until_skills_are_learned() -> void:
	var store: GameDataStore = GameDataStore.load_from("res://data")
	store.table("rpg/constants")["LEVEL_UP_REQUIRES_ADVANCEMENT_SKILLS"] = true
	GameDataStore.set_shared(store)
	var c: CharacterState = CharacterState.new("Levels")
	var blocked: ActionResult = c.level_up(1)
	assert_bool(blocked.ok).is_false()
	assert_str(blocked.message).contains("level 2")
	assert_int(c.level).is_equal(1)
	assert_bool(c.gain_skill("Grit", "Vitality").ok).is_true()
	var result: ActionResult = c.level_up(99)
	assert_bool(result.ok).is_true()
	assert_int(int(result.details["gained"])).is_greater_equal(1)
	assert_str(str(result.details["blocked"])).is_not_empty()
	assert_bool(c.level_up(-1).ok).is_false()


# test_phase5a_character_actions.py::test_money_results_and_errors
func test_money_results_and_errors() -> void:
	var c: CharacterState = CharacterState.new("Purse")
	var before: int = c.money_copper
	var added: ActionResult = c.add_money(Money.from_parts(0, 0, 1))
	assert_int(int(added.details["money_copper"])).is_equal(before + Money.COPPER_PER_GOLD)
	var spent: ActionResult = c.spend_money(Money.from_parts(0, 0, 0, 0, 99))
	assert_bool(spent.ok).is_false()
	assert_str(spent.message).starts_with("Not enough money")
	assert_int(c.money_copper).is_equal(before + Money.COPPER_PER_GOLD)


# test_phase5a_character_actions.py::test_equip_errors_leave_state_unchanged (pets come later)
func test_equip_errors_leave_state_unchanged() -> void:
	var c: CharacterState = CharacterState.new("Gear")
	var before: Dictionary = c.to_dict()
	assert_bool(c.equip("nothing").ok).is_false()
	assert_bool(c.unequip("helmet").ok).is_false()
	assert_that(c.to_dict()).is_equal(before)


# test_class_passives.py::test_every_class_has_a_passive_and_enemies_have_none
func test_every_class_has_a_passive_and_enemies_have_none() -> void:
	for class_id: String in ClassPathCatalog.ids("classes"):
		if class_id == "fighter":
			continue  # its Signature (maneuvers) replaced the passive
		var passive: Dictionary = ClassPathCatalog.passive(class_id)
		assert_str(str(passive.get("name", ""))).is_not_empty()
		assert_str(str(passive.get("description", ""))).is_not_empty()
		assert_bool((passive.get("effects", {}) as Dictionary).is_empty()).is_false()
	assert_bool(ClassPathCatalog.passive("fighter").is_empty()).is_true()
	assert_str(str(ClassPathCatalog.passive("paladin")["name"])).is_equal("Aegis")
	assert_bool(ClassPathCatalog.passive("").is_empty()).is_true()
	assert_float(ClassPathCatalog.passive_value("", "weapon_damage")).is_equal(0.0)
