# ArmyState: 15 slots, a commander and at least 2 troops to march, several heroes, Leadership,
# the commander passing on when they fall, leaderless armies and saving.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")


func _army_with(heroes: Array, troop_ids: Array) -> ArmyState:
	var army: ArmyState = ArmyState.create("army_1", "First Army")
	for pair: Variant in heroes:
		army.add_hero((pair as Array)[0] as CharacterState, str((pair as Array)[1]), str((pair as Array)[2]) if (pair as Array).size() > 2 else "")
	for troop_id: Variant in troop_ids:
		army.add_troop(TroopState.create(str(troop_id)))
	return army


func test_a_commander_and_two_troops_are_needed() -> void:
	var army: ArmyState = _army_with([], ["militia", "archer"])
	assert_str(army.assembly_problem()).contains("commander")
	army.add_hero(KIT.hero("Lead"), ArmyState.KIND_PLAYER)
	assert_str(army.commander().name).is_equal("Lead")
	assert_str(army.assembly_problem()).is_empty()
	army.remove_troop(army.troops[0])
	assert_str(army.assembly_problem()).contains("at least 2 troops")


func test_heroes_and_troops_share_fifteen_slots() -> void:
	var army: ArmyState = _army_with([[KIT.hero("Lead"), "player"], [KIT.hero("Ally"), "champion"]], [])
	for _i: int in range(13):
		assert_bool(army.add_troop(TroopState.create("militia")).ok).is_true()
	assert_int(army.slots_used()).is_equal(15)
	var full: ActionResult = army.add_troop(TroopState.create("militia"))
	assert_bool(full.ok).is_false()
	assert_str(full.message).contains("full")
	assert_bool(army.add_hero(KIT.hero("Late"), "adventurer").ok).is_false()


func test_hero_kinds_are_checked() -> void:
	var army: ArmyState = ArmyState.create("a", "A")
	assert_bool(army.add_hero(KIT.hero("Odd"), "wizard").ok).is_false()
	assert_bool(army.add_hero(KIT.hero("Cap"), ArmyState.KIND_GENERIC, "tavern").ok).is_false()
	assert_bool(army.add_hero(KIT.hero("Cap"), ArmyState.KIND_GENERIC, "archery_range").ok).is_true()
	assert_bool(army.add_hero(KIT.hero("Cap"), ArmyState.KIND_PLAYER).ok).is_false()


func test_leadership_is_the_highest_standing_hero() -> void:
	var army: ArmyState = _army_with([[KIT.hero("Lead", {"Leadership": 10}), "player"],
		[KIT.hero("Ally", {"Leadership": 40}), "champion"]], ["militia", "archer"])
	assert_int(army.leadership()).is_equal(40)


func test_the_next_hero_takes_command_then_the_army_is_leaderless() -> void:
	var lead: CharacterState = KIT.hero("Lead", {"Leadership": 50}, {"hp": 0})
	var ally: CharacterState = KIT.hero("Ally", {"Leadership": 20})
	var army: ArmyState = _army_with([[lead, "player"], [ally, "champion"]], ["militia", "archer"])
	assert_str(army.succeed_commander()).is_equal("ally")
	assert_int(army.leadership()).is_equal(20)
	assert_bool(army.leaderless).is_false()
	var removed: PackedStringArray = army.remove_fallen()
	assert_array(Array(removed)).contains(["Lead"])
	army.remove_hero("ally")
	assert_bool(army.leaderless).is_true()
	assert_bool(army.can_only_march_home()).is_true()
	assert_int(army.leadership()).is_equal(0)


func test_destroyed_regiments_leave_after_battle() -> void:
	var army: ArmyState = _army_with([[KIT.hero("Lead"), "player"]], ["militia", "archer"])
	army.troops[0].take_damage(100000)
	army.remove_fallen()
	assert_int(army.troops.size()).is_equal(1)
	assert_str(army.troops[0].troop_id).is_equal("archer")


func test_hero_buffs_and_a_building_captain_boost_damage() -> void:
	var army: ArmyState = _army_with([[KIT.hero("Lead"), "player"], [KIT.hero("Cap"), "generic", "archery_range"]],
		["militia", "archer"])
	assert_float(army.damage_bonus(army.troops[0])).is_equal(5.0)   # player 5, captain 0
	assert_float(army.damage_bonus(army.troops[1])).is_equal(20.0)  # + archery captain 15 on archers


func test_generic_commanders_are_trained_at_military_buildings() -> void:
	var captain: CharacterState = ArmyCommanders.train("archery_range", "cap_1", GameRng.from_seed(3))
	assert_str(captain.name).is_equal("Archery Captain")
	assert_str(captain.class_path.class_id()).is_equal("scout")
	assert_int(captain.level).is_equal(3)
	assert_int(captain.total_stat("Leadership")).is_greater_equal(30)
	var errors: Array[String] = []
	assert_object(ArmyCommanders.train("tavern", "x", GameRng.from_seed(1), "", errors)).is_null()
	assert_str(errors[0]).contains("tavern")


func test_an_army_round_trips() -> void:
	var army: ArmyState = _army_with([[KIT.hero("Lead"), "player"], [KIT.hero("Cap"), "generic", "barracks"]],
		["militia", "archer", "knight"])
	army.troops[1].take_damage(123)
	var copy: ArmyState = ArmyState.from_dict(army.to_dict())
	assert_dict(copy.to_dict()).is_equal(army.to_dict())
