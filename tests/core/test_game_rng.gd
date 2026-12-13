# Seeded random numbers: repeatable, in range, saveable, and scriptable for tests.
extends GdUnitTestSuite


func _rolls(stream: GameRng, count: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in count:
		out.append(stream.roll_int(1, 1000))
	return out


func test_same_key_gives_same_rolls() -> void:
	assert_array(_rolls(GameRng.from_key("loot:goblin_camp"), 20)).is_equal(_rolls(GameRng.from_key("loot:goblin_camp"), 20))


func test_different_keys_give_different_rolls() -> void:
	assert_array(_rolls(GameRng.from_key("a"), 20)).is_not_equal(_rolls(GameRng.from_key("b"), 20))


func test_roll_int_includes_both_ends_and_nothing_else() -> void:
	var stream: GameRng = GameRng.from_seed(7)
	var seen: Dictionary = {}
	for i: int in 2000:
		var roll: int = stream.roll_int(1, 6)
		assert_int(roll).is_between(1, 6)
		seen[roll] = true
	assert_int(seen.size()).is_equal(6)


func test_saved_stream_continues_identically() -> void:
	var stream: GameRng = GameRng.from_seed(42)
	_rolls(stream, 5)
	var saved: Dictionary = stream.to_dict()
	var expected: Array[int] = _rolls(stream, 10)
	var restored: GameRng = GameRng.from_dict(JSON.parse_string(JSON.stringify(saved)))
	assert_array(_rolls(restored, 10)).is_equal(expected)


func test_scripted_rolls_pick_ends() -> void:
	var stream: GameRng = GameRng.scripted([0.0, 0.999, 0.5])
	assert_int(stream.roll_int(1, 6)).is_equal(1)
	assert_int(stream.roll_int(1, 6)).is_equal(6)
	assert_bool(stream.chance(0.6)).is_true()


func test_pick_weighted_follows_weights() -> void:
	var weights: Dictionary = {"common": 3.0, "rare": 1.0, "never": 0.0}
	assert_str(GameRng.scripted([0.0]).pick_weighted(weights)).is_equal("common")
	assert_str(GameRng.scripted([0.74]).pick_weighted(weights)).is_equal("common")
	assert_str(GameRng.scripted([0.76]).pick_weighted(weights)).is_equal("rare")
	var stream: GameRng = GameRng.from_seed(3)
	var counts: Dictionary = {"common": 0, "rare": 0, "never": 0}
	for i: int in 4000:
		counts[stream.pick_weighted(weights)] += 1
	assert_int(counts["never"]).is_equal(0)
	assert_int(counts["common"]).is_between(2800, 3200)


func test_shuffled_keeps_every_item() -> void:
	var items: Array = [1, 2, 3, 4, 5, 6, 7, 8]
	var mixed: Array = GameRng.from_seed(9).shuffled(items)
	assert_array(mixed).contains_exactly_in_any_order(items)
	assert_array(items).is_equal([1, 2, 3, 4, 5, 6, 7, 8])


func test_pick_and_shuffle_follow_the_seed() -> void:
	# Guards against calling Godot's unseeded global dice inside GameRng by mistake.
	var items: Array = ["a", "b", "c", "d", "e", "f", "g", "h"]
	var first: Array = []
	var second: Array = []
	var a: GameRng = GameRng.from_key("same")
	var b: GameRng = GameRng.from_key("same")
	for i: int in 20:
		first.append(a.pick(items))
		second.append(b.pick(items))
	first.append_array(a.shuffled(items))
	second.append_array(b.shuffled(items))
	assert_array(first).is_equal(second)
