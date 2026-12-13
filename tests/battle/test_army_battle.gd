# ArmyBattle: regiments lose soldiers to damage and hit weaker when hurt, heavy losses may make
# them flee (less often with Leadership), commanders pass on command when they fall, Rally,
# retreats, and what the armies keep afterwards. Dice of 0.5 make the damage spread 0 and no
# flee (at Leadership 0 the chance is exactly 50%).
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")


func after_test() -> void:
	GameDataStore.reset_shared()


## An army of [param heroes] ([CharacterState, kind]) and [param troops] ([troop id, percent]).
func _army(army_id: String, heroes: Array, troops: Array) -> ArmyState:
	var army: ArmyState = ArmyState.create(army_id, army_id.capitalize())
	for pair: Variant in heroes:
		army.add_hero((pair as Array)[0] as CharacterState, str((pair as Array)[1]))
	for pair: Variant in troops:
		army.add_troop(TroopState.create(str((pair as Array)[0]), "Common", "", float((pair as Array)[1])))
	return army


## A battle on the army grid; cells are labels (heroes first, then troops, per army).
func _battle(a: ArmyState, cells_a: Array, b: ArmyState, cells_b: Array, dice: Array) -> ArmyBattle:
	var map: HexMap = HexMap.new(HexGrid.army())
	var scripted: Array[float] = []
	for roll: Variant in dice:
		scripted.append(float(roll))
	var to_cells: Callable = func(labels: Array) -> Array:
		var cells: Array = []
		for label: Variant in labels:
			cells.append(map.grid.cell_of(str(label)))
		return cells
	return ArmyBattle.create(map, a, to_cells.call(cells_a), b, to_cells.call(cells_b), GameRng.scripted(scripted),
		{"ai_a": false, "ai_b": false})


func test_damage_kills_a_share_and_hurt_regiments_hit_weaker() -> void:
	var a: ArmyState = _army("left", [], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["militia", 100]])
	var battle: ArmyBattle = _battle(a, ["J10"], b, ["J11"], [0.9, 0.1] + KIT.rolls(0.5))
	assert_str(battle.current().key).is_equal("militia")
	var first: ActionResult = battle.attack("militia_2")
	assert_bool(first.ok).is_true()
	# 80 soldiers × 2 damage = 160, less 20% armour = 128 HP: 12 fall; it hits back at half strength.
	assert_int(b.troops[0].soldiers()).is_equal(68)
	assert_int(a.troops[0].soldiers()).is_equal(75)
	assert_str(first.message).contains("12 soldiers fall")
	var before: int = a.troops[0].hp
	battle.attack("militia")
	# 68 soldiers hit for 109, less than the 128 a full regiment did.
	assert_int(before - a.troops[0].hp).is_equal(109)


func test_a_heavy_loss_can_make_a_regiment_flee() -> void:
	var a: ArmyState = _army("left", [], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["militia", 25]])
	var battle: ArmyBattle = _battle(a, ["J10"], b, ["J11"], [0.9, 0.1, 0.5, 0.2])
	var fled: Array = []
	battle.troop_fled.connect(func(key: String) -> void: fled.append(key))
	var result: ActionResult = battle.attack("militia_2")
	assert_str(result.message).contains("flees the field")
	assert_array(fled).is_equal(["militia_2"])
	assert_bool(battle.map.has_occupant("militia_2")).is_false()
	assert_str(battle.outcome).is_equal(ArmyBattle.OUTCOME_VICTORY)
	assert_array(Array(battle.result()["fled"][ArmyBattle.SIDE_B])).is_equal(["Militia"])
	assert_int(b.troops.size()).is_equal(1)  # it fled, so it stays in its army


func test_leadership_makes_a_regiment_hold() -> void:
	var a: ArmyState = _army("left", [], [["militia", 100]])
	var b: ArmyState = _army("right", [[KIT.hero("Chief", {"Leadership": 100}), "adventurer"]], [["militia", 25]])
	var battle: ArmyBattle = _battle(a, ["J10"], b, ["A1", "J11"], [0.9, 0.5, 0.1, 0.5, 0.3] + KIT.rolls(0.5))
	assert_int(battle.leadership(ArmyBattle.SIDE_B)).is_equal(100)
	var result: ActionResult = battle.attack("militia_2")
	assert_str(result.message).contains("holds firm (25% chance to flee)")
	assert_bool(battle.fighter("militia_2").fled).is_false()


