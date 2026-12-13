class_name Techniques
extends RefCounted
## Battle moves: which move each skill gives, and which techniques each enemy type knows.
## Only the data lookups live here; what a move does in battle is ported with combat (step 3).
## Ported from the Python battle.py.
##
## A skill's move comes from its stat (Strength gives power_strike, Agility gives flurry...).
## Leadership skills give no party-battle move, since Leadership is for armies.

const BATTLE: String = "rpg/battle"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


## The move a skill gives in battle, or "" (for Leadership skills).
static func skill_move(skill: SkillState) -> String:
	return str(_data().dict_value(BATTLE, "SKILL_MOVE_BY_STAT").get(skill.associated_stat, ""))


## A move's numbers with its rank applied: multiplier, cooldown, hits, crit bonus, exposed
## percent or heal percent, whichever the move uses.
static func skill_move_stats(move: String, rank: int) -> Dictionary:
	var spec: Dictionary = _data().dict_value(BATTLE, "SKILL_MOVES").get(move, {}) as Dictionary
	var extra_ranks: int = maxi(0, rank - 1)
	var result: Dictionary = {"move": move, "cooldown": int(spec.get("cooldown", 0)), "hits": int(spec.get("hits", 1))}
	if spec.has("multiplier"):
		result["multiplier"] = float(spec["multiplier"]) + float(spec.get("per_rank", 0.0)) * extra_ranks
	if spec.has("crit_bonus"):
		result["crit_bonus"] = float(spec["crit_bonus"]) + float(spec.get("crit_per_rank", 0.0)) * extra_ranks
	if spec.has("exposed"):
		result["exposed"] = float(spec["exposed"]) + float(spec.get("exposed_per_rank", 0.0)) * extra_ranks
	if spec.has("heal"):
		result["heal"] = float(spec["heal"]) + float(spec.get("heal_per_rank", 0.0)) * extra_ranks
	result["damaging"] = _data().string_list(BATTLE, "DAMAGING_SKILL_MOVES").has(move)
	return result


## The techniques an enemy of [param enemy_type] knows; Bosses also know the Boss techniques.
static func enemy_techniques(enemy_type: String, rank: String = "Standard") -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for technique: Variant in _data().dict_value(BATTLE, "ENEMY_TECHNIQUES_BY_TYPE").get(enemy_type, []):
		result.append(str(technique))
	if rank == "Boss":
		for technique: String in _data().string_list(BATTLE, "BOSS_TECHNIQUES"):
			if not result.has(technique):
				result.append(technique)
	return result


## Share of max mana a technique costs, in percent (physical ones cost 0).
static func technique_mana_percent(technique: String) -> float:
	return float(_data().dict_value(BATTLE, "TECHNIQUE_MANA_PERCENT").get(technique, 0.0))


static func technique_cooldown(technique: String) -> int:
	return int(_data().dict_value(BATTLE, "TECHNIQUE_COOLDOWN_ROUNDS").get(technique, 0))
