class_name Titles
extends RefCounted
## Noble titles (Commoner up to King or Queen), their monthly stipends, and promotion pay.
## Ported from the Python constants.py and items.py. Separate from Renown.


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func ladder() -> PackedStringArray:
	return _data().string_list("rpg/constants", "TITLE_LADDER")


## The proper spelling of a title typed any way, or "" if it isn't one.
static func normalize(title: String) -> String:
	var key: String = title.strip_edges().to_lower()
	for known: String in ladder():
		if known.to_lower() == key:
			return known
	return ""


## Promotion rank: Commoner 0 up to King and Queen 8 (Prince and Princess share a rank).
static func rank(title: String) -> int:
	return int(_data().dict_value("rpg/constants", "TITLE_RANK_INDEX").get(normalize(title), -1))


## Minimum monthly stipend in copper.
static func stipend_min_copper(title: String) -> int:
	return int(_data().dict_value("rpg/constants", "STIPEND_MIN_COPPER").get(normalize(title), 0))


## Starting money for a new character: five months at the minimum stipend.
static func starting_money(title: String) -> int:
	return 5 * stipend_min_copper(title)


## Copper paid on promotion: 5x the minimum stipend of every newly reached rank, intermediate
## ranks included. A demotion or a sideways move pays 0.
static func promotion_grant(old_title: String, new_title: String) -> int:
	var old_rank: int = rank(old_title)
	var new_rank: int = rank(new_title)
	if old_rank < 0 or new_rank < 0:
		return 0
	var title_for_rank: Dictionary = _data().dict_value("rpg/items", "_TITLE_FOR_RANK")
	var total: int = 0
	for r: int in range(old_rank + 1, new_rank + 1):
		total += 5 * stipend_min_copper(str(title_for_rank.get(str(r), "")))
	return total