func test_the_next_hero_takes_command_when_the_commander_falls() -> void:
	var a: ArmyState = _army("left", [[KIT.hero("Lead", {"Leadership": 50}, {"hp": 1}), "player"],
		[KIT.hero("Second", {"Leadership": 20}), "champion"]], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["scout_rider", 100]])
	var battle: ArmyBattle = _battle(a, ["J10", "A1", "Z1"], b, ["J11"], KIT.rolls(0.5))
	assert_str(battle.current().key).is_equal("scout_rider")
	var fell: Array = []
	battle.hero_fell.connect(func(key: String, successor: String) -> void: fell.append([key, successor]))
	var result: ActionResult = battle.attack("lead")
	assert_str(result.message).contains("Second takes command (Leadership 20)")
	assert_array(fell).is_equal([["lead", "second"]])
	assert_str(a.commander_id).is_equal("second")
	assert_int(battle.leadership(ArmyBattle.SIDE_A)).is_equal(20)


func test_an_army_with_no_hero_left_is_leaderless() -> void:
	var a: ArmyState = _army("left", [[KIT.hero("Lead", {"Leadership": 50}, {"hp": 1}), "player"]], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["scout_rider", 100]])
	var battle: ArmyBattle = _battle(a, ["J10", "Z1"], b, ["J11"], KIT.rolls(0.5))
	assert_str(battle.attack("lead").message).contains("no one left to lead it")
	assert_int(battle.leadership(ArmyBattle.SIDE_A)).is_equal(0)
	assert_str(battle.current().key).is_equal("militia")
	battle.retreat()
	assert_str(battle.outcome).is_equal(ArmyBattle.OUTCOME_RETREATED)
	assert_bool(bool(battle.result()["leaderless"][ArmyBattle.SIDE_A])).is_true()
	assert_int(a.heroes.size()).is_equal(0)  # the fallen leave the army
	assert_bool(a.can_only_march_home()).is_true()


func test_a_retreat_costs_some_soldiers_and_splits_losses_into_wounded_and_dead() -> void:
	var a: ArmyState = _army("left", [], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["militia", 100]])
	var battle: ArmyBattle = _battle(a, ["J10"], b, ["J20"], [0.9, 0.1])
	assert_bool(battle.retreat().ok).is_true()
	assert_int(a.troops[0].soldiers()).is_equal(76)  # 5% of 80
	assert_int(a.troops[0].wounded).is_equal(1)       # 40% of 4
	assert_int(a.troops[0].dead()).is_equal(3)
	assert_bool(battle.attack("militia_2").ok).is_false()


func test_a_hero_rallies_a_battered_regiment() -> void:
	var a: ArmyState = _army("left", [[KIT.hero("Lead"), "player"]], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["militia", 100]])
	var battle: ArmyBattle = _battle(a, ["J8", "J10"], b, ["J11"], [0.5, 0.1, 0.9] + KIT.rolls(0.5))
	assert_str(battle.current().key).is_equal("militia_2")
	battle.attack("militia")
	var hurt: int = a.troops[0].soldiers()
	assert_int(hurt).is_less(80)
	battle.wait()  # the left militia
	assert_str(battle.current().key).is_equal("lead")
	assert_array(battle.rally_targets(battle.current())).has_size(1)
	var rallied: ActionResult = battle.rally("militia")
	assert_bool(rallied.ok).is_true()
	assert_int(a.troops[0].soldiers()).is_greater(hurt)
	assert_int(a.troops[0].hp).is_less_equal(800)
	assert_bool(battle.ability_ready(battle.fighter("lead"), "rally")).is_false()


func test_a_hero_cuts_down_several_soldiers() -> void:
	var a: ArmyState = _army("left", [[KIT.hero("Lead", {"Strength": 10}), "player"]], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["militia", 100]])
	var battle: ArmyBattle = _battle(a, ["J10", "A1"], b, ["J11"], [0.5, 0.1, 0.05] + KIT.rolls(0.5))
	battle.wait()
	battle.wait()
	assert_str(battle.current().key).is_equal("lead")
	var hit: ActionResult = battle.attack("militia_2")
	assert_bool(hit.ok).is_true()
	assert_int(b.troops[0].soldiers()).is_less_equal(78)


func test_reach_and_targets() -> void:
	var a: ArmyState = _army("left", [], [["archer", 100]])
	var b: ArmyState = _army("right", [], [["militia", 100]])
	var battle: ArmyBattle = _battle(a, ["J10"], b, ["J14"], [0.9, 0.1] + KIT.rolls(0.5))
	assert_array(battle.targets(battle.current())).has_size(1)
	assert_str(battle.attack("militia").message).contains("shoots")
	assert_str(battle.attack("archer").message).contains("too far")


func test_the_winners_heroes_gain_experience() -> void:
	var a: ArmyState = _army("left", [[KIT.hero("Lead"), "player"]], [["militia", 100]])
	var b: ArmyState = _army("right", [], [["militia", 25]])
	var battle: ArmyBattle = _battle(a, ["A1", "J10"], b, ["J11"], [0.5, 0.9, 0.1, 0.5, 0.2])
	battle.attack("militia_2")
	assert_str(battle.outcome).is_equal(ArmyBattle.OUTCOME_VICTORY)
	assert_int(int(battle.result()["experience"]["lead"])).is_equal(13)
