class_name SpellModifier
extends RefCounted
## What an Exotic does to True Word spells. Each Arcane or Spiritual Exotic gets its own small
## script that extends this, overrides the steps it needs and is registered under its id:
##
##     SpellModifier.register("arcane.spellshape", SpellshapeModifier.new())
##
## [SpellCasting] then calls it for every cast by a character with that Exotic. No Exotic is
## registered yet; their rules come with the class redesign's phase 4 and later.
##
## The first two steps also run for previews, so they may only change the [SpellCast].

## Only these disciplines' Exotics change True Words (decided 2026-12-17).
const DISCIPLINES: Array[String] = ["arcane", "spiritual"]

static var _by_exotic: Dictionary = {}


static func register(exotic_id: String, modifier: SpellModifier) -> ActionResult:
	var exotic: Dictionary = ClassPathCatalog.entry("exotics", exotic_id)
	if exotic.is_empty():
		return ActionResult.failure("There's no Exotic \"%s\"." % exotic_id)
	if not DISCIPLINES.has(str(exotic["discipline"])):
		return ActionResult.failure("%s is %s; only Arcane and Spiritual Exotics change True Words." % [exotic["name"], exotic["discipline"]])
	_by_exotic[exotic_id] = modifier
	return ActionResult.success()


static func unregister(exotic_id: String) -> void:
	_by_exotic.erase(exotic_id)


## The modifiers that apply to a caster's spells.
static func for_caster(caster: BattleUnit) -> Array[SpellModifier]:
	var found: Array[SpellModifier] = []
	if caster.is_character():
		var modifier: SpellModifier = _by_exotic.get(caster.character().class_path.exotic_id()) as SpellModifier
		if modifier != null:
			found.append(modifier)
	return found


## Step 1, before cost and power are worked out: change what the spell asks for (its delivery,
## scale, effects...). Cost and power follow from that.
func shape_spell(_cast: SpellCast) -> void:
	pass


## Step 2, with the cost and every effect worked out but nothing paid: change the mana cost or
## the effects, or add a problem to stop the cast.
func adjust_cast(_cast: SpellCast) -> void:
	pass


## Step 3, after the effects landed: react to what they did.
func after_cast(_cast: SpellCast) -> void:
	pass
