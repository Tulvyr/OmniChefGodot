# XP, enemy XP, Renown ranks and titles. Expected numbers come from the Python game.
extends GdUnitTestSuite


func test_xp_curve() -> void:
	assert_int(Progression.experience_to_next_level(1)).is_equal(100)
	assert_int(Progression.experience_to_next_level(50)).is_equal(5000)
	assert_int(Progression.experience_to_next_level(100)).is_equal(0)


func test_enemy_experience_matches_python() -> void:
	assert_int(Progression.enemy_experience(10, "Elite", 8)).is_equal(600)
	assert_int(Progression.enemy_experience(5, "Boss", 20)).is_equal(80)
	assert_int(Progression.enemy_experience(30, "Minion", 10)).is_equal(600)
	assert_int(Progression.enemy_experience(7)).is_equal(140)


func test_renown_ranks() -> void:
	assert_str(Progression.renown_title(0)).is_equal("Unknown")
	assert_str(Progression.renown_title(249)).is_equal("Unknown")
	assert_str(Progression.renown_title(250)).is_equal("Recognized")
	assert_str(Progression.renown_title(5999)).is_equal("Famous")
	assert_str(Progression.renown_title(100000)).is_equal("Legendary")


func test_titles_and_stipends_match_python() -> void:
	assert_int(Titles.promotion_grant("Commoner", "Count")).is_equal(890000)
	assert_int(Titles.promotion_grant("Count", "Knight")).is_equal(0)
	assert_int(Titles.starting_money("Baron")).is_equal(100000)
	assert_int(Titles.rank("princess")).is_equal(Titles.rank("Prince"))
	assert_str(Titles.normalize("  duke ")).is_equal("Duke")
