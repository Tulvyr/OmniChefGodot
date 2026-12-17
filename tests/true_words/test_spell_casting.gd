# The cast pipeline outside a battle: cost, power, checks and the Exotic modifier steps.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const GOLDEN: String = "res://tests/true_words/golden_spells.json"
const SHAPER: String = "arcane.spellshape"


## A stand-in Exotic: turns every spell into a cone, adds a free extra hit and counts results.
class TestModifier extends SpellModifier:
	var steps: PackedStringArray = PackedStringArray()

	func shape_spell(cast: SpellCast) -> void:
		steps.append("shape")
		cast.spell.delivery = "cone"

	func adjust_cast(cast: SpellCast) -> void:
		steps.append("adjust")
		cast.mana_cost += 1
		cast.effects.append(SpellEffect.create("damage", cast.targets[0], 5.0))

	func after_cast(cast: SpellCast) -> void:
		steps.append("after %d" % cast.effects.filter(func(effect: SpellEffect) -> bool: return effect.applied).size())


## An Exotic that forbids every spell.
class RefusingModifier extends SpellModifier:
	func adjust_cast(cast: SpellCast) -> void:
		cast.problems.append("Not today.")


func after_test() -> void:
	SpellModifier.unregister(SHAPER)


func _golden(key: String) -> Array:
	return (JSON.parse_string(FileAccess.get_file_as_string(GOLDEN)) as Dictionary)[key] as Array


func _unit(hero: CharacterState, side: String = "party") -> BattleUnit:
	return BattleUnit.create(hero.character_id, hero, side)


func _mage(options: Dictionary = {}) -> BattleUnit:
	var merged: Dictionary = {"true_words": ["Koth", "Dral", "Ash", "Shul"], "weapon": {}}
	merged.merge(options, true)
	return _unit(KIT.hero("Mage", {"Intellect": 40}, merged))


func _mark_applied(effect: SpellEffect) -> void:
	effect.applied = true


func test_cost_and_power_match_python() -> void:
	assert_int(_golden("casts").size()).is_equal(18)
	for raw: Variant in _golden("casts"):
		var row: Dictionary = raw as Dictionary
		var stats: Dictionary = {}
		for stat: String in row["stats"] as Dictionary:
			stats[stat] = int((row["stats"] as Dictionary)[stat])
		var caster: BattleUnit = _unit(KIT.hero("Golden", stats, {"level": int(row["level"])}))
		var spell: Spell = Spell.read(str(row["phrase"]))
		assert_int(SpellCasting.cost_for(caster, spell)).override_failure_message(str(row)).is_equal(int(row["mana_cost"]))
		for kind: String in row["powers"] as Dictionary:
			assert_float(SpellCasting.power_for(caster, spell, kind)).override_failure_message(str(row)) \
				.is_equal_approx(float((row["powers"] as Dictionary)[kind]), 0.01)


func test_resistance_matches_python() -> void:
	for raw: Variant in _golden("resistances"):
		var row: Dictionary = raw as Dictionary
		var stats: Dictionary = {"Vitality": 10, "Will": 10, "Strength": 10}
		for stat: String in row["stats"] as Dictionary:
			stats[stat] = int((row["stats"] as Dictionary)[stat])
		var target: BattleUnit = _unit(KIT.hero("Target", stats))
		var wanted: Dictionary = row["resistance"] as Dictionary
		assert_float(SpellCasting.resistance(target, "binding")).is_equal_approx(float(wanted["binding"]), 0.0001)
		assert_float(SpellCasting.resistance(target, "healing")).is_equal_approx(float(wanted["mind"]), 0.0001)


func test_any_class_can_cast_a_word_it_knows() -> void:
	for class_id: String in ["fighter", "druid", "wizard", ""]:
		var caster: BattleUnit = _mage({"class_id": class_id})
		assert_bool(SpellCasting.prepare(caster, "Koth", [_unit(KIT.hero("Foe"), "foes")]).is_ready()).override_failure_message(class_id).is_true()


func test_a_cast_that_cannot_happen_says_why_and_costs_nothing() -> void:
	var caster: BattleUnit = _mage()
	var foe: BattleUnit = _unit(KIT.hero("Foe"), "foes")
	var other: BattleUnit = _unit(KIT.hero("Other"), "foes")
	var mana: int = caster.mana()
	var cases: Array = [
		["Trak strikes him", [foe], "doesn't know Trak"],
		["Koth strikes him", [], "needs a target"],
		["Koth strikes him", [foe, other], "covers 1 target"],
		["Koth heals him", [foe], "can do healing"],
		["Dral heal the severed arm", [], "stronger True Word"],
		["no words of power", [foe], "needs a True Word"],
		["Koth strikes every enemy in the kingdom", [foe], "needs"],
	]
	for case: Array in cases:
		var targets: Array[BattleUnit] = []
		targets.assign(case[1] as Array)
		var cast: SpellCast = SpellCasting.prepare(caster, str(case[0]), targets)
		var result: ActionResult = SpellCasting.resolve(cast, _mark_applied)
		assert_bool(result.ok).override_failure_message(str(case)).is_false()
		assert_str(result.message).contains(str(case[2]))
	assert_int(caster.mana()).is_equal(mana)


