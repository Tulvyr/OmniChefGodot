# The saved part of a game: starting, saving and loading it.
extends GdUnitTestSuite


func test_same_seed_gives_same_game_rolls() -> void:
	var a: GameSession = GameSession.create(1234)
	var b: GameSession = GameSession.create(1234)
	for i: int in 10:
		assert_int(a.rng.randi_range(1, 100)).is_equal(b.rng.randi_range(1, 100))


func test_save_and_load_round_trip_through_json() -> void:
	var session: GameSession = GameSession.create(987654321)
	session.rng.randi_range(1, 10)
	var text: String = JSON.stringify(session.to_dict())
	var loaded: GameSession = GameSession.from_dict(JSON.parse_string(text) as Dictionary)
	assert_object(loaded).is_not_null()
	assert_int(loaded.seed_value).is_equal(987654321)
	for i: int in 10:
		assert_int(loaded.rng.randi_range(1, 1000)).is_equal(session.rng.randi_range(1, 1000))


func test_save_has_a_version_number() -> void:
	assert_int(int(GameSession.create(1).to_dict()["save_version"])).is_equal(GameSession.SAVE_VERSION)


func test_newer_save_is_refused() -> void:
	var data: Dictionary = GameSession.create(1).to_dict()
	data["save_version"] = GameSession.SAVE_VERSION + 1
	assert_object(GameSession.from_dict(data)).is_null()
