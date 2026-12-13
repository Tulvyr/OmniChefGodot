# UnitOrders: Hold, Guard area, Target and Kite play a unit's turn for it in both battles; Kite
# is for ranged units only; a Target order ends when its target is gone; auto battle hands a
# side to the AI and back. Dice of 0.5 keep damage spread at 0 and stop anyone fleeing.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")


func after_test() -> void:
	GameDataStore.reset_shared()


## A battle on the army grid between regiments ([troop id, percent, cell label]); nobody is on AI.
func _battle(left: Array, right: Array) -> ArmyBattle:
	var map: HexMap = HexMap.new(HexGrid.army())
	var armies: Array[ArmyState] = [ArmyState.create("a", "Left"), ArmyState.create("b", "Right")]
	var cells: Array = [[], []]
	for index: int in range(2):
		for spec: Variant in [left, right][index]:
			var troop: Array = spec as Array
			armies[index].add_troop(TroopState.create(str(troop[0]), "Common", "", float(troop[1])))
			(cells[index] as Array).append(map.grid.cell_of(str(troop[2])))
	var dice: Array[float] = []
	for roll: Variant in KIT.rolls(0.5, 300):
		dice.append(float(roll))
	return ArmyBattle.create(map, armies[0], cells[0], armies[1], cells[1], GameRng.scripted(dice),
		{"ai_a": false, "ai_b": false})


## Let everyone else wait until it's [param key]'s turn.
func _until_turn_of(battle: ArmyBattle, key: String) -> void:
	for _i: int in range(20):
		if battle.current().key == key:
			return
		battle.wait()


func _gap(battle: ArmyBattle, a: String, b: String) -> int:
	return battle.distance(battle.fighter(a), battle.fighter(b))


func test_kite_steps_away_then_shoots() -> void:
	var battle: ArmyBattle = _battle([["archer", 100, "J10"]], [["militia", 100, "J12"]])
	_until_turn_of(battle, "archer")
	assert_bool(UnitOrders.give(battle, battle.fighter("archer"), UnitOrders.KITE).ok).is_true()
	assert_bool(UnitOrders.take_turn(battle).ok).is_true()
	assert_int(_gap(battle, "archer", "militia")).is_greater(2)
	assert_int(battle.fighter("militia").soldiers()).is_less(80)
	assert_str(UnitOrders.letter(battle.fighter("archer"))).is_equal("K")


func test_only_ranged_units_can_kite() -> void:
	var battle: ArmyBattle = _battle([["militia", 100, "J10"]], [["militia", 100, "J14"]])
	var refused: ActionResult = UnitOrders.give(battle, battle.fighter("militia"), UnitOrders.KITE)
	assert_bool(refused.ok).is_false()
	assert_bool(UnitOrders.has_order(battle.fighter("militia"))).is_false()


func test_hold_defends_in_place_and_attacks_what_is_in_reach() -> void:
	var battle: ArmyBattle = _battle([["militia", 100, "J10"]], [["militia", 100, "J14"]])
	_until_turn_of(battle, "militia")
	var start: Vector2i = battle.cell_of(battle.fighter("militia"))
	UnitOrders.give(battle, battle.fighter("militia"), UnitOrders.HOLD)
	UnitOrders.take_turn(battle)
	assert_bool(battle.fighter("militia").defending).is_true()
	assert_that(battle.cell_of(battle.fighter("militia"))).is_equal(start)
	# The enemy walks up next to it; next turn it attacks without moving.
	_until_turn_of(battle, "militia_2")
	battle.move(battle.map.grid.cell_of("J12"))
	battle.wait()
	_until_turn_of(battle, "militia")
	if _gap(battle, "militia", "militia_2") == 1:
		UnitOrders.take_turn(battle)
		assert_int(battle.fighter("militia_2").soldiers()).is_less(80)
		assert_that(battle.cell_of(battle.fighter("militia"))).is_equal(start)


