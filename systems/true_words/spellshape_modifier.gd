class_name SpellshapeModifier
extends SpellModifier
## The Arcane Exotic Spellshape: a True Word can be cast as a Focus, Line, Cone or Burst instead
## of the way the phrase is worded. Its effect stays the same; the wider it goes, the less each
## target gets, and it costs more mana. The shapes' numbers are in data/battle/abilities.json.
##
## [PartyBattle] works out who stands in the shape. Without a shape this changes nothing.


static func shapes() -> Dictionary:
	return GameDataStore.shared().dict_value("battle/abilities", "SPELL_SHAPES")


func spell_shapes() -> PackedStringArray:
	return PackedStringArray(shapes().keys())


func shape_spell(cast: SpellCast) -> void:
	if not shapes().has(cast.shape):
		return
	# The whole spell is worked out for one target; the shape decides how many it reaches.
	cast.spell.target_load = 1.0
	cast.target_limit = 1 if int((shapes()[cast.shape] as Dictionary)["length"]) == 0 else 1000


func adjust_cast(cast: SpellCast) -> void:
	if not shapes().has(cast.shape):
		return
	var rules: Dictionary = shapes()[cast.shape] as Dictionary
	cast.mana_cost = ceili(cast.mana_cost * float(rules["cost"]))
	for effect: SpellEffect in cast.effects:
		effect.power *= float(rules["power"])
		# A weaker share is easier to resist.
		if cast.spell.hostile and not cast.spell.willing and effect.target != cast.caster and (effect.kind == "binding" or cast.spell.inside_body):
			effect.resisted = effect.power < SpellCasting.resistance(effect.target, effect.kind, cast.spell.inside_body)
