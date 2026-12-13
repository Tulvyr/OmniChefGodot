class_name TroopCatalog
extends RefCounted
## The troop types: what each costs and takes to train (data/army/troops.json) and how it fights
## (data/army/troop_combat.json). A troop's role sorts it into a combat type (infantry, ranged,
## cavalry...), which sets its soldiers, speed, reach and turn order; its tier (basic,
## professional, elite) sets HP and damage per soldier and armour. A better-quality troop
## (from a better lineage) gets troop_lineages.json's quality bonus on HP and damage.

const TROOPS: String = "army/troops"
const COMBAT: String = "army/troop_combat"
const LINEAGES: String = "army/troop_lineages"
const PROGRESSION: String = "army/troop_progression"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _all() -> Array:
	return _data().array_value(TROOPS, "troops")


## Every troop id, in the data's order.
static func ids() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for entry: Variant in _all():
		result.append(str((entry as Dictionary).get("id", "")))
	return result


static func exists(troop_id: String) -> bool:
	return not definition(troop_id).is_empty()


## The troops.json entry for [param troop_id], or {} if there's none.
static func definition(troop_id: String) -> Dictionary:
	for entry: Variant in _all():
		if str((entry as Dictionary).get("id", "")) == troop_id:
			return entry as Dictionary
	return {}


static func name_of(troop_id: String) -> String:
	return str(definition(troop_id).get("name", troop_id))


static func role(troop_id: String) -> String:
	return str(definition(troop_id).get("role", ""))


static func tier(troop_id: String) -> String:
	return str(definition(troop_id).get("progression_tier", "basic"))


## The combat type of [param troop_id] (infantry, ranged, cavalry, flyer, sappers, siege, beast).
static func combat_type(troop_id: String) -> String:
	var types: Dictionary = _data().dict_value(COMBAT, "ROLE_TYPES")
	return str(types.get(role(troop_id), _data().string_value(COMBAT, "DEFAULT_TYPE")))


static func type_spec(type_id: String) -> Dictionary:
	return _data().dict_value(COMBAT, "TYPES").get(type_id, {}) as Dictionary


static func type_name(type_id: String) -> String:
	return str(type_spec(type_id).get("name", type_id.capitalize()))


## How many soldiers a full regiment has.
static func soldiers(troop_id: String) -> int:
	return int(type_spec(combat_type(troop_id)).get("soldiers", 1))


## Tiles a troop can move in a turn (the grid's default speed if the type doesn't say).
static func speed(troop_id: String) -> int:
	return int(type_spec(combat_type(troop_id)).get("speed", HexMovement.default_speed()))


## How far a troop can attack: 1 is melee, more is ranged (needing line of sight).
static func reach(troop_id: String) -> int:
	return int(type_spec(combat_type(troop_id)).get("reach", 1))


static func initiative(troop_id: String) -> float:
	return float(type_spec(combat_type(troop_id)).get("initiative", 1))


## The quality bonus in percent for a troop of [param quality].
static func quality_bonus(quality: String) -> float:
	return float(_data().dict_value(LINEAGES, "quality_bonus_percent").get(Qualities.normalize(quality), 0))


## {hp_per_soldier, damage_per_soldier, armour_percent} for [param troop_id] at [param quality].
static func combat_stats(troop_id: String, quality: String = "Common") -> Dictionary:
	var by_tier: Dictionary = _data().dict_value(COMBAT, "STATS").get(combat_type(troop_id), {}) as Dictionary
	var spec: Dictionary = by_tier.get(tier(troop_id), by_tier.get("basic", {})) as Dictionary
	var factor: float = 1.0 + quality_bonus(quality) / 100.0
	return {
		"hp_per_soldier": maxi(1, roundi(float(spec.get("hp_per_soldier", 10)) * factor)),
		"damage_per_soldier": float(spec.get("damage_per_soldier", 1.0)) * factor,
		"armour_percent": minf(float(spec.get("armour_percent", 0)), _data().float_value(COMBAT, "MAX_ARMOUR_PERCENT")),
	}


## Extra damage in percent that [param troop_id] deals to a troop of combat type [param target_type].
static func bonus_against(troop_id: String, target_type: String) -> float:
	var table: Dictionary = _data().dict_value(COMBAT, "ROLE_BONUS_VS").get(role(troop_id), {}) as Dictionary
	return float(table.get(target_type, 0))


## Resources to train one regiment (food, wood...) plus "copper".
static func training_cost(troop_id: String) -> Dictionary:
	var spec: Dictionary = definition(troop_id)
	var cost: Dictionary = (spec.get("costs", {}) as Dictionary).duplicate()
	cost["copper"] = int(spec.get("treasury_cost_copper", 0))
	return cost


static func training_minutes(troop_id: String) -> int:
	return int(definition(troop_id).get("training_time_minutes", 0))


## The building that trains [param troop_id] and the level it needs: {building: level}. The
## troop's tier also sets a minimum (troop_progression.json); the higher of the two counts.
static func training_requirement(troop_id: String) -> Dictionary:
	var spec: Dictionary = definition(troop_id)
	var tier_minimum: int = int(_data().dict_value(PROGRESSION, "minimum_building_levels").get(tier(troop_id), 1))
	return {str(spec.get("required_building", "")): maxi(int(spec.get("required_building_level", 1)), tier_minimum)}


## Daily upkeep of one regiment: {food, copper, arcane_crystal} plus any other goods it lists.
static func daily_upkeep(troop_id: String) -> Dictionary:
	var spec: Dictionary = definition(troop_id)
	var upkeep: Dictionary = {
		"food": int(spec.get("food_upkeep_per_day", 0)),
		"copper": int(spec.get("treasury_upkeep_copper_per_day", 0)),
		"arcane_crystal": int(spec.get("arcane_crystal_upkeep_per_day", 0)),
	}
	var other: Dictionary = spec.get("other_upkeep_per_day", {}) as Dictionary
	for good: Variant in other:
		upkeep[str(good)] = int(upkeep.get(str(good), 0)) + int(other[good])
	return upkeep