func test_guard_attacks_only_enemies_inside_its_area() -> void:
	var far: ArmyBattle = _battle([["militia", 100, "J10"]], [["militia", 100, "J16"]])
	_until_turn_of(far, "militia")
	UnitOrders.give(far, far.fighter("militia"), UnitOrders.GUARD)
	assert_str(UnitOrders.describe(far.fighter("militia"))).is_equal("Guard area (radius 3)")
	UnitOrders.take_turn(far)
	assert_int(far.fighter("militia_2").soldiers()).is_equal(80)
	assert_bool(far.fighter("militia").defending).is_true()
	var near: ArmyBattle = _battle([["militia", 100, "J10"]], [["militia", 100, "J13"]])
	_until_turn_of(near, "militia")
	UnitOrders.give(near, near.fighter("militia"), UnitOrders.GUARD)
	UnitOrders.take_turn(near)
	assert_int(near.fighter("militia_2").soldiers()).is_less(80)


func test_target_hunts_its_target_then_the_order_ends() -> void:
	var battle: ArmyBattle = _battle([["militia", 100, "J10"]], [["militia", 100, "H10"], ["archer", 1, "J12"]])
	_until_turn_of(battle, "militia")
	assert_bool(UnitOrders.give(battle, battle.fighter("militia"), UnitOrders.TARGET, "militia").ok).is_false()
	assert_bool(UnitOrders.give(battle, battle.fighter("militia"), UnitOrders.TARGET, "archer").ok).is_true()
	assert_str(UnitOrders.describe(battle.fighter("militia"), battle)).is_equal("Target: Archer")
	UnitOrders.take_turn(battle)
	assert_int(battle.fighter("militia_2").soldiers()).is_equal(80)
	assert_bool(battle.fighter("archer").is_active()).is_false()
	_until_turn_of(battle, "militia")
	assert_object(UnitOrders.take_turn(battle)).is_null()
	assert_bool(UnitOrders.has_order(battle.fighter("militia"))).is_false()


func test_the_army_ai_follows_a_standing_order_first() -> void:
	var battle: ArmyBattle = _battle([["militia", 100, "J10"]], [["militia", 100, "J16"]])
	UnitOrders.set_side_auto(battle, ArmyBattle.SIDE_A, true)
	assert_bool(UnitOrders.side_auto(battle, ArmyBattle.SIDE_A)).is_true()
	_until_turn_of(battle, "militia")
	var start: Vector2i = battle.cell_of(battle.fighter("militia"))
	UnitOrders.give(battle, battle.fighter("militia"), UnitOrders.HOLD)
	ArmyAI.take_turn(battle)
	assert_that(battle.cell_of(battle.fighter("militia"))).is_equal(start)
	UnitOrders.set_side_auto(battle, ArmyBattle.SIDE_A, false)
	assert_bool(UnitOrders.side_auto(battle, ArmyBattle.SIDE_A)).is_false()
	assert_bool(battle.fighter("militia").controlled_by_ai).is_false()


func test_orders_work_in_the_party_battle_too() -> void:
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 5})
	var foe: CharacterState = KIT.hero("Foe")
	var battle: PartyBattle = KIT.battle([[hero, "F8"]], [[foe, "F5"]], KIT.rolls(0.99))
	assert_str(battle.current().side).is_equal(PartyBattle.SIDE_PARTY)
	var me: BattleUnit = battle.current()
	var them: BattleUnit = battle.opponents(me)[0]
	assert_bool(UnitOrders.give(battle, me, UnitOrders.KITE).ok).is_false()
	assert_bool(UnitOrders.give(battle, me, UnitOrders.TARGET, them.key).ok).is_true()
	assert_bool(UnitOrders.take_turn(battle).ok).is_true()
	assert_int(battle.distance(me, them)).is_equal(1)
	UnitOrders.clear(me)
	assert_str(UnitOrders.describe(me)).is_equal("Manual")
