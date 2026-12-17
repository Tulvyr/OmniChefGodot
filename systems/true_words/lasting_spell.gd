class_name LastingSpell
extends RefCounted
## A cast whose barriers or bindings are still in place: how long it lasts, what it costs to keep
## up, and whom it holds. The strength left is on the target ([member BattleUnit.barrier] or
## [member BattleUnit.binding]).

const RULES: String = "rpg/true_words"

var caster: BattleUnit
var phrase: String = ""
## Mana paid at the start of each of the caster's turns. Unpaid, the spell ends.
var upkeep: int = 0
## The caster's turns left; 0 means no limit.
var rounds_left: int = 0
## Pairs of [BattleUnit, "barrier" or "binding"].
var holds: Array = []


static func create(cast: SpellCast) -> LastingSpell:
	var rules: Dictionary = GameDataStore.shared().dict_value(RULES, "DURATION_RULES")[cast.spell.duration] as Dictionary
	var lasting: LastingSpell = LastingSpell.new()
	lasting.caster = cast.caster
	lasting.phrase = cast.spell.phrase
	lasting.rounds_left = int(rules["rounds"])
	lasting.upkeep = ceili(cast.mana_cost * float(rules["upkeep"]))
	return lasting


## Let go of one target.
func release(target: BattleUnit, kind: String) -> void:
	holds = holds.filter(func(hold: Array) -> bool: return hold[0] != target or hold[1] != kind)


## Forget barriers and bindings that were broken.
func drop_broken() -> void:
	holds = holds.filter(func(hold: Array) -> bool: return float((hold[0] as BattleUnit).get(str(hold[1]))) > 0.0)


## End it: every barrier and binding it still holds is gone.
func end() -> void:
	for hold: Array in holds:
		(hold[0] as BattleUnit).set(str(hold[1]), 0.0)
	holds.clear()
