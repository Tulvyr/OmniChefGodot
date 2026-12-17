# The shared character model: creation, levels, free points (Leadership included), titles,
# Renown, money and saving. Everything goes through the character's own actions.
extends GdUnitTestSuite


func test_new_character_rolls_primaries_1_to_6_and_starts_secondaries_at_0() -> void:
	var c: CharacterState = CharacterState.new("Ada")
	c.finalize_new_character(GameRng.from_seed(5))
	for stat: String in StatFormulas.primary_stats():
		assert_int(int(c.base_stats[stat])).is_between(1, 6)
	for stat: String in StatFormulas.secondary_stats():
		assert_int(int(c.base_stats[stat])).is_equal(0)
	assert_int(c.base_stats.size()).is_equal(11)
	assert_int(c.money_copper).is_equal(Titles.starting_money("Commoner"))
	assert_int(c.hp).is_equal(c.max_hp())


func test_same_seed_makes_the_same_character() -> void:
	var a: CharacterState = CharacterState.new("A")
	var b: CharacterState = CharacterState.new("B")
	a.finalize_new_character(GameRng.from_key("hero"))
	b.finalize_new_character(GameRng.from_key("hero"))
	assert_dict(a.base_stats).is_equal(b.base_stats)


func test_gain_experience_matches_python() -> void:
	var c: CharacterState = CharacterState.new()
	var result: ActionResult = c.gain_experience(1000)
	assert_int(int(result.details["levels_gained"])).is_equal(4)
	assert_int(c.level).is_equal(5)
	assert_int(c.experience).is_equal(0)
	assert_int(int(result.details["to_next_level"])).is_equal(500)
	assert_int(c.free_points).is_equal(4)


func test_level_cap_stops_levels_and_xp() -> void:
	var c: CharacterState = CharacterState.new()
	c.level_up(200)
	assert_int(c.level).is_equal(100)
	assert_int(c.free_points).is_equal(99)
	assert_bool(c.level_up(1).ok).is_false()
	c.gain_experience(5000)
	assert_int(c.experience).is_equal(0)


func test_free_points_can_go_into_leadership() -> void:
	var c: CharacterState = CharacterState.new()
	c.level_up(3)
	var result: ActionResult = c.spend_free_points({"leadership": 2, "Strength": 1})
	assert_bool(result.ok).is_true()
	assert_int(c.total_stat("Leadership")).is_equal(2)
	assert_int(c.total_stat("Strength")).is_equal(11)
	assert_int(c.free_points).is_equal(0)


func test_free_points_all_or_nothing() -> void:
	var c: CharacterState = CharacterState.new()
	c.level_up(2)
	assert_bool(c.spend_free_points({"Luck": 2, "Will": 1}).ok).is_false()
	assert_bool(c.spend_free_points({"Charisma": 1}).ok).is_false()
	assert_bool(c.spend_free_points({"Luck": -1}).ok).is_false()
	assert_int(c.free_points).is_equal(2)
	assert_int(c.total_stat("Luck")).is_equal(0)


func test_vitality_raises_max_hp() -> void:
	var c: CharacterState = CharacterState.new()
	var before: int = c.max_hp()
	c.level_up(1)
	c.spend_free_points({"Vitality": 1})
	assert_int(c.max_hp()).is_greater(before)


func test_promotion_pays_and_demotion_does_not() -> void:
	var c: CharacterState = CharacterState.new()
	var up: ActionResult = c.set_title("count")
	assert_int(c.money_copper).is_equal(890000)
	assert_str(c.title).is_equal("Count")
	var down: ActionResult = c.set_title("Knight")
	assert_bool(bool(down.details["demotion"])).is_true()
	assert_int(c.money_copper).is_equal(890000)
	assert_bool(c.set_title("Emperor").ok).is_false()
	assert_int(int(up.details["grant_copper"])).is_equal(890000)


func test_class_must_exist() -> void:
	var c: CharacterState = CharacterState.new()
	assert_bool(c.grant_class("Paladin").ok).is_true()
	assert_str(c.class_path.class_id()).is_equal("paladin")
	for gone: String in ["Astronaut", "Journeyman", "Ranger", "Rogue"]:
		assert_bool(c.grant_class(gone).ok).override_failure_message(gone).is_false()


func test_everyone_has_renown_that_only_grows() -> void:
	var c: CharacterState = CharacterState.new()
	assert_str(c.renown_title()).is_equal("Unknown")
	assert_str(c.add_renown(300)).is_equal("Recognized")
	assert_str(c.add_renown(10)).is_equal("")
	c.add_renown(-500)
	assert_int(c.renown).is_equal(310)


func test_money_cannot_go_negative() -> void:
	var c: CharacterState = CharacterState.new()
	c.add_money(50)
	assert_bool(c.spend_money(60).ok).is_false()
	assert_bool(c.spend_money(50).ok).is_true()
	assert_int(c.money_copper).is_equal(0)


func test_save_and_load_round_trip() -> void:
	var c: CharacterState = CharacterState.new("Bram")
	c.finalize_new_character(GameRng.from_seed(11))
	c.gain_experience(350)
	c.spend_free_points({"Leadership": 1})
	c.grant_class("Fighter")
	c.add_renown(800)
	c.set_controller(CharacterState.CONTROLLER_NPC)
	var text: String = JSON.stringify(c.to_dict())
	var loaded: CharacterState = CharacterState.from_dict(JSON.parse_string(text) as Dictionary)
	assert_dict(loaded.to_dict()).is_equal(c.to_dict())
	assert_str(loaded.renown_title()).is_equal("Respected")


func test_old_save_without_leadership_still_loads() -> void:
	var data: Dictionary = CharacterState.new("Old").to_dict()
	(data["base_stats"] as Dictionary).erase("Leadership")
	var loaded: CharacterState = CharacterState.from_dict(data)
	assert_int(loaded.total_stat("Leadership")).is_equal(0)
