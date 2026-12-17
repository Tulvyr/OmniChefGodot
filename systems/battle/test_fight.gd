class_name TestFight
extends RefCounted
## The step 3 test fight on the 12×12 party grid: your character and 2 companions against 3-5
## goblins. The party starts on rows 11-12, the goblins on rows 1-2, and rough and blocking
## tiles are scattered in between. Everything comes from data/battle/test_fight.json and the
## seed, so the same seed always gives the same fight.

const TABLE: String = "battle/test_fight"
## The level 50 trial of the four Fighter Paths.
const FIGHTER_TRIAL: String = "battle/test_fight_fighters"

## The fight the battle screen opens with (the menu sets it).
static var chosen: String = TABLE


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _span(key: String, table: String = TABLE) -> Vector2i:
	var pair: Array = _data().array_value(table, key)
	return Vector2i(int(pair[0]), int(pair[1]))


## Build the whole fight for [param seed_value]. Returns null and fills [param errors] if the
## data is wrong. Options are passed to [method PartyBattle.create] ("ai_party" for tests).
## [param table] names another fight with the same layout, such as [constant FIGHTER_TRIAL].
static func build(seed_value: int, options: Dictionary = {}, errors: Array[String] = [], table: String = TABLE) -> PartyBattle:
	var rng: GameRng = GameRng.from_seed(seed_value)
	var map: HexMap = HexMap.new(HexGrid.party())
	var party_cells: Array[Vector2i] = _start_cells(map, _span("PARTY_ROWS", table), _data().array_value(table, "PARTY").size(), rng)
	var enemy_count: int = rng.roll_int(_span("ENEMY_COUNT", table).x, _span("ENEMY_COUNT", table).y)
	var enemy_cells: Array[Vector2i] = _start_cells(map, _span("ENEMY_ROWS", table), enemy_count, rng)
	var starts: Array[Vector2i] = party_cells.duplicate()
	starts.append_array(enemy_cells)
	scatter_terrain(map, rng, starts, table)
	var party: Array = []
	var index: int = 0
	for entry: Variant in _data().array_value(table, "PARTY"):
		var spec: Dictionary = {"level": _data().int_value(table, "PARTY_LEVEL"), "gear_quality": _data().string_value(table, "GEAR_QUALITY")}
		spec.merge(entry as Dictionary, true)
		var hero: CharacterState = make_hero(spec, rng, errors)
		if hero == null:
			return null
		party.append({"unit": hero, "cell": party_cells[index]})
		index += 1
	var foes: Array = []
	var roster: Array = rng.shuffled(_data().array_value(table, "ENEMIES"))
	for i: int in range(enemy_count):
		var goblin: EnemyState = make_goblin(roster[i % roster.size()] as Dictionary, rng, i + 1, errors, _data().int_value(table, "PARTY_LEVEL"))
		if goblin == null:
			return null
		foes.append({"unit": goblin, "cell": enemy_cells[i]})
	var battle: PartyBattle = PartyBattle.create(map, party, foes, GameRng.from_seed(rng.roll_int(0, 0x7FFFFFFF)), options, errors)
	if battle != null and _data().table(table).has("START_SURGE"):
		for fighter: BattleUnit in battle.units:
			battle.gain_surge(fighter, _data().float_value(table, "START_SURGE"))
	return battle


## [param count] different tiles on the rows [param rows] (1-based, inclusive), seeded.
static func _start_cells(map: HexMap, rows: Vector2i, count: int, rng: GameRng) -> Array[Vector2i]:
	var options: Array = []
	for row: int in range(rows.x - 1, rows.y):
		for col: int in range(map.grid.columns):
			options.append(Vector2i(col, row))
	var picked: Array = rng.shuffled(options)
	var result: Array[Vector2i] = []
	for i: int in range(mini(count, picked.size())):
		result.append(picked[i] as Vector2i)
	return result


