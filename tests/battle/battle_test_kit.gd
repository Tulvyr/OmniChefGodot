extends RefCounted
## Shared helpers for the battle tests: heroes with exact stats and gear, and small battles.
## Everything is built through from_dict and the battle's own actions, never by writing fields.

const SWORD: Dictionary = {"name": "Test Sword", "slot": "onehand", "weapon_type": "Longsword",
	"damage_min": 5, "damage_max": 5, "damage_type": "physical"}
const BOW: Dictionary = {"name": "Test Bow", "slot": "twohand", "weapon_type": "Longbow",
	"damage_min": 5, "damage_max": 5, "damage_type": "physical"}
const SHIELD: Dictionary = {"name": "Test Shield", "slot": "offhand", "is_shield": true}


## A hero with every primary at 3 and secondaries at 0 unless [param stats] says otherwise.
## Options: level, class_id, subclass, exotic, true_words (words or ids), weapon (an item dict), offhand,
## consumables, skills (dicts), hp.
static func hero(name: String, stats: Dictionary = {}, options: Dictionary = {}) -> CharacterState:
	var base: Dictionary = {}
	for stat: String in StatFormulas.primary_stats():
		base[stat] = 3
	for stat: String in StatFormulas.secondary_stats():
		base[stat] = 0
	for stat: Variant in stats:
		base[stat] = stats[stat]
	var equipped: Dictionary = {}
	var weapon: Dictionary = options.get("weapon", SWORD) as Dictionary
	if not weapon.is_empty():
		equipped[str(weapon["slot"])] = weapon
	if options.has("offhand"):
		equipped["offhand"] = options["offhand"]
	return CharacterState.from_dict({
		"character_id": name.to_lower(), "name": name, "level": int(options.get("level", 1)),
		"class_path": {"class": str(options.get("class_id", "")), "subclass": str(options.get("subclass", "")), "exotic": str(options.get("exotic", ""))},
		"true_words": (options.get("true_words", []) as Array).map(TrueWords.find_id), "base_stats": base, "hp": int(options.get("hp", 99999)),
		"mana": 99999, "equipped": equipped, "consumables": options.get("consumables", {}),
		"skills": options.get("skills", []),
	})


## A battle with [param party] and [param foes] given as [unit, "C6"] pairs. With [param rolls]
## the dice are scripted (each unit's tiebreak takes the first rolls); otherwise seed 7.
static func battle(party: Array, foes: Array, dice: Array = [], options: Dictionary = {}) -> PartyBattle:
	var map: HexMap = HexMap.new(HexGrid.party())
	var scripted: Array[float] = []
	for roll: Variant in dice:
		scripted.append(float(roll))
	var rng: GameRng = GameRng.scripted(scripted) if not scripted.is_empty() else GameRng.from_seed(7)
	var party_specs: Array = []
	for pair: Variant in party:
		party_specs.append({"unit": (pair as Array)[0], "cell": map.grid.cell_of(str((pair as Array)[1]))})
	var foe_specs: Array = []
	for pair: Variant in foes:
		foe_specs.append({"unit": (pair as Array)[0], "cell": map.grid.cell_of(str((pair as Array)[1]))})
	var merged: Dictionary = {"award_loot": false}
	merged.merge(options, true)
	return PartyBattle.create(map, party_specs, foe_specs, rng, merged)


## [param count] copies of [param value], for scripted dice.
static func rolls(value: float, count: int = 60) -> Array:
	var result: Array = []
	for _i: int in range(count):
		result.append(value)
	return result
