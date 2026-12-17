# Items, gear perks and equipment. Expected numbers were computed with the Python game.
extends GdUnitTestSuite


func _hero() -> CharacterState:
	# Built through the save loader so the stats match the Python check exactly.
	return CharacterState.from_dict({"name": "Tess", "level": 20, "base_stats": {
		"Strength": 6, "Agility": 3, "Vitality": 5, "Intellect": 2, "Will": 4, "Resilience": 20}})


func _item(fields: Dictionary) -> ItemState:
	var errors: Array[String] = []
	var item: ItemState = ItemState.create(fields, errors)
	assert_array(errors).is_empty()
	return item


func _chest() -> ItemState:
	return _item({"name": "Plate", "slot": "chest", "quality": "Rare", "stats": {"Vitality": 3, "Resilience": 4},
		"armor": 120, "armor_type": "plate", "perks": {"sturdy": 12, "hale": 10.0, "fortified": 10.0},
		"requirements": {"level": 10}})


func _ring() -> ItemState:
	return _item({"name": "Band", "slot": "ring", "quality": "Epic", "perks": {"of_the_bear": 2, "primacy": 20.0}})


func test_worn_gear_and_perks_match_python() -> void:
	var c: CharacterState = _hero()
	c.add_item(_chest())
	c.add_item(_ring())
	assert_bool(c.equip("plate").ok).is_true()
	assert_bool(c.equip("Band").ok).is_true()
	var stats: Dictionary = c.total_stats()
	assert_int(int(stats["Strength"])).is_equal(10)
	assert_int(int(stats["Vitality"])).is_equal(8)
	assert_int(int(stats["Resilience"])).is_equal(26)
	assert_int(c.total_armor()).is_equal(132)
	assert_int(c.max_hp()).is_equal(175)
	assert_float(c.physical_dr()).is_equal_approx(0.080882, 0.000001)
	assert_float(c.magic_dr()).is_equal_approx(0.115044, 0.000001)
	assert_int(c.inventory.size()).is_equal(0)


func test_perk_ranges_and_text_match_python() -> void:
	assert_vector(GearPerks.value_range("sturdy", "Rare", 20)).is_equal(Vector2(10, 13))
	var keen: Vector2 = GearPerks.value_range("keen", "Epic", 37)
	assert_float(keen.x).is_equal_approx(3.7, 0.0001)
	assert_float(keen.y).is_equal_approx(5.1, 0.0001)
	assert_str(GearPerks.perk_text("keen", 6.4)).is_equal("Keen: +6.4% critical damage")
	assert_str(GearPerks.perk_text("sturdy", 12)).is_equal("Sturdy: +12 max HP")


func test_leadership_perk_only_on_helmet_necklace_and_back() -> void:
	assert_array(GearPerks.eligible("helmet", "Rare")).contains(["attuned_leadership"])
	assert_array(GearPerks.eligible("back", "Rare")).contains(["attuned_leadership"])
	assert_array(GearPerks.eligible("ring", "Rare")).not_contains(["attuned_leadership"])
	assert_array(GearPerks.eligible("chest", "Rare")).not_contains(["attuned_leadership"])


func test_rolled_perks_stay_in_range_and_repeat_with_the_seed() -> void:
	var a: Dictionary = GearPerks.roll_item_perks("Legendary", "chest", 50, GameRng.from_key("perk-test"))
	var b: Dictionary = GearPerks.roll_item_perks("Legendary", "chest", 50, GameRng.from_key("perk-test"))
	assert_dict(a).is_equal(b)
	assert_int(a.size()).is_equal(3)
	for perk_id: String in a:
		var bounds: Vector2 = GearPerks.value_range(perk_id, "Legendary", 50)
		assert_float(float(a[perk_id])).is_between(bounds.x, bounds.y)


