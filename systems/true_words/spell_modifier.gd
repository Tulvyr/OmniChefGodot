class_name SpellModifier
extends RefCounted
## What an Exotic does to True Word spells. An Exotic of any discipline may have one, but doesn't
## have to: the ones that change spells each get a small script that extends this, overrides the
## steps it needs and is registered under the Exotic's id:
##
##     SpellModifier.register("arcane.replication", ReplicationModifier.new())
##
## [SpellCasting] then calls it for every cast by a character with that Exotic. The ones in the
## game are listed in [constant BUILT_IN] and need no registering; the rest come with the class
## redesign's phase 4 and later.
##
## The first two steps also run for previews, so they may only change the [SpellCast].

const BUILT_IN: Dictionary = {"arcane.spellshape": "res://systems/true_words/spellshape_modifier.gd"}

static var _by_exotic: Dictionary = {}


static func register(exotic_id: String, modifier: SpellModifier) -> ActionResult:
	if ClassPathCatalog.entry("exotics", exotic_id).is_empty():
		return ActionResult.failure("There's no Exotic \"%s\"." % exotic_id)
	_by_exotic[exotic_id] = modifier
	return ActionResult.success()


static func unregister(exotic_id: String) -> void:
	_by_exotic.erase(exotic_id)


## The modifiers that apply to a caster's spells.
static func for_caster(caster: BattleUnit) -> Array[SpellModifier]:
	var found: Array[SpellModifier] = []
	if caster.is_character():
		var exotic_id: String = caster.character().class_path.exotic_id()
		if BUILT_IN.has(exotic_id) and not _by_exotic.has(exotic_id):
			_by_exotic[exotic_id] = (load(str(BUILT_IN[exotic_id])) as GDScript).new()
		var modifier: SpellModifier = _by_exotic.get(exotic_id) as SpellModifier
		if modifier != null:
			found.append(modifier)
	return found


## The shapes this Exotic can give a spell, for the player to pick from (see [member SpellCast.shape]).
func spell_shapes() -> PackedStringArray:
	return PackedStringArray()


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