func test_effects_without_rules_yet_are_refused() -> void:
	var seer: BattleUnit = _mage({"true_words": ["Thir"]})
	assert_str(" ".join(SpellCasting.prepare(seer, "Thir").problems)).contains("aren't in the game yet")


func test_an_exotic_changes_a_spell_at_every_step() -> void:
	var modifier: TestModifier = TestModifier.new()
	assert_bool(SpellModifier.register(SHAPER, modifier).ok).is_true()
	var foe: BattleUnit = _unit(KIT.hero("Foe"), "foes")
	var plain: SpellCast = SpellCasting.prepare(_mage({"class_id": "wizard"}), "Koth strikes him", [foe])
	assert_array(modifier.steps).is_empty()  # no Exotic, no change
	var caster: BattleUnit = _mage({"class_id": "wizard", "exotic": SHAPER})
	var mana: int = caster.mana()
	var cast: SpellCast = SpellCasting.prepare(caster, "Koth strikes him", [foe])
	# Reshaped to a cone before the maths: less power; and the adjustment came after it.
	assert_float(cast.effects[0].power).is_equal_approx(plain.effects[0].power * 0.8, 0.001)
	assert_int(cast.effects.size()).is_equal(2)
	assert_int(cast.mana_cost).is_greater(plain.mana_cost + 1)
	assert_int(caster.mana()).is_equal(mana)  # preparing is only a preview
	assert_bool(SpellCasting.resolve(cast, _mark_applied).ok).is_true()
	assert_int(caster.mana()).is_equal(mana - cast.mana_cost)
	assert_array(modifier.steps).contains_exactly(["shape", "adjust", "after 2"])


func test_an_exotic_can_stop_a_cast() -> void:
	SpellModifier.register(SHAPER, RefusingModifier.new())
	var cast: SpellCast = SpellCasting.prepare(_mage({"class_id": "wizard", "exotic": SHAPER}), "Dral heals me")
	assert_str(SpellCasting.resolve(cast, _mark_applied).message).contains("Not today.")


func test_exotics_of_every_discipline_can_change_spells() -> void:
	var foe: BattleUnit = _unit(KIT.hero("Foe"), "foes")
	for pair: Array in [["fighter", "martial.flow"], ["wizard", SHAPER], ["cleric", "spiritual.malediction"], ["druid", "primal.primal_cycle"]]:
		var modifier: TestModifier = TestModifier.new()
		assert_bool(SpellModifier.register(str(pair[1]), modifier).ok).override_failure_message(str(pair)).is_true()
		SpellCasting.prepare(_mage({"class_id": pair[0], "exotic": pair[1]}), "Koth strikes him", [foe])
		assert_array(modifier.steps).override_failure_message(str(pair)).contains_exactly(["shape", "adjust"])
		SpellModifier.unregister(str(pair[1]))
	assert_bool(SpellModifier.register("arcane.nothing", TestModifier.new()).ok).is_false()


func test_an_exotic_without_a_modifier_casts_as_usual() -> void:
	var foe: BattleUnit = _unit(KIT.hero("Foe"), "foes")
	var plain: SpellCast = SpellCasting.prepare(_mage({"class_id": "fighter"}), "Koth strikes him", [foe])
	var cast: SpellCast = SpellCasting.prepare(_mage({"class_id": "fighter", "exotic": "martial.flow"}), "Koth strikes him", [foe])
	assert_bool(cast.is_ready()).is_true()
	assert_int(cast.mana_cost).is_equal(plain.mana_cost)
	assert_float(cast.effects[0].power).is_equal(plain.effects[0].power)


func test_known_words_are_learned_forgotten_and_saved() -> void:
	var c: CharacterState = CharacterState.new("Bram")
	assert_bool(c.learn_true_word("koth").ok).is_true()
	assert_bool(c.learn_true_word("Koth").ok).is_false()
	assert_bool(c.learn_true_word("Abracadabra").ok).is_false()
	c.learn_true_word("Dral")
	assert_bool(c.forget_true_word("Dral").ok).is_true()
	var loaded: CharacterState = CharacterState.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())) as Dictionary)
	assert_array(loaded.true_words).contains_exactly([TrueWords.find_id("Koth")])
