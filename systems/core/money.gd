class_name Money
extends RefCounted
## Money is counted in copper. 100 copper = 1 silver, 100 silver = 1 gold, 100 gold = 1 platinum,
## 100 platinum = 1 arcanite. Ported from the Python items.py.

const COPPER_PER_SILVER: int = 100
const COPPER_PER_GOLD: int = 10_000
const COPPER_PER_PLATINUM: int = 1_000_000
const COPPER_PER_ARCANITE: int = 100_000_000


## {arcanite, platinum, gold, silver, copper}; each 0 to 99 except arcanite.
static func to_parts(copper: int) -> Dictionary:
	var rest: int = maxi(0, copper)
	var arcanite: int = rest / COPPER_PER_ARCANITE
	rest %= COPPER_PER_ARCANITE
	var platinum: int = rest / COPPER_PER_PLATINUM
	rest %= COPPER_PER_PLATINUM
	var gold: int = rest / COPPER_PER_GOLD
	rest %= COPPER_PER_GOLD
	return {"arcanite": arcanite, "platinum": platinum, "gold": gold, "silver": rest / COPPER_PER_SILVER,
		"copper": rest % COPPER_PER_SILVER}


## "2 gold, 50 silver" style text; "0 copper" for nothing.
static func format(copper: int) -> String:
	if copper <= 0:
		return "0 copper"
	var parts: Dictionary = to_parts(copper)
	var bits: PackedStringArray = PackedStringArray()
	for unit: String in ["arcanite", "platinum", "gold", "silver", "copper"]:
		if int(parts[unit]) > 0:
			bits.append("%d %s" % [int(parts[unit]), unit])
	return ", ".join(bits)


static func from_parts(copper: int = 0, silver: int = 0, gold: int = 0, platinum: int = 0, arcanite: int = 0) -> int:
	return copper + silver * COPPER_PER_SILVER + gold * COPPER_PER_GOLD + platinum * COPPER_PER_PLATINUM + arcanite * COPPER_PER_ARCANITE
