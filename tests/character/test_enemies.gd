# Enemies, creatures, enemy groups and the encounter tracker. Fixed numbers were computed with
# the Python game.
extends GdUnitTestSuite


func _ogre() -> EnemyState:
	var errors: Array[String] = []
	var club: ItemState = ItemState.create({"name": "Club", "slot": "twohand", "quality": "Rare", "damage_min": 30, "damage_max": 50})
	var armor_set: ItemState = ItemState.create({"name": "Set", "slot": "none", "quality": "Rare", "armor": 300, "armor_type": "mail"})
	var ogre: EnemyState = EnemyState.create({"name": "Ogre", "enemy_type": "brute", "rank": "Elite", "level": 30,
		"base_stats": {"Strength": 20, "Agility": 5, "Vitality": 18, "Intellect": 3, "Will": 6,
			"Resilience": 9, "Versatility": 4, "Mastery": 3},
		"equipment": {"twohand": club, "armor_set": armor_set},
		"hp_multiplier": 1.95, "mana_multiplier": 0.05, "armor_multiplier": 1.1}, errors)
	assert_array(errors).is_empty()
	return ogre


func test_progression_budget_matches_python() -> void:
	var budgets: Array[int] = []
	for level: int in [1, 5, 6, 23, 50, 100]:
		budgets.append(EnemyGenerator.progression_budget(level))
	assert_array(budgets).is_equal([18, 26, 26, 48, 78, 136])
	assert_that(EnemyGenerator.level_band(23)).is_equal(Vector2i(21, 25))


func test_stat_ranges_match_python() -> void:
	var brute: Dictionary = EnemyGenerator.stat_ranges("Brute", 23, "Standard")
	assert_that(brute["Strength"]).is_equal(Vector2i(6, 12))
	assert_that(brute["Resilience"]).is_equal(Vector2i(4, 9))
	assert_that(brute["Mastery"]).is_equal(Vector2i(1, 4))
	assert_that(brute["Leadership"]).is_equal(Vector2i.ZERO)
	var caster: Dictionary = EnemyGenerator.stat_ranges("Caster", 60, "Boss")
	assert_that(caster["Intellect"]).is_equal(Vector2i(14, 25))
	assert_that(caster["Will"]).is_equal(Vector2i(9, 18))
	assert_that(caster["Strength"]).is_equal(Vector2i(4, 8))


func test_weighted_distribution_matches_python() -> void:
	var weights: Dictionary = EnemyGenerator.template("Rogue")["stat_weights"] as Dictionary
	var keys: PackedStringArray = PackedStringArray(["Strength", "Agility", "Vitality", "Intellect", "Will",
		"Versatility", "Resilience", "Sense", "Luck", "Mastery"])
	var minimums: Dictionary = {"Strength": 1, "Agility": 1, "Vitality": 1, "Intellect": 1, "Will": 1}
	assert_dict(EnemyGenerator.weighted_distribution(37, weights, keys, minimums)).is_equal({
		"Strength": 4, "Agility": 6, "Vitality": 4, "Intellect": 3, "Will": 3,
		"Versatility": 4, "Resilience": 2, "Sense": 4, "Luck": 4, "Mastery": 3})


func test_enemy_numbers_match_python() -> void:
	var ogre: EnemyState = _ogre()
	assert_int(ogre.max_hp()).is_equal(810)
	assert_int(ogre.max_mana()).is_equal(4)
	assert_int(ogre.total_armor()).is_equal(330)
	assert_float(ogre.physical_dr()).is_equal_approx(0.180328, 0.000001)
	assert_float(ogre.magic_dr()).is_equal_approx(0.043062, 0.000001)
	assert_float(ogre.compute_outgoing_damage(40)).is_equal_approx(49.92, 0.000001)
	assert_int(ogre.hp).is_equal(810)
	assert_int(ogre.take_damage(100)).is_equal(81)
	assert_int(ogre.hp).is_equal(729)
	assert_int(ogre.take_damage(100, "magical")).is_equal(95)
	assert_int(ogre.take_damage(50, "physical", false)).is_equal(50)
	assert_int(ogre.hp).is_equal(584)


func test_heal_and_mana_stay_in_bounds() -> void:
	var ogre: EnemyState = _ogre()
	ogre.take_damage(100, "physical", false)
	assert_int(ogre.heal(500)).is_equal(100)
	assert_int(ogre.spend_mana(10)).is_equal(4)
	assert_int(ogre.restore_mana(10)).is_equal(4)


func test_generated_enemies_follow_their_type_and_rank() -> void:
	var rng: GameRng = GameRng.from_seed(77)
	for enemy_type: String in EnemyState.types():
		for rank: String in EnemyState.ranks():
			var errors: Array[String] = []
			var enemy: EnemyState = EnemyGenerator.generate_enemy(enemy_type, 23, rank, rng, {}, errors)
			assert_array(errors).is_empty()
			assert_str(enemy.enemy_type).is_equal(enemy_type)
			assert_int(int(enemy.base_stats["Leadership"])).is_equal(0)
			for stat: String in StatFormulas.primary_stats():
				assert_int(int(enemy.base_stats[stat])).is_greater_equal(1)
			assert_bool(enemy.weapon() != null).is_true()
			assert_bool(enemy.equipment.has("armor_set")).is_true()
			assert_int(enemy.hp).is_equal(enemy.max_hp())


