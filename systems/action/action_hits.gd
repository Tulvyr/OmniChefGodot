class_name ActionHits
extends RefCounted
## What happens when a swinging weapon touches someone in real-time combat. Damage uses the normal
## game's weapon rolls, critical hits, armour and Versatility; dodging and blocking are up to the
## player's timing instead of dice.

const DODGED: String = "dodged"
const BLOCKED: String = "blocked"
const GUARD_BROKEN: String = "guard_broken"
const HIT: String = "hit"


## Resolve [param attacker]'s current swing touching [param defender]. [param angle] is how far
## from straight ahead the attacker stands, as the defender sees it (0 to 180 degrees).
## Returns {result, damage, critical, staggered, killed}, or {} if this swing can't hurt it
## (not in its active part, already hit, or dead). A roll only dodges while it lasts: a weapon still
## passing through when the safe part ends does hit.
static func resolve(attacker: ActionFighter, defender: ActionFighter, angle: float, rng: GameRng) -> Dictionary:
	if attacker.phase() != ActionFighter.ACTIVE or not defender.is_alive() or attacker.struck.has(defender):
		return {}
	var outcome: Dictionary = {"result": HIT, "damage": 0, "critical": false, "staggered": false, "killed": false}
	if defender.is_untouchable():
		outcome["result"] = DODGED
		return outcome
	attacker.struck.append(defender)
	var rules: Dictionary = ActionFighter.attack_rules(attacker.attack)
	var rolled: Array = attacker.unit.roll_strike(rng, "", attacker.attack == "heavy")
	var amount: float = float(rolled[0]) * float(rules["damage"]) * attacker.blow_factor("damage")
	amount *= ActionFighter._rule("DAMAGE_SCALE", "hero" if attacker.is_hero else "enemy")
	if rng.next_float() * 100.0 < BattleRules.crit_chance(attacker.unit):
		outcome["critical"] = true
		amount *= BattleRules.crit_multiplier(attacker.unit) * BattleRules.critical_taken_factor(attacker.unit, defender.unit)
	var impact: float = float(rules["impact"]) * attacker.blow_factor("impact")
	if defender.is_blocking() and angle <= ActionFighter._rule("BLOCK", "arc") / 2.0:
		defender.spend_stamina(defender.block_cost(impact))
		outcome["result"] = BLOCKED if defender.stamina > 0.0 else GUARD_BROKEN
		amount *= ActionFighter._rule("BLOCK", "damage_taken" if defender.unit.shield() != null else "damage_taken_without_shield")
	outcome["damage"] = defender.unit.receive_damage(amount, str(rolled[1]))
	if not defender.unit.is_alive():
		outcome["killed"] = true
		defender.die()
	elif outcome["result"] == GUARD_BROKEN:
		defender.stagger(ActionFighter._rule("STAGGER", "guard_broken"))
		outcome["staggered"] = true
	elif outcome["result"] == HIT:
		outcome["staggered"] = defender.take_impact(impact)
	return outcome
