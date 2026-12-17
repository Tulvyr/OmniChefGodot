# The Fighter in battle: maneuvers, the three Martial Exotics built so far, the four Path
# Ultimates, Hundred Techniques, and Spellshape for the casters.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")

const GREATSWORD: Dictionary = {"name": "Great Test Sword", "slot": "twohand", "weapon_type": "Greatsword",
	"damage_min": 150, "damage_max": 150, "damage_type": "physical"}


func after_test() -> void:
	GameDataStore.reset_shared()


func _cell(battle: PartyBattle, label: String) -> Vector2i:
	return battle.map.grid.cell_of(label)


## A sturdy Fighter who acts first.
func _fighter(exotic: String = "", subclass: String = "", options: Dictionary = {}) -> CharacterState:
	var merged: Dictionary = {"level": 50, "class_id": "fighter", "subclass": subclass, "exotic": exotic, "weapon": GREATSWORD}
	merged.merge(options, true)
	return KIT.hero("Hero", {"Agility": 20, "Vitality": 40}, merged)


func _foe(name: String = "Foe", options: Dictionary = {}) -> CharacterState:
	var merged: Dictionary = {"level": 50, "weapon": GREATSWORD}
	merged.merge(options, true)
	return KIT.hero(name, {"Vitality": 60}, merged)


## The hero at E6 against a foe at E7, dice that never dodge, block, parry or crit.
func _duel(exotic: String = "", subclass: String = "", options: Dictionary = {}, roll: float = 0.99) -> PartyBattle:
	return KIT.battle([[_fighter(exotic, subclass, options), "E6"]], [[_foe(), "E7"]], KIT.rolls(roll, 400), {"ai_foes": false})


## Everyone waits until it's this fighter's turn again.
func _round(battle: PartyBattle, key: String = "hero") -> void:
	battle.wait()
	while battle.current().key != key:
		battle.wait()


func _use(battle: PartyBattle, id: String, target: String = "", cell: Vector2i = HexGrid.NO_CELL) -> String:
	var result: ActionResult = battle.use_ability(id, target, cell)
	assert_bool(result.ok).override_failure_message("%s: %s" % [id, result.message]).is_true()
	return result.message


# ----- who has what -----


func test_abilities_follow_the_class_path() -> void:
	var low: PartyBattle = _duel("", "", {"level": 10})
	assert_array(low.abilities(low.current())).contains_exactly(["fighter.feint", "fighter.shove", "fighter.brace", "fighter.reposition"])
	var savant: PartyBattle = _duel("martial.flow", "fighter.weapon_savant", {"level": 40})
	assert_array(savant.abilities(savant.current())).contains(["fighter.switch_weapon", "martial.flow.burst", "fighter.weapon_savant.ultimate"])
	assert_array(savant.abilities(savant.current())).not_contains(["fighter.ultimate", "martial.presence.rally"])
	assert_array(savant.abilities(savant.fighter("foe"))).is_empty()
	assert_bool(savant.use_ability("martial.presence.rally").ok).is_false()


func test_every_ability_has_a_name_and_finished_text() -> void:
	for id: String in GameDataStore.shared().dict_value("battle/abilities", "ABILITIES"):
		var text: String = BattleAbilities.describe(id)
		assert_str(BattleAbilities.name_of(id)).override_failure_message(id).is_not_equal(id)
		assert_bool(text.is_empty() or text.contains("{")).override_failure_message("%s: %s" % [id, text]).is_false()


# ----- maneuvers -----


func test_one_maneuver_a_turn_and_the_turn_goes_on() -> void:
	var battle: PartyBattle = _duel()
	_use(battle, "fighter.brace")
	assert_str(battle.current().key).is_equal("hero")
	assert_str(battle.use_ability("fighter.feint", "foe").message).contains("maneuver")
	_round(battle)
	_use(battle, "fighter.feint", "foe")


func test_feint_beats_a_dodge_and_wastes_the_reaction() -> void:
	var battle: PartyBattle = KIT.battle([[_fighter(), "E6"]], [[KIT.hero("Foe", {"Agility": 19, "Vitality": 60}), "E7"]], KIT.rolls(0.0, 200), {"ai_foes": false})
	_use(battle, "fighter.feint", "foe")
	assert_array(battle.opportunity_threats(battle.current(), _cell(battle, "E6"))).is_empty()
	assert_str(battle.attack("foe").message).contains("hits")  # a roll of 0 would dodge


