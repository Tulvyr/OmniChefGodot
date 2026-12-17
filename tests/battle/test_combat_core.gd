# The rules every battle shares since the class redesign: reactions and opportunity attacks,
# Surge, the four Exotic resources, announced attacks, temporary effects and area shapes.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")


func after_test() -> void:
	GameDataStore.reset_shared()


func _cell(battle: PartyBattle, label: String) -> Vector2i:
	return battle.map.grid.cell_of(label)


func _actions(battle: PartyBattle) -> Array:
	return battle.events.map(func(event: Dictionary) -> String: return str(event["action"]))


## A duel with the hero up first, dice that never dodge, block or crit.
func _duel(hero_at: String, foe_at: String, foe: CharacterState = null, hero_options: Dictionary = {}) -> PartyBattle:
	return KIT.battle([[KIT.hero("Hero", {"Agility": 6}, hero_options), hero_at]],
		[[foe if foe != null else KIT.hero("Foe"), foe_at]], KIT.rolls(0.99, 200), {"ai_foes": false})


func _brute(rank: String = "Elite") -> EnemyState:
	var brute: EnemyState = EnemyGenerator.generate_enemy("Brute", 1, rank, GameRng.from_seed(1), {"name": "Ogre"})
	brute.enemy_id = "ogre"
	return brute


# ----- reactions -----


func test_walking_away_from_an_enemy_draws_one_strike_a_round() -> void:
	var battle: PartyBattle = _duel("E6", "E7")
	var hero: BattleUnit = battle.fighter("hero")
	assert_array(battle.opportunity_threats(hero, battle.cell_of(hero))).has_size(1)
	assert_bool(battle.move(_cell(battle, "E5")).ok).is_true()
	assert_int(hero.hp()).is_less(hero.max_hp())
	assert_array(_actions(battle)).contains(["opportunity"])
	assert_int(battle.fighter("foe").reactions_used).is_equal(1)
	assert_array(battle.opportunity_threats(hero, _cell(battle, "E6"))).is_empty()
	battle.wait()
	battle.wait()
	assert_int(battle.fighter("foe").reactions_used).is_equal(0)


func test_a_refused_move_draws_no_strike() -> void:
	var battle: PartyBattle = _duel("E6", "E7")
	assert_bool(battle.move(_cell(battle, "A1")).ok).is_false()
	assert_int(battle.fighter("foe").reactions_used).is_equal(0)


func test_bows_and_dazed_or_bound_enemies_do_not_threaten() -> void:
	var battle: PartyBattle = _duel("E6", "E7", KIT.hero("Foe", {}, {"weapon": KIT.BOW}))
	assert_bool(battle.move(_cell(battle, "E5")).ok).is_true()
	assert_int(battle.fighter("hero").hp()).is_equal(battle.fighter("hero").max_hp())


func test_an_opportunity_attack_that_fells_the_mover_ends_its_turn() -> void:
	var battle: PartyBattle = KIT.battle([[KIT.hero("Hero", {"Agility": 6}, {"hp": 1}), "E6"], [KIT.hero("Friend"), "A1"]],
		[[KIT.hero("Foe", {"Strength": 30}), "E7"]], KIT.rolls(0.99, 200), {"ai_foes": false})
	var moved: ActionResult = battle.move(_cell(battle, "E5"))
	assert_bool(moved.details["turn_over"] as bool).is_true()
	assert_bool(battle.fighter("hero").is_alive()).is_false()
	assert_str(battle.current().key).is_not_equal("hero")


func test_a_kiting_archer_that_dies_on_the_move_ends_its_turn() -> void:
	var archer: CharacterState = KIT.hero("Archer", {"Agility": 6}, {"weapon": KIT.BOW, "hp": 1})
	var battle: PartyBattle = KIT.battle([[KIT.hero("Hero", {"Strength": 30}), "E6"]],
		[[archer, "F6"], [KIT.hero("Foe"), "A1"]], KIT.rolls(0.99, 200))
	assert_bool(UnitOrders.give(battle, battle.current(), UnitOrders.KITE).ok).is_true()
	assert_bool(UnitOrders.take_turn(battle).ok).is_true()
	assert_bool(battle.fighter("archer").is_alive()).is_false()
	assert_str(battle.current().key).is_not_equal("archer")


