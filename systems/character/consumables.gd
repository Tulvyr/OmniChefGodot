class_name Consumables
extends RefCounted
## Single-use items such as potions and bandages (data/rpg/consumables.json).
## Ported from the Python consumables.py.
##
## Characters carry them as counts (id to quantity), apart from gear: they take no inventory
## slot. [method apply] restores HP or mana to a unit; the battle (Step 2) also removes the
## afflictions listed in "cures" (bleed, burn, poison).
##
## Each entry: "heal_percent" / "mana_percent" restore that share of the full pool (at least
## "heal_min" / "mana_min"), "cures" lists afflictions removed, "price_copper" is a shop price.

const TABLE: String = "rpg/consumables"


static func catalog() -> Dictionary:
	return GameDataStore.shared().dict_value(TABLE, "CONSUMABLES")


static func ids() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray(catalog().keys())
	result.sort()
	return result


static func exists(consumable_id: String) -> bool:
	return catalog().has(consumable_id)


## The entry for a consumable, or {} if there's none with that id.
static func spec(consumable_id: String) -> Dictionary:
	return catalog().get(consumable_id, {}) as Dictionary


static func name_of(consumable_id: String) -> String:
	return str(spec(consumable_id).get("name", consumable_id))


static func price_copper(consumable_id: String) -> int:
	return int(spec(consumable_id).get("price_copper", 0))


static func cures(consumable_id: String) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for affliction: Variant in spec(consumable_id).get("cures", []):
		result.append(str(affliction))
	return result


## Use one consumable on [param unit]: anything with "hp" and max_hp(), and for mana "mana"
## and max_mana() (a [CharacterState] now, battle units later). It doesn't touch anyone's stock.
## The details hold consumable_id, name, healed, mana_restored and cures.
static func apply(consumable_id: String, unit: Object) -> ActionResult:
	if not exists(consumable_id):
		return ActionResult.failure("There's no consumable called \"%s\"." % consumable_id)
	var entry: Dictionary = spec(consumable_id)
	var healed: int = 0
	var restored: int = 0
	if float(entry.get("heal_percent", 0.0)) > 0.0:
		var cap: int = int(unit.call("max_hp"))
		var before: int = int(unit.get("hp"))
		var gain: int = maxi(int(entry.get("heal_min", 0)), ceili(cap * float(entry["heal_percent"]) / 100.0))
		unit.set("hp", mini(cap, before + gain))
		healed = int(unit.get("hp")) - before
	if float(entry.get("mana_percent", 0.0)) > 0.0 and unit.has_method("max_mana"):
		var cap: int = int(unit.call("max_mana"))
		var before: int = int(unit.get("mana"))
		var gain: int = maxi(int(entry.get("mana_min", 0)), ceili(cap * float(entry["mana_percent"]) / 100.0))
		unit.set("mana", mini(cap, before + gain))
		restored = int(unit.get("mana")) - before
	return ActionResult.success("", {"consumable_id": consumable_id, "name": name_of(consumable_id),
		"healed": healed, "mana_restored": restored, "cures": cures(consumable_id)})


## "Bandage ×2, Mana Potion ×1" for a stock of id to quantity, sorted by id.
static func describe_stock(stock: Dictionary) -> String:
	var keys: Array = stock.keys()
	keys.sort()
	var parts: PackedStringArray = PackedStringArray()
	for consumable_id: Variant in keys:
		parts.append("%s ×%d" % [name_of(str(consumable_id)), int(stock[consumable_id])])
	return ", ".join(parts)
