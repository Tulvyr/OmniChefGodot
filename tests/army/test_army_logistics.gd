# ArmyLogistics: healing in a town, refills at a town that trains the troop at its quality or
# better (cost and time are the share lost), and daily upkeep.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const TOWN: Dictionary = {"buildings": {"archery_range": 1, "barracks": 4}, "troop_qualities": {"archer": "Rare"}}


## An archer regiment that lost 30 of its 120 soldiers (all dead) plus [param wounded] more wounded.
func _battered_archers(quality: String = "Common", wounded: int = 0) -> TroopState:
	var troop: TroopState = TroopState.create("archer", quality)
	troop.take_damage((30 + wounded) * troop.hp_per_soldier())
	troop.settle_losses(30 + wounded, float(wounded) / (30 + wounded))
	return troop


func test_refill_cost_and_time_are_the_share_lost() -> void:
	var troop: TroopState = _battered_archers()
	assert_float(ArmyLogistics.refill_share(troop)).is_equal_approx(0.25, 1e-9)
	assert_dict(ArmyLogistics.refill_cost(troop)).is_equal({"food": 5, "wood": 3, "copper": 25000})
	assert_int(ArmyLogistics.refill_minutes(troop)).is_equal(4)
	var result: ActionResult = ArmyLogistics.refill(troop, TOWN)
	assert_bool(result.ok).is_true()
	assert_int(int(result.details["soldiers"])).is_equal(30)
	assert_int(troop.soldiers()).is_equal(120)


func test_refills_need_the_building_and_the_quality() -> void:
	assert_str(ArmyLogistics.refill_problem(_battered_archers(), {"buildings": {}})).contains("archery range")
	assert_str(ArmyLogistics.refill_problem(_battered_archers("Epic"), TOWN)).contains("only up to Rare")
	assert_str(ArmyLogistics.refill_problem(_battered_archers("Rare"), TOWN)).is_empty()
	var crossbows: TroopState = TroopState.create("crossbowman")
	crossbows.take_damage(50)
	crossbows.settle_losses(10, 0.0)
	assert_str(ArmyLogistics.refill_problem(crossbows, TOWN)).contains("level 4")


func test_wounded_and_heroes_heal_in_town() -> void:
	var army: ArmyState = ArmyState.create("a", "A")
	army.add_hero(KIT.hero("Lead", {}, {"hp": 1}), ArmyState.KIND_PLAYER)
	var troop: TroopState = _battered_archers("Common", 40)
	army.add_troop(troop)
	var healed: Dictionary = ArmyLogistics.heal_in_town(army, 1.0)
	assert_int(int(healed["soldiers"])).is_equal(30)  # 25% of 120 a day
	assert_int(troop.wounded).is_equal(10)
	assert_int(troop.dead()).is_equal(30)
	ArmyLogistics.heal_in_town(army, 3.0)
	assert_int(troop.wounded).is_equal(0)
	assert_int(army.heroes[0].hp).is_equal(army.heroes[0].max_hp())


func test_daily_upkeep_adds_up_regiments_and_captains() -> void:
	var army: ArmyState = ArmyState.create("a", "A")
	army.add_hero(KIT.hero("Cap"), ArmyState.KIND_GENERIC, "stables")
	army.add_troop(TroopState.create("knight"))
	army.add_troop(TroopState.create("militia"))
	assert_dict(ArmyLogistics.daily_upkeep(army)).is_equal({"food": 3, "copper": 12000, "arcane_crystal": 0})
