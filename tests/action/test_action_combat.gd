# The rules of the real-time combat test: stamina, rolling, attack timing, blocking, poise and
# damage. No scene needed: time is moved on by hand.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const STEP: float = 1.0 / 60.0


func after_test() -> void:
	GameDataStore.reset_shared()


func _fighter(style: String = "hero", options: Dictionary = {}, stats: Dictionary = {}) -> ActionFighter:
	var all: Dictionary = {"offhand": KIT.SHIELD}
	all.merge(options, true)
	var unit: BattleUnit = BattleUnit.create(style, KIT.hero(style.capitalize(), stats, all), "party")
	return ActionFighter.create(unit, style, style == "hero")


func _run(fighter: ActionFighter, seconds: float) -> void:
	for _i: int in range(roundi(seconds / STEP)):
		fighter.tick(STEP)


## Start an attack and run it to the middle of its active part.
func _swing(fighter: ActionFighter, attack: String) -> void:
	fighter.ask(attack)
	fighter.tick(STEP)
	var rules: Dictionary = ActionFighter.attack_rules(fighter.attack)
	_run(fighter, float(rules["wind_up"]) + float(rules["active"]) / 2.0)
	assert_str(fighter.phase()).is_equal("active")


func _no_crits() -> GameRng:
	var rolls: Array[float] = []
	rolls.assign(KIT.rolls(0.99, 50))
	return GameRng.scripted(rolls)


func test_an_attack_winds_up_hits_and_recovers() -> void:
	var hero: ActionFighter = _fighter()
	hero.ask("light")
	var seen: Array[String] = []
	for _i: int in 60:
		hero.tick(STEP)
		if not hero.phase().is_empty() and not seen.has(hero.phase()):
			seen.append(hero.phase())
	assert_array(seen).is_equal(["wind_up", "active", "recovery"])
	assert_str(hero.state).is_equal(ActionFighter.FREE)


func test_attacks_cost_stamina_which_comes_back_after_a_moment() -> void:
	var hero: ActionFighter = _fighter()
	hero.ask("heavy")
	hero.tick(STEP)
	var left: float = hero.max_stamina() - float(ActionFighter.attack_rules("heavy")["stamina"])
	assert_float(hero.stamina).is_equal_approx(left, 0.01)
	_run(hero, 1.3)
	assert_str(hero.state).is_equal(ActionFighter.FREE)
	assert_float(hero.stamina).is_equal_approx(left, 0.01)
	_run(hero, 3.0)
	assert_float(hero.stamina).is_equal(hero.max_stamina())


func test_nothing_can_be_done_without_stamina_but_the_last_bit_is_enough() -> void:
	var hero: ActionFighter = _fighter()
	hero.spend_stamina(hero.max_stamina() - 1.0)
	hero.ask("roll")
	hero.tick(STEP)
	assert_str(hero.state).is_equal(ActionFighter.ROLL)
	assert_float(hero.stamina).is_equal(0.0)
	hero = _fighter()
	hero.spend_stamina(1000.0)
	hero.ask("light")
	hero.tick(STEP)
	assert_str(hero.state).is_equal(ActionFighter.FREE)


func test_sprinting_drains_stamina_and_stops_when_winded() -> void:
	var hero: ActionFighter = _fighter()
	hero.wants_sprint = true
	hero.tick(STEP)
	assert_float(hero.speed()).is_equal(float(hero.style["sprint"]))
	_run(hero, 9.0)
	assert_bool(hero.is_sprinting()).is_false()


func test_a_roll_is_safe_only_in_its_first_part() -> void:
	var hero: ActionFighter = _fighter()
	var goblin: ActionFighter = _fighter("cutthroat")
	_swing(goblin, "slash")
	hero.ask("roll")
	hero.tick(STEP)
	_run(hero, 0.2)
	assert_str(str(ActionHits.resolve(goblin, hero, 0.0, _no_crits())["result"])).is_equal(ActionHits.DODGED)
	assert_int(hero.unit.hp()).is_equal(hero.unit.max_hp())
	_run(hero, 0.3)
	assert_str(hero.state).is_equal(ActionFighter.ROLL)
	assert_str(str(ActionHits.resolve(goblin, hero, 0.0, _no_crits())["result"])).is_equal(ActionHits.HIT)


func test_a_swing_hurts_only_while_active_and_each_target_once() -> void:
	var hero: ActionFighter = _fighter()
	var goblin: ActionFighter = _fighter("brute")
	hero.ask("light")
	hero.tick(STEP)
	assert_dict(ActionHits.resolve(hero, goblin, 0.0, _no_crits())).is_empty()
	_run(hero, 0.2)
	assert_str(str(ActionHits.resolve(hero, goblin, 0.0, _no_crits())["result"])).is_equal(ActionHits.HIT)
	assert_dict(ActionHits.resolve(hero, goblin, 0.0, _no_crits())).is_empty()


