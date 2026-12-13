class_name Creatures
extends RefCounted
## What a creature is (beast, undead, ...), apart from how it fights (its enemy type: Brute,
## Caster, ...). The kind decides which beast parts it can drop; humanoids drop gear but no
## parts. Ported from the Python creatures.py; the lists are in data/rpg/creatures.json.

const TABLE: String = "rpg/creatures"


static func kinds() -> PackedStringArray:
	return GameDataStore.shared().string_list(TABLE, "CREATURE_KINDS")


static func default_kind() -> String:
	return GameDataStore.shared().string_value(TABLE, "DEFAULT_CREATURE_KIND")


## The kind in lower case, or "" if it isn't one.
static func normalize(kind: String) -> String:
	var clean: String = kind.strip_edges().to_lower()
	return clean if kinds().has(clean) else ""


## True for kinds that never drop beast parts (humanoids).
static func is_partless(kind: String) -> bool:
	return GameDataStore.shared().string_list(TABLE, "PARTLESS_CREATURE_KINDS").has(normalize(kind))
