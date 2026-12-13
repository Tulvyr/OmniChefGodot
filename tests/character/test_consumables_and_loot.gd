# Consumables and enemy loot. Expected numbers were computed with the Python game.
extends GdUnitTestSuite


func _hero(hp: int, mana: int) -> CharacterState:
	return CharacterState.from_dict({"name": "Tess", "level": 20, "hp": hp, "mana": mana, "base_stats": {
		"Strength": 6, "Agility": 3, "Vitality": 5, "Intellect": 2, "Will": 4, "Resilience": 20}})


func test_potions_match_python() -> void:
	var c: CharacterState = _hero(10, 0)
	assert_int(c.max_hp()).is_equal(113)
	assert_int(c.max_mana()).is_equal(60)
	assert_bool(c.add_consumable("minor_healing_potion", 2).ok).is_true()
	assert_bool(c.add_consumable("mana_potion").ok).is_true()
	var heal: ActionResult = c.use_consumable("minor_healing_potion")
	assert_int(int(heal.details["healed"])).is_equal(29)
	assert_int(c.hp).is_equal(39)
	var mana: ActionResult = c.use_consumable("mana_potion")
	assert_int(int(mana.details["mana_restored"])).is_equal(21)
	assert_int(c.mana).is_equal(21)


func test_healing_stops_at_full_and_stock_runs_out() -> void:
	var c: CharacterState = _hero(110, 0)
	c.add_consumable("minor_healing_potion")
	assert_int(int(c.use_consumable("minor_healing_potion").details["healed"])).is_equal(3)
	assert_int(c.hp).is_equal(113)
	assert_bool(c.consumables.is_empty()).is_true()
	assert_bool(c.use_consumable("minor_healing_potion").ok).is_false()


func test_cures_are_reported_for_the_battle() -> void:
	var c: CharacterState = _hero(100, 0)
	c.add_consumable("antidote")
	var result: ActionResult = c.use_consumable("antidote")
	assert_bool(result.ok).is_true()
	assert_int(int(result.details["healed"])).is_equal(0)
	assert_array(Array(result.details["cures"] as PackedStringArray)).contains_exactly(["poison"])


func test_bad_consumable_requests_are_refused() -> void:
	var c: CharacterState = _hero(100, 0)
	assert_bool(c.add_consumable("elixir_of_life").ok).is_false()
	assert_bool(c.add_consumable("bandage", 0).ok).is_false()
	c.add_consumable("bandage", 2)
	assert_bool(c.remove_consumable("bandage", 3).ok).is_false()
	assert_int(int(c.remove_consumable("bandage", 1).details["count"])).is_equal(1)


func test_consumables_survive_saving() -> void:
	var c: CharacterState = _hero(100, 0)
	c.add_consumable("bandage", 4)
	c.add_consumable("burn_salve")
	var loaded: CharacterState = CharacterState.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())) as Dictionary)
	assert_dict(loaded.consumables).is_equal({"bandage": 4, "burn_salve": 1})
	assert_str(Consumables.describe_stock(loaded.consumables)).is_equal("Bandage ×4, Burn Salve ×1")


func test_low_level_enemies_never_drop_healing_potions() -> void:
	var rng: GameRng = GameRng.from_seed(4)
	var healer: Dictionary = {"level": 5, "rank": "Standard", "enemy_type": "Healer"}
	for i: int in 200:
		assert_str(Loot.roll_consumable(healer, rng)).is_not_equal("healing_potion")
	var seen: bool = false
	healer["level"] = 25
	for i: int in 200:
		if Loot.roll_consumable(healer, rng) == "healing_potion":
			seen = true
	assert_bool(seen).is_true()


func test_bosses_always_drop_two_consumables() -> void:
	var rng: GameRng = GameRng.from_seed(8)
	for i: int in 20:
		var drop: Loot.LootDrop = Loot.roll_enemy_loot({"level": 30, "rank": "Boss", "enemy_type": "Brute"}, rng)
		var total: int = 0
		for consumable_id: String in drop.consumables:
			total += int(drop.consumables[consumable_id])
		assert_int(total).is_equal(2)


func test_loot_is_dealt_out_in_turn_and_granted() -> void:
	var rng: GameRng = GameRng.from_seed(12)
	var bosses: Array = []
	for i: int in 3:
		bosses.append({"level": 30, "rank": "Boss", "enemy_type": "Brute"})
	var shares: Array[Loot.LootDrop] = Loot.distribute(bosses, 2, rng)
	var counts: Array[int] = []
	for share: Loot.LootDrop in shares:
		var total: int = 0
		for consumable_id: String in share.consumables:
			total += int(share.consumables[consumable_id])
		counts.append(total)
	assert_array(counts).contains_exactly([3, 3])
	var c: CharacterState = _hero(100, 0)
	Loot.grant(c, shares[0])
	assert_dict(c.consumables).is_equal(shares[0].consumables)
	assert_int(Loot.distribute(bosses, 0, rng).size()).is_equal(0)


func test_dungeon_chest_has_one_item_per_quality() -> void:
	var items: Array[ItemState] = Loot.dungeon_chest_items(["Rare", "Epic"], 40, GameRng.from_seed(1))
	assert_int(items.size()).is_equal(2)
	assert_str(items[0].quality).is_equal("Rare")
	assert_str(items[1].quality).is_equal("Epic")
	assert_int(items[1].item_level).is_equal(40)