func test_damage_is_the_games_own_formula_times_the_attack() -> void:
	var hero: ActionFighter = _fighter("hero", {}, {"Strength": 30})
	var goblin: ActionFighter = _fighter("brute", {}, {"Vitality": 60})
	var twin: BattleUnit = _fighter("brute", {}, {"Vitality": 60}).unit
	_swing(hero, "heavy")
	var rolled: Array = hero.unit.roll_strike(_no_crits(), "", true)
	var expected: int = twin.receive_damage(float(rolled[0]) * float(ActionFighter.attack_rules("heavy")["damage"])
		* ActionFighter._rule("DAMAGE_SCALE", "hero"), str(rolled[1]))
	assert_int(int(ActionHits.resolve(hero, goblin, 0.0, _no_crits())["damage"])).is_equal(expected)
	assert_int(expected).is_greater(0)


func test_light_attacks_chain_and_early_presses_are_remembered() -> void:
	var hero: ActionFighter = _fighter()
	hero.ask("light")
	hero.tick(STEP)
	assert_str(hero.attack).is_equal("light_1")
	_run(hero, 0.3)
	hero.ask("light")  # before the first swing is done
	_run(hero, 0.2)
	assert_str(hero.attack).is_equal("light_2")


func test_a_shield_stops_most_damage_from_the_front_only() -> void:
	var taken: Array[int] = []
	for angle: float in [0.0, 170.0]:
		var hero: ActionFighter = _fighter("hero", {}, {"Vitality": 40})
		var goblin: ActionFighter = _fighter("spearman", {}, {"Strength": 60})
		hero.wants_block = true
		_swing(goblin, "thrust")
		var outcome: Dictionary = ActionHits.resolve(goblin, hero, angle, _no_crits())
		assert_str(str(outcome["result"])).is_equal(ActionHits.BLOCKED if angle == 0.0 else ActionHits.HIT)
		taken.append(int(outcome["damage"]))
	assert_int(taken[0]).is_less(taken[1])


func test_blocking_on_empty_breaks_the_guard() -> void:
	var hero: ActionFighter = _fighter("hero", {}, {"Vitality": 60})
	var brute: ActionFighter = _fighter("brute")
	hero.wants_block = true
	hero.spend_stamina(hero.max_stamina() - 10.0)
	_swing(brute, "smash")
	assert_str(str(ActionHits.resolve(brute, hero, 0.0, _no_crits())["result"])).is_equal(ActionHits.GUARD_BROKEN)
	assert_str(hero.state).is_equal(ActionFighter.STAGGER)


func test_a_heavy_blow_staggers_where_a_light_one_does_not() -> void:
	for attack: String in ["light", "heavy"]:
		var hero: ActionFighter = _fighter()
		var brute: ActionFighter = _fighter("brute", {}, {"Vitality": 80})
		brute.ask("smash")
		_run(brute, 0.1)
		_swing(hero, attack)
		ActionHits.resolve(hero, brute, 0.0, _no_crits())
		assert_str(brute.state).is_equal(ActionFighter.STAGGER if attack == "heavy" else ActionFighter.ATTACK)


func test_the_fallen_do_nothing_more() -> void:
	var hero: ActionFighter = _fighter()
	var goblin: ActionFighter = _fighter("spearman", {"hp": 1})
	_swing(hero, "light")
	assert_bool(bool(ActionHits.resolve(hero, goblin, 0.0, _no_crits())["killed"])).is_true()
	goblin.ask("thrust")
	_run(goblin, 1.0)
	assert_str(goblin.state).is_equal(ActionFighter.DEAD)


func test_a_goblin_closes_in_circles_and_attacks_only_when_allowed() -> void:
	var goblin: ActionFighter = _fighter("cutthroat")
	var brain: GoblinBrain = GoblinBrain.create(goblin, GameRng.from_seed(3))
	assert_float(brain.think(STEP, 12.0, false).y).is_equal(1.0)
	for _i: int in 300:
		brain.think(STEP, 1.5, false)
		goblin.tick(STEP)
		assert_str(goblin.state).is_equal(ActionFighter.FREE)
	brain.think(STEP, 1.5, true)
	goblin.tick(STEP)
	assert_str(goblin.state).is_equal(ActionFighter.ATTACK)
	assert_bool(brain.committed).is_true()
	for _i: int in 180:
		goblin.tick(STEP)
	brain.think(STEP, 3.0, false)
	assert_bool(brain.committed).is_false()


# ----- stats and weapons -----


func _weapon(type: String, slot: String = "onehand") -> Dictionary:
	return {"name": type, "slot": slot, "weapon_type": type, "damage_min": 5, "damage_max": 5, "damage_type": "physical"}


