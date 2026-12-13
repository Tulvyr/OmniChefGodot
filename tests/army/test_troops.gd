# Troop types (TroopCatalog) and regiments (TroopState): soldiers by type, speed, reach, stats
# by tier and quality, and how damage kills a share of a regiment.
extends GdUnitTestSuite


func test_soldiers_speed_and_reach_follow_the_combat_type() -> void:
	assert_str(TroopCatalog.combat_type("archer")).is_equal("ranged")
	assert_int(TroopCatalog.soldiers("archer")).is_equal(120)
	assert_int(TroopCatalog.soldiers("militia")).is_equal(80)
	assert_int(TroopCatalog.soldiers("scout_rider")).is_equal(40)
	assert_int(TroopCatalog.speed("swordsman")).is_equal(2)
	assert_int(TroopCatalog.speed("archer")).is_equal(2)
	assert_int(TroopCatalog.speed("knight")).is_equal(4)
	assert_int(TroopCatalog.speed("bombard_crew")).is_equal(1)
	assert_int(TroopCatalog.speed("sapper")).is_equal(1)
	assert_int(TroopCatalog.speed("bound_beast")).is_equal(1)
	assert_int(TroopCatalog.reach("archer")).is_equal(4)
	assert_int(TroopCatalog.reach("spearman")).is_equal(1)


func test_every_troop_has_a_known_combat_type_with_stats_for_its_tier() -> void:
	var types: Dictionary = GameDataStore.shared().dict_value("army/troop_combat", "TYPES")
	var stats: Dictionary = GameDataStore.shared().dict_value("army/troop_combat", "STATS")
	var roles: Dictionary = GameDataStore.shared().dict_value("army/troop_combat", "ROLE_TYPES")
	for troop_id: String in TroopCatalog.ids():
		assert_bool(roles.has(TroopCatalog.role(troop_id))).override_failure_message("%s's role has no type" % troop_id).is_true()
		var type_id: String = TroopCatalog.combat_type(troop_id)
		assert_bool(types.has(type_id)).is_true()
		assert_bool((stats[type_id] as Dictionary).has(TroopCatalog.tier(troop_id))).is_true()


func test_tier_and_quality_raise_the_stats() -> void:
	var basic: Dictionary = TroopCatalog.combat_stats("militia")
	var professional: Dictionary = TroopCatalog.combat_stats("swordsman")
	assert_int(int(basic["hp_per_soldier"])).is_equal(10)
	assert_int(int(professional["hp_per_soldier"])).is_equal(13)
	assert_float(float(professional["armour_percent"])).is_greater(float(basic["armour_percent"]))
	var legendary: Dictionary = TroopCatalog.combat_stats("militia", "Legendary")
	assert_int(int(legendary["hp_per_soldier"])).is_equal(12)  # +16%, rounded
	assert_float(float(legendary["damage_per_soldier"])).is_equal_approx(1.16, 0.0001)


func test_spears_beat_horses() -> void:
	assert_float(TroopCatalog.bonus_against("spearman", "cavalry")).is_equal(50.0)
	assert_float(TroopCatalog.bonus_against("militia", "cavalry")).is_equal(0.0)


func test_damage_kills_a_share_of_the_soldiers() -> void:
	var troop: TroopState = TroopState.create("militia")
	assert_int(troop.soldiers()).is_equal(80)
	assert_int(troop.max_hp()).is_equal(800)
	troop.take_damage(205)
	assert_int(troop.soldiers()).is_equal(60)  # 595 HP: 59 whole soldiers and one hurt one
	troop.take_damage(10000)
	assert_bool(troop.is_destroyed()).is_true()
	assert_int(troop.soldiers()).is_equal(0)


func test_losses_split_into_wounded_and_dead() -> void:
	var troop: TroopState = TroopState.create("militia")
	troop.take_damage(200)
	troop.settle_losses(20, 0.4)
	assert_int(troop.soldiers()).is_equal(60)
	assert_int(troop.wounded).is_equal(8)
	assert_int(troop.dead()).is_equal(12)
	assert_int(troop.heal_wounded(100)).is_equal(8)
	assert_int(troop.soldiers()).is_equal(68)
	assert_int(troop.refill_dead()).is_equal(12)
	assert_int(troop.soldiers()).is_equal(80)


func test_a_regiment_can_be_bigger_or_smaller_and_round_trips() -> void:
	var troop: TroopState = TroopState.create("militia", "Rare", "Goblin Rabble", 125.0)
	assert_int(troop.max_soldiers).is_equal(100)
	assert_str(troop.display_name()).is_equal("Goblin Rabble")
	troop.take_damage(333)
	var copy: TroopState = TroopState.from_dict(troop.to_dict())
	assert_dict(copy.to_dict()).is_equal(troop.to_dict())


func test_unknown_troop_type_is_an_error() -> void:
	var errors: Array[String] = []
	assert_object(TroopState.create("dragon", "Common", "", 100.0, errors)).is_null()
	assert_str(errors[0]).contains("dragon")