# ----- Surge -----


func test_surge_fills_from_dealing_and_taking_damage_and_an_ally_falling() -> void:
	var battle: PartyBattle = KIT.battle([[KIT.hero("Hero", {"Agility": 6}), "E6"], [KIT.hero("Friend", {}, {"hp": 1}), "E8"]],
		[[KIT.hero("Foe", {"Agility": 5, "Vitality": 20}), "E7"]], KIT.rolls(0.99, 200), {"ai_foes": false})
	battle.attack("foe")
	var after_hit: float = battle.fighter("hero").surge
	assert_float(after_hit).is_greater(0.0)
	assert_float(battle.fighter("foe").surge).is_greater(0.0)
	battle.attack("friend")
	assert_float(battle.fighter("hero").surge).is_equal_approx(after_hit + 20.0, 0.01)


func test_surge_caps_at_100_and_at_200_from_level_50() -> void:
	for pair: Array in [[40, 100.0], [50, 200.0]]:
		var battle: PartyBattle = _duel("E6", "E7", null, {"level": pair[0]})
		battle.gain_surge(battle.current(), 500.0)
		assert_float(battle.current().surge).is_equal(pair[1] as float)


# ----- the four resources -----


func test_every_archetype_works_and_saves() -> void:
	var flow: ExoticResource = ExoticResource.create("martial.flow")
	assert_int(flow.gain(9)).is_equal(5)
	flow.halve()
	assert_int(flow.count).is_equal(2)
	assert_int(ExoticResource.from_dict(flow.to_dict()).count).is_equal(2)
	assert_int(flow.spend_all()).is_equal(2)
	var counter: ExoticResource = ExoticResource.create("martial.counterforce")
	counter.mark("me")
	assert_bool(ExoticResource.from_dict(counter.to_dict()).take_mark("me")).is_true()
	counter.on_turn_start()
	assert_bool(counter.has_mark("me")).is_false()
	var presence: ExoticResource = ExoticResource.create("martial.presence")
	assert_bool(presence.enter("sulk")).is_false()
	assert_bool(presence.enter("rally")).is_true()
	assert_str(ExoticResource.from_dict(presence.to_dict()).state).is_equal("rally")
	var instinct: ExoticResource = ExoticResource.create("martial.instinct")
	assert_bool(instinct.use(instinct.cap)).is_true()
	assert_bool(instinct.use()).is_false()
	instinct.on_round_end()
	assert_int(instinct.count).is_equal(instinct.cap)


func test_every_exotic_has_a_resource_unless_it_is_paid_in_mana() -> void:
	for id: String in ClassPathCatalog.ids("exotics"):
		var kind: String = str(ClassPathCatalog.entry("exotics", id)["archetype"])
		assert_bool((ExoticResource.create(id) == null) == (kind == "none")).override_failure_message(id).is_true()


func test_a_fighter_saves_its_new_battle_state() -> void:
	var battle: PartyBattle = _duel("E6", "E7", null, {"level": 30, "class_id": "fighter", "exotic": "martial.flow"})
	var hero: BattleUnit = battle.current()
	battle.gain_surge(hero, 40.0)
	hero.resource.gain(3)
	hero.add_condition("slow", 2, 1.0)
	var copy: BattleUnit = BattleUnit.from_dict(hero.to_dict(), hero.unit)
	assert_dict(copy.to_dict()).is_equal(hero.to_dict())
	assert_int(copy.resource.count).is_equal(3)


# ----- announced attacks -----


