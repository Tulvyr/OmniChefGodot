class_name SpellCasting
extends RefCounted
## The one way a True Word spell is cast:
##
## 1. read the phrase ([Spell]);
## 2. Exotic modifiers may reshape the spell;
## 3. work out cost and power, and from the caster's stats each effect on each target;
## 4. Exotic modifiers may adjust the cost and effects;
## 5. check everything (known words, targets, mana);
## 6. pay, then resolve each effect;
## 7. Exotic modifiers react.
##
## [method prepare] does 1 to 5 and changes nothing, so it's also the preview. [method resolve]
## does 6 and 7. Anyone can cast a True Word they know, whatever their class.
##
## Ported from the Python true_words/engine.py and casting.py. Not ported yet: skill books and
## their casting formulas (every spell scales with Intellect until then), unique effects, and
## the effects not in [constant KINDS].

const RULES: String = "rpg/true_words"
const KINDS: Array[String] = ["damage", "destruction", "healing", "protection", "binding"]
const DAMAGE_KINDS: Array[String] = ["damage", "destruction"]


static func _data() -> GameDataStore:
	return GameDataStore.shared()


## Work out a cast without doing it. Check [method SpellCast.is_ready], then [method resolve].
## [param shape] is passed on to the Exotic modifiers ([member SpellCast.shape]).
static func prepare(caster: BattleUnit, phrase: String, targets: Array[BattleUnit] = [], shape: String = "") -> SpellCast:
	var cast: SpellCast = SpellCast.new()
	cast.caster = caster
	cast.shape = shape
	var errors: Array[String] = []
	cast.spell = Spell.read(phrase, errors)
	if cast.spell == null:
		cast.problems.append_array(PackedStringArray(errors))
		return cast
	cast.targets = targets.duplicate()
	if cast.targets.is_empty() and (not cast.spell.hostile or about_caster(cast.spell)):
		cast.targets.append(caster)
	var modifiers: Array[SpellModifier] = SpellModifier.for_caster(caster)
	for modifier: SpellModifier in modifiers:
		modifier.shape_spell(cast)
	cast.spell.calculate()
	cast.mana_cost = cost_for(caster, cast.spell)
	_build_effects(cast)
	for modifier: SpellModifier in modifiers:
		modifier.adjust_cast(cast)
	_check(cast)
	return cast


## The phrase is about the caster ("heals me"). Without a target, such a spell falls on the
## caster, and so does one that harms nobody.
static func about_caster(spell: Spell) -> bool:
	return spell.targeting == "self" or TrueWords.cue("caster_is_target", spell.phrase)


## A spell costs more at higher levels and less with Thrifty gear.
static func cost_for(caster: BattleUnit, spell: Spell) -> int:
	var thrift: float = GearPerks.cap_value("mana_cost", caster.gear_value("mana_cost"))
	var multiplier: float = StatFormulas.spell_cost_level_multiplier(caster.level()) * (1.0 - thrift / 100.0)
	return maxi(1, ceili(spell.mana_cost * multiplier))


## An effect's power in this caster's hands: Intellect, Mastery, Versatility and level.
static func power_for(caster: BattleUnit, spell: Spell, effect: String) -> float:
	var total: float = 0.0
	var by_word: Dictionary = spell.word_powers.get(effect, {}) as Dictionary
	for id: String in by_word:
		total += _scale_word(caster, float(by_word[id]))
	return total


static func _scale_word(caster: BattleUnit, base: float) -> float:
	var scaled: float = StatFormulas.outgoing_damage(base, "magical", 0.0, float(caster.stat("Intellect")),
		float(caster.stat("Mastery")), float(caster.stat("Versatility")), true)
	return scaled * StatFormulas.spell_power_level_multiplier(caster.level())


static func _build_effects(cast: SpellCast) -> void:
	for kind: String in cast.spell.effects:
		var power: float = power_for(cast.caster, cast.spell, kind)
		for target: BattleUnit in cast.targets:
			cast.effects.append(_effect_on(cast, kind, power, target))


static func _effect_on(cast: SpellCast, kind: String, power: float, target: BattleUnit) -> SpellEffect:
	var spell: Spell = cast.spell
	var effect: SpellEffect = SpellEffect.create(kind, target, power)
	if spell.hostile and not DAMAGE_KINDS.has(kind) and target != cast.caster and not spell.willing:
		effect.resisted = power < resistance(target, kind, spell.inside_body)
		if spell.inside_body:
			# Reaching into a body never gets round HP: it lands as damage or not at all.
			effect.kind = "damage"
			return effect
	if kind == "protection":
		effect.power *= _data().float_value(RULES, "BARRIER_STRENGTH_MULTIPLIER") * (1.0 + cast.caster.gear_value("barrier") / 100.0)
	return effect


## What a hostile effect's power must reach to take hold of [param target].
static func resistance(target: BattleUnit, kind: String, inside_body: bool = false) -> float:
	var total: float = 10.0 + target.stat("Will") + 0.5 * target.stat("Resilience")
	if kind != "binding":
		total += 0.25 * target.stat("Vitality")
	return total * (_data().float_value(RULES, "HOSTILE_BODY_RESISTANCE_MULTIPLIER") if inside_body else 1.0)


static func _check(cast: SpellCast) -> void:
	var spell: Spell = cast.spell
	cast.problems.append_array(spell.problems)
	for kind: String in spell.effects:
		if not KINDS.has(kind):
			cast.problems.append("%s spells aren't in the game yet." % kind.capitalize())
	var unknown: PackedStringArray = PackedStringArray()
	var known: PackedStringArray = cast.caster.character().true_words if cast.caster.is_character() else PackedStringArray()
	for id: String in spell.words:
		if not known.has(id) and not unknown.has(TrueWords.word_of(id)):
			unknown.append(TrueWords.word_of(id))
	if not unknown.is_empty():
		cast.problems.append("%s doesn't know %s." % [cast.caster.display_name(), ", ".join(unknown)])
	if cast.targets.is_empty():
		cast.problems.append("This spell needs a target.")
	var most: int = ceili(spell.target_load) if cast.target_limit < 0 else cast.target_limit
	if cast.targets.size() > most:
		cast.problems.append("This phrase covers %d target(s), not %d." % [most, cast.targets.size()])
	if cast.caster.mana() < cast.mana_cost:
		cast.problems.append("%s needs %d mana for this spell and has %d." % [cast.caster.display_name(), cast.mana_cost, cast.caster.mana()])


## Pay for a ready cast and make it happen. [param apply] is called with each [SpellEffect] that
## isn't resisted; it changes the target and fills in applied, amount and note. Nothing is paid
## if the cast isn't ready.
static func resolve(cast: SpellCast, apply: Callable) -> ActionResult:
	if not cast.is_ready():
		return ActionResult.failure(" ".join(cast.problems))
	cast.caster.spend_mana(cast.mana_cost)
	for effect: SpellEffect in cast.effects:
		if not effect.resisted:
			apply.call(effect)
	for modifier: SpellModifier in SpellModifier.for_caster(cast.caster):
		modifier.after_cast(cast)
	return ActionResult.success("", {"mana_spent": cast.mana_cost})


## How a struggle against a binding goes: [strength left, what happened]. The target's Strength
## and Vitality against the binding: equal or better breaks it, three quarters weakens it.
static func struggle(target: BattleUnit) -> Array:
	var force: float = 10.0 + target.stat("Strength") + 0.5 * target.stat("Vitality")
	if force >= target.binding:
		return [0.0, "breaks free"]
	if force >= 0.75 * target.binding:
		return [target.binding - 0.35 * force, "weakens it"]
	return [target.binding, "it holds"]
