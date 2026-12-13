class_name FleeCheck
extends RefCounted
## Whether a troop flees after a heavy blow (data/army/army_rules.json).
##
## A troop that loses at least flee_loss_threshold of its soldiers to one attack may flee. The
## chance is flee_base_chance × H ÷ (H + Leadership), never below flee_min_chance, where H is
## flee_leadership_half_point and Leadership is the army's highest. So 0 Leadership gives 50%,
## 50 gives 33%, 100 gives 25% and 300 gives 12.5%.

const RULES: String = "army/army_rules"


static func _num(key: String) -> float:
	return GameDataStore.shared().float_value(RULES, key)


## True if losing [param lost] of the [param before] soldiers a troop had calls for a flee check.
static func is_heavy_loss(lost: int, before: int) -> bool:
	return before > 0 and lost > 0 and float(lost) / before >= _num("flee_loss_threshold")


## The flee chance (0-1) for an army with [param leadership].
static func chance(leadership: float) -> float:
	var half: float = maxf(1.0, _num("flee_leadership_half_point"))
	return maxf(_num("flee_min_chance"), _num("flee_base_chance") * half / (half + maxf(0.0, leadership)))


## Roll the check: true if the troop flees. Uses no dice unless the loss was heavy enough.
static func roll(lost: int, before: int, leadership: float, rng: GameRng) -> bool:
	if not is_heavy_loss(lost, before):
		return false
	return rng.next_float() < chance(leadership)
