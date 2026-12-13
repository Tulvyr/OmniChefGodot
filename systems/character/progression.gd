class_name Progression
extends RefCounted
## Experience (XP) rules, ported from the Python progression.py.
##
## Reaching the next level from level L takes 100 x L XP (100 at level 1, 5,000 at level 50).
## Defeating an enemy is worth 20 x its level x a rank multiplier, adjusted by +10% for each
## level it's above the hero and -10% for each level below (between 10% and 200%).

const TABLE: String = "rpg/progression"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func max_level() -> int:
	return _data().int_value("rpg/constants", "MAX_LEVEL")


## XP needed to go from [param level] to the next (0 at the level cap).
static func experience_to_next_level(level: int) -> int:
	if level >= max_level():
		return 0
	return _data().int_value(TABLE, "XP_PER_LEVEL") * maxi(1, level)


## XP for defeating one enemy. Pass [param hero_level] to apply the level-gap adjustment.
static func enemy_experience(enemy_level: int, rank: String = "Standard", hero_level: int = -1) -> int:
	var rank_mult: Dictionary = _data().dict_value(TABLE, "ENEMY_RANK_XP_MULTIPLIER")
	var base: float = _data().float_value(TABLE, "ENEMY_XP_PER_LEVEL") * maxi(1, enemy_level) * float(rank_mult.get(rank, 1.0))
	if hero_level >= 0:
		var gap: int = enemy_level - hero_level
		var factor: float = 1.0 + _data().float_value(TABLE, "LEVEL_GAP_XP_STEP") * gap
		base *= clampf(factor, _data().float_value(TABLE, "MIN_LEVEL_GAP_XP_FACTOR"), _data().float_value(TABLE, "MAX_LEVEL_GAP_XP_FACTOR"))
	return maxi(1, StatFormulas.round_half_even(base))


## How many advancement skills a character needs before reaching [param level]. Only enforced
## when LEVEL_UP_REQUIRES_ADVANCEMENT_SKILLS is true in data/rpg/constants.json (it's off).
static func skills_required_for_level(level: int) -> int:
	if level >= 91:
		return 5
	if level >= 61:
		return 4
	if level >= 41:
		return 3
	if level >= 21:
		return 2
	if level >= 2:
		return 1
	return 0


## The Renown rank for a Renown total: Unknown, Recognized, Respected, Renowned, Famous, Legendary.
static func renown_title(renown: int) -> String:
	var rows: Array = _data().array_value("rpg/renown", "RENOWN_TITLES")
	var title: String = str((rows[0] as Array)[1]) if not rows.is_empty() else ""
	for row: Variant in rows:
		var pair: Array = row as Array
		if renown < int(pair[0]):
			break
		title = str(pair[1])
	return title
