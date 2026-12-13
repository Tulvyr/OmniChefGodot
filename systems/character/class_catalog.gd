class_name ClassCatalog
extends RefCounted
## The 20 classes, each with one passive that's always on in battle, and the stat weights that
## bias which stats a class's gear rolls. Ported from the Python class_passives.py.
##
## A passive's effects map an effect key to a value, for example {"rage_damage": 25.0}. The keys
## are listed at the top of the Python class_passives.py; the battle rules (step 3) apply them.


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func classes() -> PackedStringArray:
	return _data().string_list("rpg/constants", "CLASSES")


## The proper spelling of a class name, or "".
static func normalize(class_id: String) -> String:
	for known: String in classes():
		if known.to_lower() == class_id.strip_edges().to_lower():
			return known
	return ""


## {name, description, effects} for a class, or {} for none (enemies have no class).
static func passive(class_id: String) -> Dictionary:
	var proper: String = normalize(class_id)
	if proper.is_empty():
		return {}
	return _data().dict_value("rpg/class_passives", "CLASS_PASSIVES").get(proper, {}) as Dictionary


## One effect of a class's passive, or 0 if it has none.
static func passive_value(class_id: String, effect: String) -> float:
	var effects: Dictionary = passive(class_id).get("effects", {}) as Dictionary
	return float(effects.get(effect, 0.0))


## Below this share of max HP, Rage applies.
static func rage_below() -> float:
	return _data().float_value("rpg/class_passives", "RAGE_BELOW")


## Stat weights for a class's gear; unknown classes get the default (every stat 1.0).
static func stat_weights(class_id: String) -> Dictionary:
	var proper: String = normalize(class_id)
	var table: Dictionary = _data().dict_value("rpg/constants", "CLASS_STAT_WEIGHTS")
	if table.has(proper):
		return table[proper] as Dictionary
	return _data().dict_value("rpg/constants", "DEFAULT_CLASS_STAT_WEIGHTS")