## Seconds from asking for an attack until it's over.
func _attack_time(fighter: ActionFighter, attack: String) -> float:
	fighter.ask(attack)
	fighter.tick(STEP)
	var time: float = 0.0
	while fighter.state == ActionFighter.ATTACK and time < 5.0:
		fighter.tick(STEP)
		time += STEP
	return time


func test_agility_speeds_up_swings_by_the_games_formula_up_to_a_cap() -> void:
	assert_float(_fighter("hero", {}, {"Agility": 20}).swing_speed()).is_equal_approx(StatFormulas.attack_speed_multiplier(20), 0.001)
	assert_float(_fighter("hero", {}, {"Agility": 20}).swing_speed()).is_equal_approx(1.1, 0.001)
	assert_float(_fighter("hero", {}, {"Agility": 500}).swing_speed()).is_equal_approx(1.4, 0.001)
	assert_float(_fighter("cutthroat", {}, {"Agility": 500}).swing_speed()).is_equal_approx(1.15, 0.001)


func test_a_faster_swing_really_takes_less_time() -> void:
	var slow: float = _attack_time(_fighter("hero", {}, {"Agility": 0}), "heavy")
	var fast: float = _attack_time(_fighter("hero", {}, {"Agility": 60}), "heavy")
	assert_float(fast).is_equal_approx(slow / 1.3, 2.0 * STEP)


func test_agility_never_changes_the_roll() -> void:
	for agility: int in [0, 500]:
		var hero: ActionFighter = _fighter("hero", {}, {"Agility": agility})
		hero.ask("roll")
		hero.tick(STEP)
		var safe: float = 0.0
		var total: float = 0.0
		while hero.state == ActionFighter.ROLL:
			safe += STEP if hero.is_untouchable() else 0.0
			total += STEP
			hero.tick(STEP)
		assert_float(safe).is_equal_approx(ActionFighter._rule("ROLL", "safe_until") - ActionFighter._rule("ROLL", "safe_from"), 1.5 * STEP)
		assert_float(total).is_equal_approx(ActionFighter._rule("ROLL", "time"), 1.5 * STEP)


func test_the_weapon_type_sets_the_base_speed() -> void:
	var speeds: Array[float] = []
	for weapon: Dictionary in [_weapon("Greatsword", "twohand"), _weapon("Longsword"), _weapon("Dagger")]:
		speeds.append(_fighter("hero", {"weapon": weapon}, {"Agility": 0}).swing_speed())
	assert_bool(speeds[0] < speeds[1] and speeds[1] < speeds[2]).is_true()
	assert_float(speeds[1]).is_equal(1.0)


func test_every_weapon_kind_names_real_weapon_types() -> void:
	var real: Dictionary = GameDataStore.shared().dict_value("rpg/rpg_tables", "item_names")
	var known: Array = (real.get("onehand", []) as Array) + (real.get("twohand", []) as Array)
	var kinds: Dictionary = GameDataStore.shared().dict_value(ActionFighter.TABLE, "WEAPONS")
	for kind: Variant in kinds:
		for type: Variant in (kinds[kind] as Dictionary)["types"]:
			assert_array(known).contains([type])


func test_strength_staggers_more_and_blocks_for_less() -> void:
	var weak: ActionFighter = _fighter("hero", {}, {"Strength": 0})
	var strong: ActionFighter = _fighter("hero", {}, {"Strength": 50})
	assert_float(strong.blow_factor("impact")).is_equal_approx(weak.blow_factor("impact") * 1.5, 0.001)
	assert_float(strong.block_cost(60.0)).is_equal_approx(weak.block_cost(60.0) / 1.5, 0.001)


func test_vitality_and_agility_drive_stamina() -> void:
	var base: ActionFighter = _fighter("hero", {}, {"Vitality": 0, "Agility": 0})
	var fit: ActionFighter = _fighter("hero", {}, {"Vitality": 30, "Agility": 30})
	assert_float(fit.max_stamina() - base.max_stamina()).is_equal_approx(30.0, 0.001)
	assert_float(fit.stamina_regen() - base.stamina_regen()).is_equal_approx(12.0, 0.001)


func test_a_weapon_blocks_worse_than_a_shield() -> void:
	var taken: Array[int] = []
	for options: Dictionary in [{}, {"weapon": _weapon("Greatsword", "twohand"), "offhand": {"name": "None", "slot": "necklace"}}]:
		var hero: ActionFighter = _fighter("hero", options, {"Vitality": 80})
		var goblin: ActionFighter = _fighter("spearman", {}, {"Strength": 80})
		hero.wants_block = true
		_swing(goblin, "thrust")
		var outcome: Dictionary = ActionHits.resolve(goblin, hero, 0.0, _no_crits())
		assert_str(str(outcome["result"])).is_equal(ActionHits.BLOCKED)
		taken.append(int(outcome["damage"]))
	assert_int(taken[1]).is_greater(taken[0])