func test_caster_gets_a_magical_weapon_and_focus() -> void:
	var caster: EnemyState = EnemyGenerator.generate_enemy("Caster", 40, "Standard", GameRng.from_seed(5))
	assert_str(caster.weapon().damage_type).is_equal("magical")
	assert_bool((caster.equipment["offhand"] as ItemState).is_shield).is_false()
	var range_: Vector2i = caster.weapon_damage_range()
	assert_int(range_.y).is_greater(caster.weapon().damage_max)


func test_full_and_no_equipment_modes() -> void:
	var full: EnemyState = EnemyGenerator.generate_enemy("Tank", 20, "Elite", GameRng.from_seed(9), {"equipment_mode": "full"})
	for slot: String in ["helmet", "chest", "gloves", "belt", "pants", "shoes"]:
		assert_bool(full.equipment.has(slot)).is_true()
	assert_str((full.equipment["chest"] as ItemState).armor_type).is_equal("plate")
	var bare: EnemyState = EnemyGenerator.generate_enemy("Rogue", 20, "Minion", GameRng.from_seed(9), {"equipment_mode": "none"})
	assert_bool(bare.equipment.is_empty()).is_true()
	assert_int(bare.weapon_damage_range().y).is_equal(0)


func test_same_seed_makes_the_same_enemy() -> void:
	var a: EnemyState = EnemyGenerator.generate_enemy("Soldier", 33, "Boss", GameRng.from_key("camp:1"))
	var b: EnemyState = EnemyGenerator.generate_enemy("Soldier", 33, "Boss", GameRng.from_key("camp:1"))
	assert_that(a.to_dict()).is_equal(b.to_dict())


func test_bad_enemy_requests_are_refused() -> void:
	var rng: GameRng = GameRng.from_seed(1)
	var errors: Array[String] = []
	assert_object(EnemyGenerator.generate_enemy("Dragonlord", 10, "Standard", rng, {}, errors)).is_null()
	assert_array(errors).is_not_empty()
	errors.clear()
	assert_object(EnemyGenerator.generate_enemy("Brute", 10, "Overlord", rng, {}, errors)).is_null()
	errors.clear()
	assert_object(EnemyGenerator.generate_enemy("Brute", 10, "Boss", rng, {"creature_kind": "robot"}, errors)).is_null()


func test_enemy_save_round_trip() -> void:
	var ogre: EnemyState = _ogre()
	ogre.take_damage(100)
	var data: Dictionary = JSON.parse_string(JSON.stringify(ogre.to_dict(), "", true, true)) as Dictionary
	var loaded: EnemyState = EnemyState.from_dict(data)
	assert_that(loaded.to_dict()).is_equal(ogre.to_dict())
	assert_int(loaded.hp).is_equal(729)


func test_creature_kinds() -> void:
	assert_str(Creatures.normalize(" Undead ")).is_equal("undead")
	assert_str(Creatures.normalize("robot")).is_equal("")
	assert_bool(Creatures.is_partless("humanoid")).is_true()
	assert_bool(Creatures.is_partless("beast")).is_false()
	var wolf: EnemyState = EnemyGenerator.generate_enemy("Skirmisher", 8, "Standard", GameRng.from_seed(2), {"creature_kind": "beast"})
	assert_str(wolf.creature_kind).is_equal("beast")


func test_group_and_tracker() -> void:
	var group: EnemyGroup = EnemyGenerator.generate_group("Soldier", 12, 3, "Standard", GameRng.from_seed(4))
	assert_str(group.name).is_equal("Soldiers")
	assert_array(group.enemies.map(func(e: EnemyState) -> String: return e.name)).is_equal(["Soldier 1", "Soldier 2", "Soldier 3"])
	var tracker: EnemyTracker = EnemyTracker.new("Ambush")
	tracker.add_group(group)
	assert_array(tracker.enemies.keys()).is_equal(["E0001", "E0002", "E0003"])
	assert_bool(tracker.add_enemy(group.enemies[0]).ok).is_false()
	assert_bool(tracker.damage("Soldier 2", 100000, "physical", false).ok).is_true()
	assert_int(tracker.dead().size()).is_equal(1)
	assert_bool(tracker.damage("Nobody", 5).ok).is_false()
	var errors: Array[String] = []
	var loaded: EnemyTracker = EnemyTracker.from_dict(JSON.parse_string(JSON.stringify(tracker.to_dict(), "", true, true)) as Dictionary, errors)
	assert_array(errors).is_empty()
	assert_int(loaded.group("Soldiers").enemies.size()).is_equal(3)
	assert_int(loaded.remove_dead().size()).is_equal(1)
	assert_int(loaded.group("Soldiers").enemies.size()).is_equal(2)
	var fresh: EnemyState = EnemyGenerator.generate_enemy("Brute", 12, "Standard", GameRng.from_seed(5))
	loaded.add_enemy(fresh)
	assert_str(fresh.enemy_id).is_equal("E0004")


func test_loot_reads_generated_enemies() -> void:
	var boss: EnemyState = EnemyGenerator.generate_enemy("Healer", 30, "Boss", GameRng.from_seed(6))
	var drop: Loot.LootDrop = Loot.roll_enemy_loot(boss, GameRng.from_seed(6))
	var total: int = 0
	for consumable_id: String in drop.consumables:
		total += int(drop.consumables[consumable_id])
	assert_int(total).is_equal(2)