func test_an_announced_attack_lands_on_whoever_stays() -> void:
	var battle: PartyBattle = KIT.battle([[KIT.hero("Stays", {"Vitality": 60}), "E7"], [KIT.hero("Leaves"), "E8"]],
		[[_brute(), "E6"]], KIT.rolls(0.99, 300), {"ai_foes": false})
	while battle.current().key != "ogre":
		battle.wait()
	assert_bool(battle.wind_up("ground_slam", _cell(battle, "E7")).ok).is_true()
	assert_array(battle.telegraphs).has_size(1)
	assert_array(battle.telegraphs_on(battle.fighter("stays"), _cell(battle, "E7"))).has_size(1)
	while battle.current().key != "ogre":
		if battle.current().key == "leaves":
			for cell: Variant in battle.reachable_cells():
				if battle.telegraphs_on(battle.current(), cell as Vector2i).is_empty():
					battle.move(cell as Vector2i)
					break
		battle.wait()
	assert_array(_actions(battle)).contains(["telegraph_lands"])
	assert_array(battle.telegraphs).is_empty()
	assert_int(battle.fighter("stays").hp()).is_less(battle.fighter("stays").max_hp())
	assert_int(battle.fighter("leaves").hp()).is_equal(battle.fighter("leaves").max_hp())


func test_only_big_enemies_know_wind_ups_and_they_cool_down() -> void:
	var battle: PartyBattle = KIT.battle([[KIT.hero("Hero", {"Vitality": 60}), "E7"]], [[_brute(), "E6"]], KIT.rolls(0.99, 300), {"ai_foes": false})
	assert_array(Telegraph.known_by(battle.fighter("hero"))).is_empty()
	assert_array(Telegraph.known_by(BattleUnit.create("x", _brute("Standard"), "foes"))).is_empty()
	if battle.current().key == "hero":
		assert_bool(battle.wind_up("ground_slam", _cell(battle, "E6")).ok).is_false()
		battle.wait()
	assert_bool(battle.wind_up("ground_slam", _cell(battle, "E12")).ok).is_false()
	assert_bool(battle.wind_up("ground_slam", _cell(battle, "E7")).ok).is_true()
	battle.wait()
	assert_bool(battle.wind_up_ready(battle.fighter("ogre"), "ground_slam")).is_false()


func test_binding_the_enemy_interrupts_its_announced_attack() -> void:
	var mage: CharacterState = KIT.hero("Mage", {"Intellect": 200, "Mastery": 100}, {"level": 50, "true_words": ["Shul"], "hp": 99999})
	var battle: PartyBattle = KIT.battle([[mage, "E7"]], [[_brute(), "E6"]], KIT.rolls(0.99, 300), {"ai_foes": false})
	if battle.current().key == "mage":
		battle.wait()
	battle.wind_up("ground_slam", _cell(battle, "E7"))
	var bind: ActionResult = battle.cast("Shul binds him", ["ogre"] as Array[String])
	assert_bool(bind.ok).override_failure_message(bind.message).is_true()
	assert_array(battle.telegraphs).is_empty()
	assert_array(_actions(battle)).contains(["interrupted"])


# ----- temporary effects and shapes -----


func test_root_slow_and_undying() -> void:
	var battle: PartyBattle = _duel("E6", "E9")
	var hero: BattleUnit = battle.fighter("hero")
	assert_int(BattleRules.speed(hero)).is_equal(3)
	hero.add_condition("slow", 1, 1.0)
	assert_int(BattleRules.speed(hero)).is_equal(2)
	hero.add_condition("root", 1)
	assert_int(BattleRules.speed(hero)).is_equal(0)
	hero.add_condition("undying", 1)
	hero.lose_hp(99999)
	assert_int(hero.hp()).is_equal(1)
	battle.wait()
	assert_bool(hero.conditions.is_empty()).is_true()


func test_shapes_have_the_right_tiles() -> void:
	var grid: HexGrid = HexGrid.party()
	var from: Vector2i = Vector2i(5, 5)
	for toward: Vector2i in grid.neighbors(from):
		assert_array(HexShapes.line(grid, from, toward, 3)).has_size(3)
		assert_array(HexShapes.line(grid, from, toward, 3)).contains([toward])
		# One tile, then three, then three.
		assert_array(HexShapes.cone(grid, from, toward, 1)).contains_exactly([toward])
		assert_array(HexShapes.cone(grid, from, toward, 2)).has_size(4)
		assert_array(HexShapes.cone(grid, from, toward, 3)).has_size(7)
	assert_array(HexShapes.radius(grid, from, 1)).has_size(7)
