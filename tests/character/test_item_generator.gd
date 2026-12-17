# Random gear and drops. Fixed numbers were computed with the Python game; random items are
# checked for staying inside the rules, since Godot's dice differ from Python's.
extends GdUnitTestSuite


func test_weapon_damage_matches_python() -> void:
	assert_that(ItemGenerator.weapon_damage(50, "Epic", true)).is_equal(Vector2i(82, 130))
	assert_that(ItemGenerator.weapon_damage(1, "Common")).is_equal(Vector2i(3, 5))
	assert_that(ItemGenerator.weapon_damage(37, "Rare")).is_equal(Vector2i(35, 56))


func test_stat_budget_matches_python() -> void:
	assert_that(ItemGenerator.budget_range(23, "Rare")).is_equal(Vector2i(1, 2))
	assert_that(ItemGenerator.budget_range(23, "Common")).is_equal(Vector2i.ZERO)
	assert_that(ItemGenerator.budget_range(100, "Legendary")).is_equal(Vector2i(18, 21))


func test_armor_and_price_match_python() -> void:
	# A roll of 0.5 makes the 0.92-1.08 armour spread exactly 1.0; a roll of 0.0 is the lowest price.
	assert_int(ItemGenerator.armor_rating(40, "Epic", "plate", GameRng.scripted([0.5]), false, "chest")).is_equal(164)
	assert_int(ItemGenerator.armor_rating(40, "Rare", "mail", GameRng.scripted([0.5]), true)).is_equal(111)
	assert_int(ItemGenerator.armor_rating(12, "Common", "cloth", GameRng.scripted([0.5]), false, "back")).is_equal(17)
	assert_int(ItemGenerator.price_copper(40, "Epic", "twohand", GameRng.scripted([0.0]))).is_equal(50500)
	assert_int(ItemGenerator.price_copper(5, "Common", "ring", GameRng.scripted([0.0]))).is_equal(200)


func test_requirements_follow_item_level() -> void:
	assert_int(int(ItemGenerator.requirements_for_item_level(5)["level"])).is_equal(1)
	assert_int(int(ItemGenerator.requirements_for_item_level(60)["level"])).is_equal(50)


func test_distribute_stats_spends_every_point() -> void:
	var rng: GameRng = GameRng.from_seed(7)
	for i: int in 50:
		var stats: Dictionary = ItemGenerator.distribute_stats(9, ClassPathCatalog.stat_weights("fighter"), rng, "chest")
		var total: int = 0
		for stat: String in stats:
			total += int(stats[stat])
		assert_int(total).is_equal(9)
		assert_int(stats.size()).is_between(1, 4)


func test_leadership_only_rolls_on_allowed_slots() -> void:
	var weights: Dictionary = {"Leadership": 1000.0}
	var rng: GameRng = GameRng.from_seed(11)
	var seen_on_helmet: bool = false
	for i: int in 40:
		assert_bool(ItemGenerator.distribute_stats(4, weights, rng, "chest").has("Leadership")).is_false()
		assert_bool(ItemGenerator.distribute_stats(4, weights, rng, "onehand").has("Leadership")).is_false()
		if ItemGenerator.distribute_stats(4, weights, rng, "helmet").has("Leadership"):
			seen_on_helmet = true
	assert_bool(seen_on_helmet).is_true()


func test_same_seed_makes_the_same_item() -> void:
	var a: ItemState = ItemGenerator.generate_item(GameRng.from_key("forge:1"), {"item_level": 30})
	var b: ItemState = ItemGenerator.generate_item(GameRng.from_key("forge:1"), {"item_level": 30})
	assert_that(a.to_dict()).is_equal(b.to_dict())


func test_random_items_follow_the_rules() -> void:
	var rng: GameRng = GameRng.from_seed(2024)
	for i: int in 300:
		var errors: Array[String] = []
		var item: ItemState = ItemGenerator.generate_item(rng, {"min_level": 1, "max_level": 100}, errors)
		assert_array(errors).is_empty()
		assert_object(item).is_not_null()
		assert_int(item.item_level).is_between(1, 100)
		assert_int(int(item.requirements["level"])).is_equal(maxi(1, item.item_level - 10))
		assert_int(item.value_copper).is_greater(0)
		if item.stats.has("Leadership"):
			assert_array(["helmet", "necklace", "back"]).contains([item.slot])
		if item.slot == "back":
			assert_array(["cloth", "leather"]).contains([item.armor_type])
		if item.slot == "onehand" or item.slot == "twohand":
			assert_int(item.damage_max).is_greater_equal(item.damage_min)
			assert_int(item.damage_min).is_greater_equal(1)
		# The rarity is capped by the item level.
		assert_str(Qualities.cap_for_level(item.quality, item.item_level)).is_equal(item.quality)


func test_options_pick_the_item() -> void:
	var item: ItemState = ItemGenerator.generate_item(GameRng.from_seed(3),
		{"item_level": 45, "quality": "Epic", "slot": "offhand", "is_shield": false})
	assert_str(item.slot).is_equal("offhand")
	assert_str(item.quality).is_equal("Epic")
	assert_str(item.damage_type).is_equal("magical")
	assert_int(item.armor).is_equal(0)
	var shield: ItemState = ItemGenerator.generate_item(GameRng.from_seed(3),
		{"item_level": 45, "quality": "Rare", "slot": "offhand", "is_shield": true})
	assert_bool(shield.is_shield).is_true()
	assert_int(shield.armor).is_greater(0)
	assert_int(shield.damage_max).is_equal(0)


func test_damage_stat_option_sets_the_style() -> void:
	var item: ItemState = ItemGenerator.generate_item(GameRng.from_seed(5),
		{"item_level": 30, "quality": "Rare", "slot": "onehand", "damage_stat": "Agility"})
	assert_str(item.damage_stat).is_equal("Agility")
	assert_array(item.unique_effects).is_not_empty()


func test_bad_options_are_refused() -> void:
	var rng: GameRng = GameRng.from_seed(1)
	var errors: Array[String] = []
	assert_object(ItemGenerator.generate_item(rng, {"slot": "tail"}, errors)).is_null()
	assert_array(errors).is_not_empty()
	errors.clear()
	assert_object(ItemGenerator.generate_item(rng, {"slot": "back", "armor_type": "plate"}, errors)).is_null()
	errors.clear()
	assert_object(ItemGenerator.generate_item(rng, {"slot": "ring", "armor_type": "cloth"}, errors)).is_null()
	errors.clear()
	assert_object(ItemGenerator.generate_item(rng, {"slot": "chest", "damage_stat": "Agility"}, errors)).is_null()
	errors.clear()
	assert_object(ItemGenerator.generate_item(rng, {"quality": "Shiny"}, errors)).is_null()


func test_drops_follow_their_tables() -> void:
	var rng: GameRng = GameRng.from_seed(99)
	for i: int in 30:
		assert_int(ItemGenerator.generate_drop("normal", rng, 10).size()).is_between(0, 2)
		assert_int(ItemGenerator.generate_drop("elite", rng, 10).size()).is_between(1, 2)
		assert_int(ItemGenerator.generate_drop("boss", rng, 10).size()).is_between(2, 4)
		assert_int(ItemGenerator.generate_drop("rare", rng, 10).size()).is_between(2, 4)
	assert_int(ItemGenerator.generate_drop("nothing", rng, 10).size()).is_equal(0)
	for item: ItemState in ItemGenerator.generate_drop("boss", rng, 4):
		assert_int(item.item_level).is_equal(4)
		assert_str(Qualities.cap_for_level(item.quality, 4)).is_equal(item.quality)
