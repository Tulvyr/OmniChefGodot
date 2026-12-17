class_name ClassPathCatalog
extends RefCounted
## Everything a class path is made of: tiers, disciplines, classes, subclasses, Exotics, Class
## Signatures and ultimates. All of it is read from data/rpg/class_path/.
##
## Everything has a stable id that never changes ("scout", "scout.marksman", "martial.flow");
## display names live in the data and can be renamed freely.

const FOLDER: String = "rpg/class_path/"
## Section -> the list inside that section's file.
const LISTS: Dictionary = {
	"tiers": "TIERS", "disciplines": "DISCIPLINES", "classes": "CLASSES", "subclasses": "SUBCLASSES",
	"exotics": "EXOTICS", "signatures": "SIGNATURES", "path_ultimates": "PATH_ULTIMATES",
	"class_ultimates": "CLASS_ULTIMATES",
}


static func _data() -> GameDataStore:
	return GameDataStore.shared()


## A whole list, id -> entry. [param section] is a key of [constant LISTS].
static func entries(section: String) -> Dictionary:
	return _data().dict_value(FOLDER + section, str(LISTS[section]))


static func ids(section: String) -> PackedStringArray:
	return PackedStringArray(entries(section).keys())


## One entry, or {} if there's none with that id.
static func entry(section: String, id: String) -> Dictionary:
	return entries(section).get(id, {}) as Dictionary


## The display name for an id, or "".
static func name_of(section: String, id: String) -> String:
	return str(entry(section, id).get("name", ""))


## The id for an id or a display name in any spelling, or "".
static func find_id(section: String, id_or_name: String) -> String:
	var wanted: String = id_or_name.strip_edges().to_lower()
	if wanted.is_empty():
		return ""
	var list: Dictionary = entries(section)
	for id: String in list:
		if id == wanted or str((list[id] as Dictionary).get("name", "")).to_lower() == wanted:
			return id
	return ""


## The level that opens a tier: the gear level gate of its badge, so paths and loot rise together.
static func tier_level(tier: String) -> int:
	var badge: String = str(entry("tiers", tier).get("badge", ""))
	return int(_data().dict_value("rpg/constants", "QUALITY_MIN_LEVEL").get(badge, 0))


## A tier's full name for the screen, such as "Exotic Specialization".
static func tier_label(tier: String) -> String:
	var data: Dictionary = entry("tiers", tier)
	return "%s %s" % [data.get("badge", ""), data.get("name", "")]


static func discipline_of_class(class_id: String) -> String:
	return str(entry("classes", class_id).get("discipline", ""))


## The ids in [param section] whose [param field] is [param value], such as a class's subclasses.
static func ids_where(section: String, field: String, value: String) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	var list: Dictionary = entries(section)
	for id: String in list:
		if str((list[id] as Dictionary).get(field, "")) == value:
			found.append(id)
	return found


## The one id in [param section] whose [param field] is [param value], or "".
static func _only(section: String, field: String, value: String) -> String:
	var found: PackedStringArray = ids_where(section, field, value) if not value.is_empty() else PackedStringArray()
	return found[0] if not found.is_empty() else ""


static func signature_of(class_id: String) -> String:
	return _only("signatures", "class", class_id)


static func class_ultimate_of(class_id: String) -> String:
	return _only("class_ultimates", "class", class_id)


static func path_ultimate_of(subclass_id: String) -> String:
	return _only("path_ultimates", "subclass", subclass_id)


## The Resonance line an Exotic has with a subclass, or "".
static func resonance(exotic_id: String, subclass_id: String) -> String:
	for line: Variant in entry("exotics", exotic_id).get("resonance", []):
		if str((line as Dictionary).get("subclass", "")) == subclass_id:
			return str((line as Dictionary).get("effect", ""))
	return ""


## Stat weights for a class's gear; no class gets the default (every stat 1.0).
static func stat_weights(class_id: String) -> Dictionary:
	var weights: Dictionary = entry("classes", class_id).get("stat_weights", {}) as Dictionary
	return weights if not weights.is_empty() else _data().dict_value("rpg/constants", "DEFAULT_CLASS_STAT_WEIGHTS")


# ----- stand-in passives -----
# TEMPORARY: the old class passives, until the Class Signatures have battle rules.


## {name, description, effects} for a class, or {} for none.
static func passive(class_id: String) -> Dictionary:
	return _data().dict_value("rpg/class_passives", "STAND_IN_PASSIVES").get(class_id, {}) as Dictionary


## One effect of a class's passive, or 0 if it has none.
static func passive_value(class_id: String, effect: String) -> float:
	return float((passive(class_id).get("effects", {}) as Dictionary).get(effect, 0.0))


## Below this share of max HP, Rage applies.
static func rage_below() -> float:
	return _data().float_value("rpg/class_passives", "RAGE_BELOW")
