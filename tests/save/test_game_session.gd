# The saved part of a game: starting, saving and loading it.
extends GdUnitTestSuite


func test_same_seed_gives_same_game_rolls() -> void:
	var a: GameSession = GameSession.create(1234)
	var b: GameSession = GameSession.create(1234)
	for i: int in 10:
		assert_int(a.rng.roll_int(1, 100)).is_equal(b.rng.roll_int(1, 100))


func test_save_and_load_round_trip_through_json() -> void:
	var session: GameSession = GameSession.create(987654321)
	session.rng.roll_int(1, 10)
	var text: String = JSON.stringify(session.to_dict())
	var loaded: GameSession = GameSession.from_dict(JSON.parse_string(text) as Dictionary)
	assert_object(loaded).is_not_null()
	assert_int(loaded.seed_value).is_equal(987654321)
	for i: int in 10:
		assert_int(loaded.rng.roll_int(1, 1000)).is_equal(session.rng.roll_int(1, 1000))


func test_save_has_a_version_number() -> void:
	assert_int(int(GameSession.create(1).to_dict()["save_version"])).is_equal(GameSession.SAVE_VERSION)


func test_newer_save_is_refused() -> void:
	var data: Dictionary = GameSession.create(1).to_dict()
	data["save_version"] = GameSession.SAVE_VERSION + 1
	assert_object(GameSession.from_dict(data)).is_null()


func test_a_save_from_before_the_class_redesign_is_refused() -> void:
	var data: Dictionary = GameSession.create(1).to_dict()
	data["save_version"] = 1
	assert_object(GameSession.from_dict(data)).is_null()


func test_characters_get_ids_and_survive_save_and_load() -> void:
	var session: GameSession = GameSession.create(5)
	var hero: CharacterState = CharacterState.new("Hero")
	hero.finalize_new_character(session.rng)
	var id: String = session.add_character(hero)
	var other_id: String = session.add_character(CharacterState.new("Ally"))
	assert_str(id).is_not_equal(other_id)
	var loaded: GameSession = GameSession.from_dict(JSON.parse_string(JSON.stringify(session.to_dict())) as Dictionary)
	assert_dict(loaded.get_character(id).to_dict()).is_equal(hero.to_dict())
	assert_str(loaded.add_character(CharacterState.new("New"))).is_not_equal(other_id)
