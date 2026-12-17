# Classes and passives, advancement skills, and the battle moves they give.
extends GdUnitTestSuite


func test_every_class_has_a_stand_in_passive() -> void:
	for class_id: String in ClassPathCatalog.ids("classes"):
		if class_id == "fighter":
			continue  # its Signature (maneuvers) replaced the passive
		var p: Dictionary = ClassPathCatalog.passive(class_id)
		assert_str(str(p.get("name", ""))).override_failure_message(class_id).is_not_empty()
		assert_bool((p.get("effects", {}) as Dictionary).is_empty()).override_failure_message(class_id).is_false()


func test_passive_values() -> void:
	assert_float(ClassPathCatalog.passive_value("barbarian", "rage_damage")).is_equal(25.0)
	assert_float(ClassPathCatalog.passive_value("barbarian", "dodge")).is_equal(0.0)
	assert_float(ClassPathCatalog.passive_value("", "rage_damage")).is_equal(0.0)
	assert_float(ClassPathCatalog.rage_below()).is_equal(0.5)


func test_class_stat_weights_include_leadership() -> void:
	assert_float(float(ClassPathCatalog.stat_weights("paladin")["Leadership"])).is_equal(1.4)
	assert_float(float(ClassPathCatalog.stat_weights("scout")["Leadership"])).is_equal(0.85)
	assert_float(float(ClassPathCatalog.stat_weights("nobody")["Leadership"])).is_equal(1.0)


func test_qualities() -> void:
	assert_str(Qualities.normalize("purple")).is_equal("Epic")
	assert_str(Qualities.normalize("legendary")).is_equal("Legendary")
	assert_str(Qualities.normalize("shiny")).is_equal("Common")
	assert_str(Qualities.normalize("shiny", true)).is_equal("")
	assert_str(Qualities.cap_for_level("Legendary", 12)).is_equal("Rare")
	assert_str(Qualities.cap_for_level("Legendary", 12, "Epic")).is_equal("Epic")


func test_gaining_and_ranking_a_skill_adds_stat_points() -> void:
	var c: CharacterState = CharacterState.new()
	assert_bool(c.gain_skill("Cleave", "strength").ok).is_true()
	assert_int(c.total_stat("Strength")).is_equal(14)
	for i: int in 4:
		assert_bool(c.rank_up_skill("cleave").ok).is_true()
	assert_int(c.total_stat("Strength")).is_equal(60)
	assert_int(c.find_skill("Cleave").points_granted()).is_equal(50)
	assert_bool(c.rank_up_skill("Cleave").ok).is_false()


func test_bad_skills_are_refused() -> void:
	var c: CharacterState = CharacterState.new()
	assert_bool(c.gain_skill("", "Strength").ok).is_false()
	assert_bool(c.gain_skill("Odd", "Charisma").ok).is_false()
	assert_bool(c.gain_skill("Odd", "Luck", "", "Common", "Luck").ok).is_false()
	c.gain_skill("Cleave", "Strength")
	assert_bool(c.gain_skill("cleave", "Agility").ok).is_false()
	assert_int(c.skills.size()).is_equal(1)


func test_removing_a_skill_takes_its_points_back() -> void:
	var c: CharacterState = CharacterState.new()
	c.gain_skill("Rally", "Leadership")
	c.rank_up_skill("Rally")
	assert_int(c.total_stat("Leadership")).is_equal(11)
	c.remove_skill("Rally")
	assert_int(c.total_stat("Leadership")).is_equal(0)
	assert_int(c.advancement_skill_count()).is_equal(0)


func test_skills_survive_save_and_load_without_doubling_points() -> void:
	var c: CharacterState = CharacterState.new()
	c.gain_skill("Cleave", "Strength", "A wide swing", "Rare", "Vitality")
	c.rank_up_skill("Cleave")
	var loaded: CharacterState = CharacterState.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())) as Dictionary)
	assert_int(loaded.total_stat("Strength")).is_equal(21)
	assert_dict(loaded.find_skill("Cleave").to_dict()).is_equal(c.find_skill("Cleave").to_dict())


func test_skill_moves_come_from_the_skill_stat() -> void:
	var c: CharacterState = CharacterState.new()
	c.gain_skill("Lucky Break", "Luck")
	c.gain_skill("Rally", "Leadership")
	assert_str(Techniques.skill_move(c.find_skill("Lucky Break"))).is_equal("lucky_strike")
	assert_str(Techniques.skill_move(c.find_skill("Rally"))).is_equal("")
	var stats: Dictionary = Techniques.skill_move_stats("lucky_strike", 3)
	assert_float(float(stats["multiplier"])).is_equal_approx(1.25, 0.0001)
	assert_float(float(stats["crit_bonus"])).is_equal_approx(40.0, 0.0001)
	assert_bool(bool(stats["damaging"])).is_true()
	assert_int(int(Techniques.skill_move_stats("flurry", 1)["hits"])).is_equal(2)
	assert_float(float(Techniques.skill_move_stats("second_wind", 5)["heal"])).is_equal_approx(24.0, 0.0001)


func test_enemy_techniques() -> void:
	assert_array(Techniques.enemy_techniques("Caster")).contains_exactly(["arcane_bolt"])
	assert_array(Techniques.enemy_techniques("Rogue", "Boss")).contains_exactly(["backstab", "sweep"])
	assert_array(Techniques.enemy_techniques("Tank")).is_empty()
	assert_float(Techniques.technique_mana_percent("mend")).is_equal(15.0)
	assert_int(Techniques.technique_cooldown("crushing_blow")).is_equal(3)
