# True Word spells on the 12x12 grid: reach, what they do, and the ones that last.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const WORDS: Array = ["Koth", "Thrakoth", "Dral", "Ash", "Shul"]


func _mage(options: Dictionary = {}) -> CharacterState:
	var merged: Dictionary = {"true_words": WORDS, "weapon": {}}
	merged.merge(options, true)
	return KIT.hero("Mage", {"Intellect": 60, "Agility": 50}, merged)


## The mage acts first at F6, with a friend beside her and a foe two tiles off.
func _battle(foe_stats: Dictionary = {}, foe_cell: String = "F8", mage_options: Dictionary = {}) -> PartyBattle:
	return KIT.battle([[_mage(mage_options), "F6"], [KIT.hero("Friend", {}, {"hp": 10}), "E6"]],
		[[KIT.hero("Foe", foe_stats, {"level": 20}), foe_cell]])


## Let everyone wait until it's [param key]'s turn again.
func _wait_for(battle: PartyBattle, key: String) -> void:
	battle.wait()
	while battle.current().key != key:
		battle.wait()


func test_a_damage_spell_hurts_and_costs_mana_and_the_turn() -> void:
	var battle: PartyBattle = _battle()
	var mage: BattleUnit = battle.fighter("mage")
	var foe: BattleUnit = battle.fighter("foe")
	var cast: SpellCast = battle.preview_cast("Koth strikes him", ["foe"])
	var mana: int = mage.mana()
	var hp: int = foe.hp()
	var result: ActionResult = battle.cast("Koth strikes him", ["foe"])
	assert_str(result.message).contains("Foe takes")
	assert_int(foe.hp()).is_less(hp)
	assert_int(mage.mana()).is_equal(mana - cast.mana_cost)
	assert_str(battle.current().key).is_not_equal("mage")


func test_spells_need_reach_and_a_touch_needs_the_next_tile() -> void:
	var battle: PartyBattle = _battle({}, "F11")
	var mana: int = battle.fighter("mage").mana()
	assert_str(battle.cast("Koth strikes him", ["foe"]).message).contains("tiles away")
	assert_int(battle.fighter("mage").mana()).is_equal(mana)
	assert_str(battle.current().key).is_equal("mage")
	battle = _battle({}, "F8")
	assert_str(battle.cast("Koth burns him at my touch", ["foe"]).message).contains("tiles away")
	assert_str(battle.cast("Koth strikes him", ["nobody"]).message).contains("nobody")


func test_healing_an_ally_and_yourself() -> void:
	var battle: PartyBattle = _battle()
	var friend: BattleUnit = battle.fighter("friend")
	assert_bool(battle.cast("Dral heals him", ["friend"]).ok).is_true()
	assert_int(friend.hp()).is_greater(10)
	battle = _battle({}, "F8", {"hp": 10})
	assert_bool(battle.cast("Dral heals me").ok).is_true()
	assert_int(battle.fighter("mage").hp()).is_greater(10)


func test_a_brief_barrier_absorbs_then_ends_on_the_casters_next_turn() -> void:
	var battle: PartyBattle = _battle()
	var mage: BattleUnit = battle.fighter("mage")
	assert_bool(battle.cast("Ash shields me").ok).is_true()
	assert_float(mage.barrier).is_greater(0.0)
	assert_int(battle.lasting_spells.size()).is_equal(1)
	_wait_for(battle, "mage")
	assert_float(mage.barrier).is_equal(0.0)
	assert_int(battle.lasting_spells.size()).is_equal(0)