## Scatter ROUGH_TILES and BLOCKING_TILES on TERRAIN_ROWS (read from [param table]), then check
## every start tile can reach every other over passable ground; if not, try again (and give up to
## open ground after 50 tries).
static func scatter_terrain(map: HexMap, rng: GameRng, starts: Array[Vector2i], table: String = TABLE) -> void:
	var rows: Vector2i = _span("TERRAIN_ROWS", table)
	var cells: Array = []
	for row: int in range(rows.x - 1, rows.y):
		for col: int in range(map.grid.columns):
			cells.append(Vector2i(col, row))
	for _attempt: int in range(50):
		for cell: Variant in cells:
			map.set_terrain(cell as Vector2i, HexMap.default_terrain())
		var shuffled: Array = rng.shuffled(cells)
		var rough: int = rng.roll_int(_span("ROUGH_TILES", table).x, _span("ROUGH_TILES", table).y)
		var blocking: int = rng.roll_int(_span("BLOCKING_TILES", table).x, _span("BLOCKING_TILES", table).y)
		for i: int in range(mini(shuffled.size(), rough + blocking)):
			map.set_terrain(shuffled[i] as Vector2i, "blocking" if i < blocking else "rough")
		if all_connected(map, starts):
			return
	for cell: Variant in cells:
		map.set_terrain(cell as Vector2i, HexMap.default_terrain())


## True if every tile in [param cells] can be walked to from the first over passable ground
## (units are ignored).
static func all_connected(map: HexMap, cells: Array[Vector2i]) -> bool:
	if cells.is_empty():
		return true
	var seen: Dictionary = {cells[0]: true}
	var frontier: Array[Vector2i] = [cells[0]]
	while not frontier.is_empty():
		var cell: Vector2i = frontier.pop_back()
		for next: Vector2i in map.grid.neighbors(cell):
			if not seen.has(next) and map.is_passable(next):
				seen[next] = true
				frontier.append(next)
	for cell: Vector2i in cells:
		if not seen.has(cell):
			return false
	return true


