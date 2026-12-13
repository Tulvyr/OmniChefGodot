class_name Qualities
extends RefCounted
## Quality tiers (Common up to Divine) for gear, skills and skill books.
## Ported from the Python constants.py and items.py.

const CONSTANTS: String = "rpg/constants"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


## Every tier from weakest to strongest.
static func all() -> PackedStringArray:
	return _data().string_list(CONSTANTS, "QUALITIES")


static func index_of(quality: String) -> int:
	return all().find(quality)


## The proper tier for a name or colour ("purple" -> Epic). An unknown name gives "" when
## [param strict], otherwise Common.
static func normalize(quality: String, strict: bool = false) -> String:
	var q: String = quality.strip_edges()
	if q.is_empty():
		return "Common"
	var aliases: Dictionary = _data().dict_value(CONSTANTS, "QUALITY_ALIASES")
	if aliases.has(q.to_lower()):
		return str(aliases[q.to_lower()])
	for tier: String in all():
		if tier.to_lower() == q.to_lower():
			return tier
	return "" if strict else "Common"


## Lower a randomly rolled tier to the best one a level-[param level] creature may drop, but
## never below [param floor_quality].
static func cap_for_level(quality: String, level: int, floor_quality: String = "Common") -> String:
	var tiers: PackedStringArray = all()
	var min_levels: Dictionary = _data().dict_value(CONSTANTS, "QUALITY_MIN_LEVEL")
	var index: int = tiers.find(quality)
	var lowest: int = tiers.find(floor_quality)
	while index > lowest and int(min_levels[tiers[index]]) > level:
		index -= 1
	return tiers[index]
