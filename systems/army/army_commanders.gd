class_name ArmyCommanders
extends RefCounted
## Generic commanders: captains trained at a military building (barracks, archery range,
## stables, mage tower, siege workshop). Each boosts the troops its building trains; an
## archery-range captain makes archers hit harder. Numbers are in data/army/troop_combat.json.

const COMBAT: String = "army/troop_combat"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _spec(building: String) -> Dictionary:
	return _data().dict_value(COMBAT, "GENERIC_COMMANDERS").get(building, {}) as Dictionary


## The buildings that train commanders.
static func buildings() -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for key: Variant in _data().dict_value(COMBAT, "GENERIC_COMMANDERS"):
		result.append(str(key))
	return result


static func title(building: String) -> String:
	return str(_spec(building).get("title", "Captain"))


## Extra damage in percent a commander from [param building] gives to [param troop_id] (0 if
## the building doesn't cover it).
static func bonus_for(building: String, troop_id: String) -> float:
	var spec: Dictionary = _spec(building)
	if spec.is_empty():
		return 0.0
	var types: Array = spec.get("types", []) as Array
	var roles: Array = spec.get("roles", []) as Array
	if types.has(TroopCatalog.combat_type(troop_id)) or roles.has(TroopCatalog.role(troop_id)):
		return float(spec.get("damage_percent", 0))
	return 0.0


## Train a generic commander at [param building]: a character of the building's class at
## GENERIC_COMMANDER_LEVEL with GENERIC_COMMANDER_LEADERSHIP. Returns null and fills
## [param errors] if the building doesn't train commanders.
static func train(building: String, character_id: String, rng: GameRng, display_name: String = "",
		errors: Array[String] = []) -> CharacterState:
	var spec: Dictionary = _spec(building)
	if spec.is_empty():
		errors.append("%s doesn't train commanders; these do: %s." % [building, ", ".join(buildings())])
		return null
	var captain: CharacterState = CharacterState.new(display_name if not display_name.is_empty() else title(building))
	captain.character_id = character_id
	captain.roll_primary_stats(rng)
	var picked: ActionResult = captain.grant_class(str(spec.get("class", "Fighter")))
	if not picked.ok:
		errors.append(picked.message)
		return null
	var level: int = _data().int_value(COMBAT, "GENERIC_COMMANDER_LEVEL")
	if level > 1:
		captain.level_up(level - 1)
	captain.base_stats["Leadership"] = int(captain.base_stats.get("Leadership", 0)) + _data().int_value(COMBAT, "GENERIC_COMMANDER_LEADERSHIP")
	if captain.free_points > 0:
		captain.spend_free_points({"Leadership": captain.free_points})
	captain.full_heal()
	return captain