func test_brace_takes_a_quarter_off() -> void:
	var hurt: Array[int] = []
	for braced: bool in [false, true]:
		var battle: PartyBattle = _duel()
		if braced:
			_use(battle, "fighter.brace")
		battle.wait()
		battle.attack("hero")
		hurt.append(battle.fighter("hero").max_hp() - battle.fighter("hero").hp())
		assert_bool(battle.fighter("hero").has_condition("braced")).is_false()
	assert_float(float(hurt[1]) / hurt[0]).is_equal_approx(0.75, 0.1)


func test_shove_pushes_and_hurts_against_a_wall() -> void:
	var battle: PartyBattle = _duel()
	_use(battle, "fighter.shove", "foe")
	assert_int(battle.distance(battle.fighter("hero"), battle.fighter("foe"))).is_equal(2)
	battle = _duel()
	battle.map.set_terrain(HexShapes.line(battle.map.grid, _cell(battle, "E6"), _cell(battle, "E7"), 2)[1], "blocking")
	assert_str(_use(battle, "fighter.shove", "foe")).contains("slams")
	assert_int(battle.fighter("foe").hp()).is_less(battle.fighter("foe").max_hp())


func test_reposition_slips_away_without_a_strike() -> void:
	var battle: PartyBattle = _duel()
	assert_bool(battle.use_ability("fighter.reposition", "", _cell(battle, "E3")).ok).is_false()
	_use(battle, "fighter.reposition", "", _cell(battle, "E5"))
	assert_int(battle.fighter("hero").hp()).is_equal(battle.fighter("hero").max_hp())
	assert_int(battle.fighter("foe").reactions_used).is_equal(0)
	assert_bool(battle.reachable_cells().is_empty()).is_false()


# ----- Flow -----


func test_flow_builds_on_variety_and_halves_on_repeats() -> void:
	var battle: PartyBattle = _duel("martial.flow")
	var hero: BattleUnit = battle.current()
	_use(battle, "fighter.feint", "foe")
	battle.attack("foe")
	assert_int(hero.resource.count).is_equal(2)
	battle.wait()
	battle.attack("foe")
	assert_int(hero.resource.count).is_equal(1)


func test_a_heavy_hit_or_a_stun_breaks_flow() -> void:
	var battle: PartyBattle = KIT.battle([[_fighter("martial.flow"), "E6"]], [[KIT.hero("Foe", {"Strength": 900}, {"weapon": GREATSWORD}), "E7"]], KIT.rolls(0.99, 200), {"ai_foes": false})
	battle.defend()
	assert_int(battle.fighter("hero").resource.count).is_equal(1)
	battle.attack("hero")
	assert_int(battle.fighter("hero").resource.count).is_equal(0)


func test_an_ally_following_up_adds_flow_for_both() -> void:
	var battle: PartyBattle = KIT.battle([[_fighter("martial.flow"), "E6"], [KIT.hero("Friend", {"Agility": 15}), "D6"]],
		[[_foe(), "E7"]], KIT.rolls(0.99, 200), {"ai_foes": false})
	battle.attack("foe")
	assert_str(battle.current().key).is_equal("friend")
	battle.defend()
	assert_int(battle.fighter("hero").resource.count).is_equal(2)


func test_a_weapon_savant_builds_flow_by_switching_weapons() -> void:
	var mace: Dictionary = KIT.SWORD.duplicate()
	mace.merge({"name": "Test Mace", "weapon_type": "Mace"}, true)
	var hero: CharacterState = _fighter("martial.flow", "fighter.weapon_savant")
	hero.add_item(ItemState.create(mace))
	var battle: PartyBattle = KIT.battle([[hero, "E6"]], [[_foe(), "E7"]], KIT.rolls(0.99, 200), {"ai_foes": false})
	battle.attack("foe")
	battle.wait()
	_use(battle, "fighter.switch_weapon")
	assert_str(battle.current().weapon().name).is_equal("Test Mace")
	battle.attack("foe")
	assert_int(battle.fighter("hero").resource.count).is_equal(2)