func test_item_rules_are_enforced() -> void:
	var errors: Array[String] = []
	assert_object(ItemState.create({"name": "Bad Shield", "slot": "offhand", "is_shield": true, "damage_max": 4}, errors)).is_null()
	assert_object(ItemState.create({"name": "Bad Cape", "slot": "cape", "armor_type": "plate"}, errors)).is_null()
	assert_object(ItemState.create({"name": "Bad Focus", "slot": "focus", "armor": 5}, errors)).is_null()
	assert_object(ItemState.create({"name": "Bad Stat", "slot": "ring", "stats": {"Charisma": 1}}, errors)).is_null()
	assert_object(ItemState.create({"name": "Bad Perk", "slot": "ring", "perks": {"lucky_socks": 1}}, errors)).is_null()
	assert_object(ItemState.create({"name": "Bad Stack", "slot": "ring", "resource_id": "iron", "quantity": 3}, errors)).is_null()
	assert_int(errors.size()).is_greater_equal(6)
	var focus: ItemState = _item({"name": "Orb", "slot": "focus", "damage_min": 2, "damage_max": 4, "damage_type": "physical"})
	assert_str(focus.slot).is_equal("offhand")
	assert_str(focus.damage_type).is_equal("magical")
	assert_bool(focus.is_focus()).is_true()


func test_sell_value_and_money_text() -> void:
	assert_int(_item({"name": "x", "value_copper": 1234}).sell_value_copper()).is_equal(493)
	assert_str(Money.format(0)).is_equal("0 copper")
	assert_str(Money.format(Money.from_parts(5, 0, 2, 0, 1))).is_equal("1 arcanite, 2 gold, 5 copper")


func test_requirements_block_equipping() -> void:
	var c: CharacterState = CharacterState.new()
	c.add_item(_chest())
	var result: ActionResult = c.equip("Plate")
	assert_bool(result.ok).is_false()
	assert_str(result.message).contains("level 10")
	c.add_item(_item({"name": "Paladin Helm", "slot": "helmet", "requirements": {"class": "Paladin"}}))
	assert_bool(c.equip("Paladin Helm").ok).is_false()
	c.grant_class("Paladin")
	assert_bool(c.equip("Paladin Helm").ok).is_true()


func test_two_hander_and_one_hander_swap() -> void:
	var c: CharacterState = CharacterState.new()
	c.add_item(_item({"name": "Sword", "slot": "onehand", "damage_min": 2, "damage_max": 5}))
	c.add_item(_item({"name": "Buckler", "slot": "shield", "is_shield": true, "armor": 10}))
	c.add_item(_item({"name": "Maul", "slot": "twohand", "damage_min": 4, "damage_max": 9}))
	c.equip("Sword")
	c.equip("Buckler")
	var result: ActionResult = c.equip("Maul")
	assert_array(result.details["moved_back"] as Array).contains_exactly_in_any_order(["Sword", "Buckler"])
	assert_str(c.main_weapon().name).is_equal("Maul")
	c.equip("Sword")
	assert_object(c.equipped["twohand"]).is_null()
	assert_str(c.main_weapon().name).is_equal("Sword")


func test_rings_fill_both_ring_slots() -> void:
	var c: CharacterState = CharacterState.new()
	c.add_item(_item({"name": "Ring A", "slot": "ring"}))
	c.add_item(_item({"name": "Ring B", "slot": "ring"}))
	assert_str(str(c.equip("Ring A").details["slot"])).is_equal("ring1")
	assert_str(str(c.equip("Ring B").details["slot"])).is_equal("ring2")
	assert_bool(c.unequip("ring").ok).is_true()
	assert_object(c.equipped["ring1"]).is_null()
	assert_bool(c.unequip("Ring B").ok).is_true()
	assert_bool(c.unequip("ring").ok).is_false()


func test_gear_survives_save_and_load() -> void:
	var c: CharacterState = _hero()
	c.add_item(_chest())
	c.add_item(_ring())
	c.equip("Plate")
	var loaded: CharacterState = CharacterState.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())) as Dictionary)
	assert_dict(loaded.to_dict()).is_equal(c.to_dict())
	assert_int(loaded.max_hp()).is_equal(c.max_hp())