## A party member from one PARTY entry: rolled stats, class (if it names one), one combat skill (its stat gets the
## free points from levelling to PARTY_LEVEL), weapon (and shield), a chest piece, some potions and
## True Words.
## The entry may set its own "level" and "gear_quality", and "stats" to add to the rolled ones
## (such as Leadership for a commander), a "path" (tier -> choice, once the level allows it) and
## "bag_weapons" to switch to. "points_in" spreads the free points over several stats.
static func make_hero(spec: Dictionary, rng: GameRng, errors: Array[String] = []) -> CharacterState:
	var hero: CharacterState = CharacterState.new(str(spec.get("name", "Hero")))
	hero.character_id = str(spec.get("name", "Hero")).to_lower().replace(" ", "_")
	hero.roll_primary_stats(rng)
	var extra: Dictionary = spec.get("stats", {}) as Dictionary
	for stat: Variant in extra:
		hero.base_stats[str(stat)] = int(hero.base_stats.get(str(stat), 0)) + int(extra[stat])
	if spec.has("class"):
		var class_result: ActionResult = hero.grant_class(str(spec["class"]))
		if not class_result.ok:
			errors.append(class_result.message)
			return null
	var skill: Array = spec.get("skill", []) as Array
	if skill.size() >= 2:
		var learned: ActionResult = hero.gain_skill(str(skill[0]), str(skill[1]))
		if not learned.ok:
			errors.append(learned.message)
			return null
	var level: int = int(spec.get("level", _data().int_value(TABLE, "PARTY_LEVEL")))
	if level > 1:
		hero.level_up(level - 1)
	var path: Dictionary = spec.get("path", {}) as Dictionary
	for tier: Variant in path:
		var chosen: ActionResult = hero.choose_path(str(tier), str(path[tier]))
		if not chosen.ok:
			errors.append(chosen.message)
			return null
	if skill.size() >= 2 and hero.free_points > 0:
		var into: Array = spec.get("points_in", [skill[1]]) as Array
		var shares: Dictionary = {}
		for i: int in range(hero.free_points):
			var stat: String = str(into[i % into.size()])
			shares[stat] = int(shares.get(stat, 0)) + 1
		hero.spend_free_points(shares)
	var quality: String = str(spec.get("gear_quality", _data().string_value(TABLE, "GEAR_QUALITY")))
	var weapon_spec: Dictionary = spec.get("weapon", {}) as Dictionary
	var twohand: bool = str(weapon_spec.get("slot", "onehand")) == "twohand"
	var damage: Vector2i = ItemGenerator.weapon_damage(level, quality, twohand)
	var gear: Array[Dictionary] = [{
		"name": weapon_spec.get("name", "Weapon"), "slot": weapon_spec.get("slot", "onehand"),
		"weapon_type": weapon_spec.get("weapon_type", ""), "damage_type": weapon_spec.get("damage_type", "physical"),
		"damage_min": damage.x, "damage_max": damage.y, "quality": quality, "item_level": level,
	}]
	var armor_type: String = str(spec.get("armor_type", "leather"))
	gear.append({"name": "%s Jerkin" % armor_type.capitalize(), "slot": "chest", "armor_type": armor_type,
		"armor": ItemGenerator.armor_rating(level, quality, armor_type, rng, false, "chest"), "quality": quality, "item_level": level})
	if bool(spec.get("shield", false)):
		gear.append({"name": "Round Shield", "slot": "offhand", "is_shield": true, "armor_type": armor_type,
			"armor": ItemGenerator.armor_rating(level, quality, armor_type, rng, true, "offhand"), "quality": quality, "item_level": level})
	for fields: Dictionary in gear:
		var item: ItemState = ItemState.create(fields, errors)
		if item == null:
			return null
		hero.add_item(item)
		var worn: ActionResult = hero.equip(item.name)
		if not worn.ok:
			errors.append(worn.message)
			return null
	for extra_weapon: Variant in spec.get("bag_weapons", []):
		var weapon: Dictionary = (extra_weapon as Dictionary).duplicate()
		var span: Vector2i = ItemGenerator.weapon_damage(level, quality, str(weapon["slot"]) == "twohand")
		weapon.merge({"damage_min": span.x, "damage_max": span.y, "quality": quality, "item_level": level})
		var spare: ItemState = ItemState.create(weapon, errors)
		if spare == null:
			return null
		hero.add_item(spare)
	var stock: Dictionary = spec.get("consumables", {}) as Dictionary
	for consumable_id: Variant in stock:
		hero.add_consumable(str(consumable_id), int(stock[consumable_id]))
	for word: Variant in spec.get("true_words", []):
		var taught: ActionResult = hero.learn_true_word(str(word))
		if not taught.ok:
			errors.append(taught.message)
			return null
	hero.full_heal()
	return hero


## A goblin from one ENEMIES entry, at [param level] (the test fight's if left out). "ranged_weapon" swaps its weapon for a bow
## or crossbow of the same quality.
static func make_goblin(spec: Dictionary, rng: GameRng, number: int, errors: Array[String] = [], level: int = 0) -> EnemyState:
	if level <= 0:
		level = _data().int_value(TABLE, "PARTY_LEVEL")
	var goblin: EnemyState = EnemyGenerator.generate_enemy(str(spec.get("type", "Soldier")), level,
		str(spec.get("rank", "Standard")), rng, {"name": str(spec.get("name", "Goblin"))}, errors)
	if goblin == null:
		return null
	goblin.enemy_id = "goblin_%d" % number
	var ranged: String = str(spec.get("ranged_weapon", ""))
	if not ranged.is_empty():
		var damage: Vector2i = ItemGenerator.weapon_damage(level, goblin.equipment_quality, true)
		var bow: ItemState = ItemState.create({"name": "Goblin " + ranged, "slot": "twohand", "weapon_type": ranged,
			"damage_type": "physical", "damage_min": damage.x, "damage_max": damage.y,
			"quality": goblin.equipment_quality, "item_level": level}, errors)
		if bow == null:
			return null
		goblin.equipment.erase("onehand")
		goblin.equipment.erase("offhand")
		goblin.equipment["twohand"] = bow
	goblin.full_restore()
	return goblin
