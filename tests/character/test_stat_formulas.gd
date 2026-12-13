# Stat lists and stat maths. Expected numbers were computed with the Python game (constants.py,
# character.py) so the port matches it.
extends GdUnitTestSuite


func test_eleven_stats_with_leadership_sixth_secondary() -> void:
	assert_array(StatFormulas.primary_stats()).contains_exactly(["Strength", "Agility", "Vitality", "Intellect", "Will"])
	assert_array(StatFormulas.secondary_stats()).contains_exactly(["Versatility", "Resilience", "Sense", "Luck", "Mastery", "Leadership"])
	assert_int(StatFormulas.all_stats().size()).is_equal(11)
	assert_bool(StatFormulas.is_secondary("Leadership")).is_true()


func test_stat_names_are_normalized() -> void:
	assert_str(StatFormulas.normalize_stat_name(" leadership ")).is_equal("Leadership")
	assert_str(StatFormulas.normalize_stat_name("STRENGTH")).is_equal("Strength")
	assert_str(StatFormulas.normalize_stat_name("charisma")).is_equal("")


func test_every_class_weights_leadership() -> void:
	var weights: Dictionary = GameDataStore.shared().dict_value("rpg/constants", "CLASS_STAT_WEIGHTS")
	for class_name_: String in weights:
		assert_bool((weights[class_name_] as Dictionary).has("Leadership")).override_failure_message(class_name_).is_true()


func test_leadership_only_rolls_on_helmet_necklace_and_back() -> void:
	assert_array(StatFormulas.slots_allowed_for("Leadership")).contains_exactly_in_any_order(["helmet", "necklace", "back"])
	assert_array(StatFormulas.slots_allowed_for("Strength")).is_empty()


func test_round_half_even_matches_python() -> void:
	assert_int(StatFormulas.round_half_even(2.5)).is_equal(2)
	assert_int(StatFormulas.round_half_even(3.5)).is_equal(4)
	assert_int(StatFormulas.round_half_even(161.58)).is_equal(162)
	assert_int(StatFormulas.round_half_even(-0.4)).is_equal(0)


func test_level_pacing_matches_python() -> void:
	# level, hp pacing, weapon pacing, Boss enemy hp, Standard enemy hp, spell power
	var rows: Array = [
		[1, 1.0, 1.8, 1.0, 1.0, 1.0],
		[5, 1.028283, 1.398884, 1.127137, 1.231159, 1.121212],
		[10, 1.063636, 0.942054, 1.190706, 1.346738, 1.272727],
		[50, 1.346465, 0.793467, 1.44498, 1.809055, 2.484848],
		[100, 1.7, 0.65, 1.6325, 2.15, 4.0],
	]
	for row: Array in rows:
		var level: int = row[0]
		assert_float(StatFormulas.hp_pacing_multiplier(level)).is_equal_approx(row[1], 0.00001)
		assert_float(StatFormulas.weapon_damage_pacing_multiplier(level)).is_equal_approx(row[2], 0.00001)
		assert_float(StatFormulas.enemy_hp_pacing_multiplier(level, "Boss")).is_equal_approx(row[3], 0.00001)
		assert_float(StatFormulas.enemy_hp_pacing_multiplier(level, "Standard")).is_equal_approx(row[4], 0.00001)
		assert_float(StatFormulas.spell_power_level_multiplier(level)).is_equal_approx(row[5], 0.00001)


func test_reductions_match_python() -> void:
	assert_float(StatFormulas.physical_dr(500)).is_equal_approx(0.25, 0.000001)
	assert_float(StatFormulas.magic_dr(25)).is_equal_approx(0.111111, 0.000001)
	assert_float(StatFormulas.versatility_in(100)).is_equal_approx(0.2, 0.000001)
	assert_float(StatFormulas.versatility_out(20)).is_equal_approx(0.2, 0.000001)
	assert_float(StatFormulas.mastery_bonus(30)).is_equal_approx(0.3, 0.000001)
	assert_float(StatFormulas.mastery_bonus(30, false)).is_equal(0.0)
	assert_float(StatFormulas.physical_dr(0)).is_equal(0.0)


func test_damage_formulas_match_python() -> void:
	assert_float(StatFormulas.outgoing_damage(100, "hybrid", 12, 30, 10, 20, true)).is_equal_approx(157.3, 0.0001)
	assert_float(StatFormulas.mitigated_amount(100, "hybrid", 0.25, 0.1, 0.05)).is_equal_approx(78.375, 0.0001)


func test_resources_match_python() -> void:
	# Vitality 7, Intellect 5, Will 3 at level 50.
	assert_int(StatFormulas.max_hp(7, 50)).is_equal(162)
	assert_int(StatFormulas.max_mana(5)).is_equal(105)
	assert_float(StatFormulas.hp5(3)).is_equal_approx(5.9, 0.00001)
	assert_float(StatFormulas.mp5(3)).is_equal_approx(6.5, 0.00001)
	assert_float(StatFormulas.attack_speed_multiplier(400)).is_equal_approx(2.375, 0.00001)
	assert_float(StatFormulas.attack_speed_multiplier(60)).is_equal_approx(1.3, 0.00001)
