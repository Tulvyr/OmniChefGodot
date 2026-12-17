# A character's class path: what can be chosen when, and what follows from it.
extends GdUnitTestSuite


func _hero(level: int) -> CharacterState:
	return CharacterState.from_dict({"name": "Wren", "level": level})


func test_a_path_from_level_1_to_50() -> void:
	var c: CharacterState = _hero(1)
	assert_str(c.class_path.label()).is_equal("Adventurer")
	assert_array(c.class_path.open_choices(c.level)).is_empty()
	var picks: Dictionary = {5: ["discipline", "Martial"], 10: ["class", "Scout"], 20: ["subclass", "Marksman"], 30: ["exotic", "Flow"]}
	while c.level < 50:
		assert_bool(c.level_up().ok).is_true()
		if picks.has(c.level):
			var pick: Array = picks[c.level]
			assert_array(c.class_path.open_choices(c.level)).contains_exactly([pick[0]])
			assert_bool(c.choose_path(pick[0], pick[1]).ok).override_failure_message(str(pick)).is_true()
		if c.level == 39:
			assert_str(c.class_path.path_ultimate_id(c.level)).is_empty()
		if c.level == 49:
			assert_str(c.class_path.class_ultimate_id(c.level)).is_empty()
	assert_str(c.class_path.label()).is_equal("Scout")
	assert_str(c.class_path.discipline()).is_equal("martial")
	assert_str(c.class_path.signature_id()).is_equal("scout.signature")
	assert_str(c.class_path.path_ultimate_id(c.level)).is_equal("scout.marksman.ultimate")
	assert_str(c.class_path.class_ultimate_id(c.level)).is_equal("scout.ultimate")


func test_each_tier_waits_for_its_level() -> void:
	for gate: Array in [["discipline", "Primal", 5], ["class", "Druid", 10], ["subclass", "Shifter", 20], ["exotic", "Growth", 30]]:
		var level: int = gate[2]
		var path: Dictionary = {"class": "druid"} if level >= 20 else {}
		var young: CharacterState = CharacterState.from_dict({"level": level - 1, "class_path": path})
		var refused: ActionResult = young.choose_path(gate[0], gate[1])
		assert_bool(refused.ok).is_false()
		assert_str(refused.message).contains("level %d" % level)
		var ready: CharacterState = CharacterState.from_dict({"level": level, "class_path": path})
		assert_bool(ready.choose_path(gate[0], gate[1]).ok).is_true()


func test_choices_must_fit_the_path() -> void:
	var c: CharacterState = _hero(30)
	assert_bool(c.choose_path("subclass", "Marksman").ok).is_false()  # no class yet
	c.choose_path("discipline", "martial")
	assert_bool(c.choose_path("class", "wizard").ok).is_false()
	assert_bool(c.choose_path("class", "fighter").ok).is_true()
	assert_bool(c.choose_path("subclass", "Marksman").ok).is_false()
	assert_bool(c.choose_path("exotic", "Spellshape").ok).is_false()
	assert_bool(c.choose_path("exotic", "Presence").ok).is_true()


func test_one_choice_per_tier() -> void:
	var c: CharacterState = _hero(10)
	assert_bool(c.choose_path("class", "Monk").ok).is_true()  # the class settles the discipline
	assert_str(c.class_path.discipline()).is_equal("martial")
	assert_bool(c.choose_path("discipline", "Arcane").ok).is_false()
	assert_bool(c.choose_path("class", "Fighter").ok).is_false()
	assert_str(c.class_path.class_id()).is_equal("monk")


func test_later_tiers_are_gated_and_not_built_yet() -> void:
	var c: CharacterState = _hero(100)
	for tier: String in ["evolution", "ultimate_echo", "crossing", "apotheosis"]:
		assert_str(c.choose_path(tier, "anything").message).contains("isn't in the game yet")
	assert_bool(c.choose_path("class_ultimate", "scout.ultimate").ok).is_false()
	assert_bool(c.choose_path("hat", "big").ok).is_false()


func test_granting_another_class_drops_what_no_longer_fits() -> void:
	var c: CharacterState = CharacterState.from_dict({"level": 30,
		"class_path": {"class": "fighter", "subclass": "fighter.bulwark", "exotic": "martial.flow"}})
	c.grant_class("Monk")
	assert_str(c.class_path.subclass_id()).is_empty()
	assert_str(c.class_path.exotic_id()).is_equal("martial.flow")
	c.grant_class("Wizard")
	assert_str(c.class_path.exotic_id()).is_empty()


func test_the_path_survives_save_and_load() -> void:
	for path: Dictionary in [{"origin": "adventurer"}, {"origin": "adventurer", "discipline": "arcane"},
			{"origin": "adventurer", "class": "bard", "subclass": "bard.war_cantor", "exotic": "arcane.spellshape"}]:
		var c: CharacterState = CharacterState.from_dict({"level": 30, "class_path": path})
		var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict())) as Dictionary
		assert_dict(saved["class_path"] as Dictionary).is_equal(path)
		assert_dict(CharacterState.from_dict(saved).class_path.to_dict()).is_equal(path)


func test_unknown_or_mismatched_saved_ids_are_dropped() -> void:
	var path: ClassPath = ClassPath.from_dict({"class": "ranger", "subclass": "scout.marksman", "exotic": "martial.flow"})
	assert_dict(path.to_dict()).is_equal({"origin": "adventurer"})