## Build 2 Flow with a feint and an attack, then come back to the hero's turn.
func _with_flow(roll: float = 0.99) -> PartyBattle:
	var battle: PartyBattle = _duel("martial.flow", "", {}, roll)
	_use(battle, "fighter.feint", "foe")
	battle.attack("foe")
	battle.wait()
	assert_int(battle.current().resource.count).is_equal(2)
	return battle


func test_finishers_need_flow_spend_it_and_fill_surge() -> void:
	var battle: PartyBattle = _duel("martial.flow")
	assert_str(battle.use_ability("martial.flow.burst", "foe").message).contains("Flow")
	battle = _with_flow()
	var foe: BattleUnit = battle.fighter("foe")
	var plain_hit: int = foe.max_hp() - foe.hp()
	var before: int = foe.hp()
	var surge: float = battle.fighter("hero").surge
	_use(battle, "martial.flow.burst", "foe")
	assert_float(float(before - foe.hp()) / plain_hit).is_greater(1.3)
	assert_int(battle.fighter("hero").resource.count).is_equal(0)
	assert_float(battle.fighter("hero").surge).is_greater(surge + 14.9)
	assert_str(battle.current().key).is_equal("foe")


func test_the_other_three_finishers() -> void:
	var battle: PartyBattle = _with_flow()
	_use(battle, "martial.flow.counter_guard")
	var before: int = battle.fighter("foe").hp()
	assert_str(battle.attack("hero").message).contains("strikes back")
	assert_int(battle.fighter("foe").hp()).is_less(before)
	battle = _with_flow()
	assert_bool(battle.use_ability("martial.flow.pursuit", "", _cell(battle, "E3")).ok).is_false()
	assert_str(_use(battle, "martial.flow.pursuit", "", _cell(battle, "E4"))).contains("defends")
	assert_int(battle.fighter("foe").reactions_used).is_equal(0)
	battle = _with_flow(0.35)  # 2 Flow is a 40% chance
	_use(battle, "martial.flow.broken_rhythm", "foe")
	assert_str(battle.current().key).is_equal("hero")  # the foe lost its turn


# ----- Counterforce -----


func test_counterforce_turns_a_blow_back_once() -> void:
	var battle: PartyBattle = _duel("martial.counterforce")
	battle.defend()
	var first: String = battle.attack("hero").message
	assert_str(first).contains("redirects")
	assert_int(battle.fighter("foe").hp()).is_less(battle.fighter("foe").max_hp())
	assert_float(battle.fighter("foe").exposed_percent).is_equal(15.0)
	battle.wait()
	assert_str(battle.attack("hero").message).not_contains("redirects")


func test_counterforce_steps_in_for_an_ally_and_throws_heavy_hitters() -> void:
	var battle: PartyBattle = KIT.battle([[_fighter("martial.counterforce"), "E6"], [KIT.hero("Friend"), "D6"]],
		[[KIT.hero("Foe", {"Strength": 100, "Agility": 10, "Vitality": 900}, {"weapon": GREATSWORD}), "E7"]], KIT.rolls(0.99, 200), {"ai_foes": false})
	_use(battle, "fighter.brace")
	battle.wait()
	assert_str(battle.current().key).is_equal("foe")
	var text: String = battle.attack("friend").message
	assert_str(text).contains("Hero guards them")
	assert_str(text).contains("Hero redirects it")
	if battle.is_heavy_hit(battle.fighter("hero"), battle.fighter("hero").max_hp() - battle.fighter("hero").hp()):
		assert_str(text).contains("pushed back")
	assert_int(battle.fighter("friend").hp()).is_equal(battle.fighter("friend").max_hp())


# ----- Presence -----


func test_presence_changes_what_happens_near_the_fighter() -> void:
	var plain: PartyBattle = _duel("martial.presence")
	plain.attack("foe")
	var battle: PartyBattle = _duel("martial.presence")
	_use(battle, "martial.presence.command")
	assert_str(battle.use_ability("martial.presence.rally").message).contains("this turn")
	battle.attack("foe")
	assert_int(battle.fighter("foe").hp()).is_less(plain.fighter("foe").hp())
	plain.attack("hero")
	_round(battle)
	_use(battle, "martial.presence.rally")
	battle.wait()
	battle.attack("hero")
	assert_int(battle.fighter("hero").hp()).is_greater(plain.fighter("hero").hp())
	assert_object(Presence.felt_by(battle, battle.fighter("foe"), "rally")).is_null()


