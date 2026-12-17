class_name SpellCast
extends RefCounted
## One cast on its way through [SpellCasting]: who casts what on whom, what it costs, and what
## it did. [SpellModifier]s change it along the way.

var caster: BattleUnit
var targets: Array[BattleUnit] = []
var spell: Spell
## The shape asked for, for an Exotic that offers some ("" for none).
var shape: String = ""
## How many targets it may have, if a modifier decides; -1 leaves it to the phrase.
var target_limit: int = -1
## Mana this caster pays.
var mana_cost: int = 0
var effects: Array[SpellEffect] = []
## Why the cast can't happen. Empty means it can. A modifier may add its own.
var problems: PackedStringArray = PackedStringArray()
## Extra lines for the combat log.
var notes: PackedStringArray = PackedStringArray()
## Room for a modifier to remember something between its steps.
var data: Dictionary = {}


func is_ready() -> bool:
	return problems.is_empty()