func test_a_lasting_barrier_costs_upkeep_until_the_mana_runs_out() -> void:
	# The mage acts last, so her mana can be drained after the round's regeneration.
	var battle: PartyBattle = KIT.battle([[KIT.hero("Slow", {"Intellect": 60, "Agility": 0}, {"true_words": WORDS, "weapon": {}}), "F6"]],
		[[KIT.hero("Foe", {"Agility": 60}, {"level": 20}), "F8"]])
	battle.wait()
	var mage: BattleUnit = battle.fighter("slow")
	assert_bool(battle.cast("Ash wards me while I stand").ok).is_true()
	var upkeep: int = battle.lasting_spells[0].upkeep
	assert_int(upkeep).is_greater(0)
	assert_str(battle.current().key).is_equal("foe")
	var mana: int = mage.mana()
	battle.wait()
	assert_float(mage.barrier).is_greater(0.0)
	assert_int(mage.mana()).is_equal(mana - upkeep)
	battle.wait()
	mage.spend_mana(mage.mana())
	battle.wait()
	assert_float(mage.barrier).is_equal(0.0)
	var expired: Array[Dictionary] = battle.events.filter(func(e: Dictionary) -> bool: return e["action"] == "expire")
	assert_int(expired.size()).is_equal(1)
	assert_str(str(expired)).contains("upkeep")


func test_the_stronger_barrier_stays() -> void:
	var battle: PartyBattle = _battle()
	var mage: BattleUnit = battle.fighter("mage")
	battle.cast("Ash wards me while I stand")
	var weak: float = mage.barrier
	_wait_for(battle, "mage")
	assert_bool(battle.cast("Ash shields me").ok).is_true()  # instant: stronger than a sustained one
	assert_float(mage.barrier).is_greater(weak)
	assert_int(battle.lasting_spells.size()).is_equal(1)
	assert_int(battle.lasting_spells[0].upkeep).is_equal(0)


func test_binding_holds_the_weak_and_the_strong_resist() -> void:
	var battle: PartyBattle = _battle({"Will": 1})
	battle.cast("Shul binds the enemy", ["foe"])
	assert_bool(battle.fighter("foe").is_bound()).is_true()
	battle = _battle({"Will": 200})
	assert_str(battle.cast("Shul binds the enemy", ["foe"]).message).contains("resists")
	assert_bool(battle.fighter("foe").is_bound()).is_false()


func test_struggling_breaks_weakens_or_fails_by_strength() -> void:
	# Force is 10 + Strength + half of Vitality (Vitality 4 here).
	for case: Array in [[28, 0.0], [20, 40.0 - 0.35 * 32.0], [5, 40.0]]:
		var bound: BattleUnit = BattleUnit.from_dict({"key": "x", "binding": 40.0}, KIT.hero("X", {"Strength": case[0], "Vitality": 4}))
		assert_float(float(SpellCasting.struggle(bound)[0])).is_equal_approx(float(case[1]), 0.0001)


func test_a_fallen_casters_spells_end() -> void:
	var battle: PartyBattle = KIT.battle([[_mage({"hp": 1}), "F6"], [KIT.hero("Friend"), "E6"]],
		[[KIT.hero("Foe", {"Strength": 90}, {"level": 20}), "F7"]], KIT.rolls(0.99))
	battle.cast("Ash wards him while I stand", ["friend"])
	assert_float(battle.fighter("friend").barrier).is_greater(0.0)
	while battle.current().key != "foe":
		battle.wait()
	assert_bool(battle.attack("mage").ok).is_true()
	assert_bool(battle.fighter("mage").is_alive()).is_false()
	assert_float(battle.fighter("friend").barrier).is_equal(0.0)


func test_one_spell_can_hit_several_targets() -> void:
	var battle: PartyBattle = KIT.battle([[_mage(), "F6"]],
		[[KIT.hero("One", {}, {"level": 20}), "F8"], [KIT.hero("Two", {}, {"level": 20}), "G8"]])
	var before: int = battle.fighter("one").hp() + battle.fighter("two").hp()
	assert_bool(battle.cast("Thrakoth burns the goblin and the orc", ["one", "two"]).ok).is_true()
	assert_int(battle.fighter("one").hp() + battle.fighter("two").hp()).is_less(before - 1)


func test_only_heroes_who_know_the_word_can_cast_it() -> void:
	var battle: PartyBattle = _battle({}, "F8", {"true_words": ["Dral"]})
	assert_str(battle.cast("Koth strikes him", ["foe"]).message).contains("doesn't know Koth")
