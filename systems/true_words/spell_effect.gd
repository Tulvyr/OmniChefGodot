class_name SpellEffect
extends RefCounted
## One effect of a cast on one target: 12 damage to a goblin, a barrier on an ally...

## "damage", "destruction", "healing", "protection" or "binding".
var kind: String = ""
var target: BattleUnit
## Strength after the caster's stats: damage before defences, HP healed, barrier or binding strength.
var power: float = 0.0
## The target shrugged it off.
var resisted: bool = false
## Filled while resolving: whether it did anything, how much, and a note for the log.
var applied: bool = false
var amount: int = 0
var note: String = ""


static func create(kind_: String, target_: BattleUnit, power_: float) -> SpellEffect:
	var effect: SpellEffect = SpellEffect.new()
	effect.kind = kind_
	effect.target = target_
	effect.power = power_
	return effect
