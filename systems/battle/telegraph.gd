class_name Telegraph
extends RefCounted
## A big enemy attack that was announced: the tiles it will hit at the start of its user's next
## turn. The battle keeps them in [member PartyBattle.telegraphs]; the rules of each are in
## WIND_UPS of data/battle/combat_core.json.

const CORE: String = "battle/combat_core"

var actor: BattleUnit
## The WIND_UPS id.
var ability: String = ""
var cells: Array[Vector2i] = []


static func rules(ability_: String) -> Dictionary:
	return GameDataStore.shared().dict_value(CORE, "WIND_UPS").get(ability_, {}) as Dictionary


static func name_of(ability_: String) -> String:
	return str(rules(ability_).get("name", ability_))


## The wind-ups a fighter has, by its enemy type and rank (heroes have none).
static func known_by(fighter: BattleUnit) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if fighter.is_character():
		return found
	var all: Dictionary = GameDataStore.shared().dict_value(CORE, "WIND_UPS")
	for id: Variant in all:
		for pair: Variant in (all[id] as Dictionary)["by"]:
			var who: Array = pair as Array
			if (str(who[0]) == "*" or str(who[0]) == fighter.enemy_type()) and str(who[1]) == fighter.rank():
				found.append(str(id))
				break
	return found


static func mana_cost(fighter: BattleUnit, ability_: String) -> int:
	return ceili(fighter.max_mana() * float(rules(ability_).get("mana_percent", 0.0)) / 100.0)


static func create(actor_: BattleUnit, ability_: String, grid: HexGrid, center: Vector2i) -> Telegraph:
	var result: Telegraph = Telegraph.new()
	result.actor = actor_
	result.ability = ability_
	result.cells = HexShapes.radius(grid, center, int(rules(ability_).get("radius", 1)))
	return result