func test_challenge_and_intimidate_weigh_on_enemies_in_the_zone() -> void:
	var battle: PartyBattle = _duel("martial.presence")
	_use(battle, "martial.presence.challenge")
	assert_object(Presence.felt_by(battle, battle.fighter("foe"), "challenge")).is_same(battle.fighter("hero"))
	_round(battle)
	_use(battle, "martial.presence.intimidate")
	assert_object(Presence.felt_by(battle, battle.fighter("foe"), "challenge")).is_null()
	assert_object(Presence.felt_by(battle, battle.fighter("foe"), "intimidate")).is_not_null()
	assert_object(Presence.felt_by(battle, battle.fighter("hero"), "intimidate")).is_null()


func test_only_a_field_marshal_projects_presence_from_an_ally() -> void:
	for subclass: String in ["fighter.field_marshal", "fighter.bulwark"]:
		var battle: PartyBattle = KIT.battle([[_fighter("martial.presence", subclass), "A1"], [KIT.hero("Friend"), "E6"]],
			[[_foe(), "E7"]], KIT.rolls(0.99, 200), {"ai_foes": false})
		_use(battle, "martial.presence.challenge", "friend")
		assert_bool(Presence.felt_by(battle, battle.fighter("foe"), "challenge") != null).is_equal(subclass == "fighter.field_marshal")


# ----- ultimates -----


func _charged(subclass: String, options: Dictionary = {}) -> PartyBattle:
	var battle: PartyBattle = _duel("martial.flow", subclass, options)
	battle.gain_surge(battle.current(), 200.0)
	return battle


func test_ultimates_need_surge_and_work_once_a_battle() -> void:
	var battle: PartyBattle = _duel("martial.flow", "fighter.weapon_savant")
	assert_str(battle.use_ability("fighter.weapon_savant.ultimate", "foe").message).contains("Surge")
	battle = _charged("fighter.weapon_savant")
	assert_str(_use(battle, "fighter.weapon_savant.ultimate", "foe")).contains("Masterstroke")
	# 200, less 100, plus the finisher's 15 and the damage dealt.
	assert_float(battle.fighter("hero").surge).is_between(115.0, 199.0)
	battle.wait()
	battle.gain_surge(battle.current(), 200.0)
	assert_str(battle.use_ability("fighter.weapon_savant.ultimate", "foe").message).contains("Already used")


func test_grand_maneuver_lifts_the_whole_side() -> void:
	var battle: PartyBattle = _charged("fighter.field_marshal")
	_use(battle, "fighter.field_marshal.ultimate")
	battle.wait()
	assert_int(battle.turn.speed).is_equal(4)
	assert_array(battle.opportunity_threats(battle.current(), _cell(battle, "E6"))).is_empty()
	for _turn: int in 3:
		assert_bool(battle.current().has_condition("inspired")).is_true()
		_round(battle)
	assert_bool(battle.current().has_condition("inspired")).is_false()


func test_unbreakable_line_keeps_allies_alive() -> void:
	var battle: PartyBattle = KIT.battle([[_fighter("martial.flow", "fighter.bulwark", {"hp": 5}), "E6"]],
		[[KIT.hero("Foe", {"Strength": 5000}), "E7"]], KIT.rolls(0.99, 300), {"ai_foes": false})
	battle.gain_surge(battle.current(), 100.0)
	_use(battle, "fighter.bulwark.ultimate")
	assert_int(battle.fighter("hero").hp()).is_greater(5)
	battle.attack("hero")
	assert_int(battle.fighter("hero").hp()).is_between(1, 20)  # 1, plus regeneration
	battle.wait()
	battle.attack("hero")
	assert_int(battle.fighter("hero").hp()).is_between(1, 20)  # 1, plus regeneration
	assert_bool(battle.fighter("hero").has_condition("undying")).is_false()


func test_dead_silence_strips_magic_and_silences() -> void:
	var mage: CharacterState = KIT.hero("Mage", {"Intellect": 60, "Vitality": 60, "Agility": 50}, {"level": 50, "true_words": ["Ash", "Koth"]})
	var battle: PartyBattle = KIT.battle([[_fighter("martial.flow", "fighter.magebreaker"), "E6"]], [[mage, "E7"]], KIT.rolls(0.99, 300), {"ai_foes": false})
	assert_bool(battle.cast("Ash wards me while I stand").ok).is_true()
	assert_float(battle.fighter("mage").barrier).is_greater(0.0)
	battle.gain_surge(battle.current(), 100.0)
	assert_str(_use(battle, "fighter.magebreaker.ultimate", "mage")).contains("their magic ends")
	assert_float(battle.fighter("mage").barrier).is_equal(0.0)
	assert_str(battle.cast("Koth strikes him", ["hero"]).message).contains("silenced")


func test_hundred_techniques_allows_every_maneuver_once_a_turn() -> void:
	var battle: PartyBattle = _charged("fighter.bulwark")
	_use(battle, "fighter.ultimate")
	assert_str(battle.current().key).is_equal("hero")
	_use(battle, "fighter.brace")
	_use(battle, "fighter.feint", "foe")
	_use(battle, "fighter.shove", "foe")
	assert_bool(battle.use_ability("fighter.brace").ok).is_false()
	assert_int(battle.current().resource.count).is_equal(3)
	for _turn: int in 3:
		_round(battle)
	assert_bool(battle.current().has_condition("hundred_techniques")).is_false()


# ----- Spellshape -----


func _shaper(exotic: String = "arcane.spellshape") -> PartyBattle:
	var mage: CharacterState = KIT.hero("Mage", {"Intellect": 60, "Agility": 50}, {"level": 50, "class_id": "wizard", "exotic": exotic, "true_words": ["Koth", "Dral"], "weapon": {}})
	return KIT.battle([[mage, "C5"], [KIT.hero("Friend", {}, {"hp": 10}), "D5"]],
		[[_foe("Near"), "E5"], [_foe("Far"), "F5"], [_foe("Aside"), "J11"]], KIT.rolls(0.99, 300), {"ai_foes": false})


func test_a_line_hits_everyone_in_it_and_spares_allies() -> void:
	var battle: PartyBattle = _shaper()
	var plain: SpellCast = battle.preview_cast("Koth strikes him", ["near"])
	var shaped: SpellCast = battle.preview_cast("Koth strikes him", ["near"], "line")
	assert_array(shaped.targets.map(func(unit: BattleUnit) -> String: return unit.key)).contains_exactly_in_any_order(["near", "far"])
	assert_float(shaped.effects[0].power).is_equal_approx(plain.effects[0].power * 0.7, 0.01)
	assert_int(shaped.mana_cost).is_greater(plain.mana_cost)
	assert_bool(battle.cast("Koth strikes him", ["near"], "line").ok).is_true()
	assert_int(battle.fighter("far").hp()).is_less(battle.fighter("far").max_hp())
	assert_int(battle.fighter("friend").hp()).is_equal(10)
	assert_int(battle.fighter("aside").hp()).is_equal(battle.fighter("aside").max_hp())


func test_every_shape_can_be_previewed_and_aimed() -> void:
	var battle: PartyBattle = _shaper()
	for shape: String in battle.spell_shapes(battle.current()):
		assert_bool(bool(battle.describe_spell("Koth strikes him", shape)["ready"])).override_failure_message(shape).is_true()
		assert_array(battle.spell_targets("Koth strikes him", shape)).override_failure_message(shape).contains([battle.fighter("near")])
	assert_bool(battle.cast("Dral heals him", ["friend"], "burst").ok).is_true()
	assert_int(battle.fighter("friend").hp()).is_greater(10)


func test_shapes_need_spellshape() -> void:
	var battle: PartyBattle = _shaper("arcane.replication")
	assert_array(battle.spell_shapes(battle.current())).is_empty()
	assert_str(battle.cast("Koth strikes him", ["near"], "line").message).contains("can't shape")
