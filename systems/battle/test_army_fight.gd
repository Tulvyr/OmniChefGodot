class_name TestArmyFight
extends RefCounted
## The step 4 test army battle on the 26×26 grid: your commander and 6 troops against a goblin
## warband (data/battle/test_army_fight.json). Also builds the field for any two armies, which is
## how an auto-resolved battle runs: [method auto_resolve].

const TABLE: String = "battle/test_army_fight"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _span(key: String) -> Vector2i:
	var pair: Array = _data().array_value(TABLE, key)
	return Vector2i(int(pair[0]), int(pair[1]))


## Build the test battle for [param seed_value]. Options go to [method ArmyBattle.create] ("ai_a"
## lets the AI play your army too). Returns null and fills [param errors] if the data is wrong.
static func build(seed_value: int, options: Dictionary = {}, errors: Array[String] = []) -> ArmyBattle:
	var rng: GameRng = GameRng.from_seed(seed_value)
	var player: ArmyState = make_army("player_army", _data().dict_value(TABLE, "PLAYER_ARMY"), rng, errors)
	var goblins: ArmyState = make_army("goblin_warband", _data().dict_value(TABLE, "ENEMY_ARMY"), rng, errors)
	if player == null or goblins == null:
		return null
	return start(player, goblins, rng, options, errors)


## Put two armies on a fresh 26×26 field (side A at the bottom, side B at the top, seeded terrain
## between them) and start the battle.
static func start(army_a: ArmyState, army_b: ArmyState, rng: GameRng, options: Dictionary = {},
		errors: Array[String] = []) -> ArmyBattle:
	var map: HexMap = HexMap.new(HexGrid.army())
	var cells_a: Array = deploy(map, army_a, _span("PLAYER_ROWS"), false, rng)
	var cells_b: Array = deploy(map, army_b, _span("ENEMY_ROWS"), true, rng)
	var starts: Array[Vector2i] = []
	for cell: Variant in cells_a + cells_b:
		starts.append(cell as Vector2i)
	TestFight.scatter_terrain(map, rng, starts, TABLE)
	return ArmyBattle.create(map, army_a, cells_a, army_b, cells_b, GameRng.from_seed(rng.roll_int(0, 0x7FFFFFFF)), options, errors)


## Fight [param army_a] against [param army_b] with the AI on both sides and no one watching.
## Returns the finished battle (its [method ArmyBattle.result] says what happened), or null.
static func auto_resolve(army_a: ArmyState, army_b: ArmyState, seed_value: int, errors: Array[String] = []) -> ArmyBattle:
	var battle: ArmyBattle = start(army_a, army_b, GameRng.from_seed(seed_value), {"ai_a": true, "ai_b": true}, errors)
	if battle != null:
		ArmyAI.run(battle)
	return battle


## Tiles for [param army] on [param rows] (1-based): melee regiments in the front row (the one
## nearest the middle), ranged ones behind, heroes behind those, centred and DEPLOY_SPACING apart
## with a seeded nudge. Heroes come first in the returned list, then regiments, as
## [method ArmyBattle.create] wants.
static func deploy(map: HexMap, army: ArmyState, rows: Vector2i, top: bool, rng: GameRng) -> Array:
	var front: int = rows.y - 1 if top else rows.x - 1
	var step: int = -1 if top else 1
	var melee: Array = []
	var ranged: Array = []
	for troop: TroopState in army.troops:
		(ranged if TroopCatalog.reach(troop.troop_id) > 1 else melee).append(troop)
	var lines: Array = [melee, ranged, army.heroes]
	var placed: Dictionary = {}
	var spacing: int = maxi(1, _data().int_value(TABLE, "DEPLOY_SPACING"))
	var row_count: int = rows.y - rows.x + 1
	for line_index: int in range(lines.size()):
		var members: Array = lines[line_index] as Array
		var row: int = clampi(front + step * mini(line_index, row_count - 1), rows.x - 1, rows.y - 1)
		var width: int = (members.size() - 1) * spacing
		var first: int = clampi(map.grid.columns / 2 - width / 2 + rng.roll_int(-1, 1), 0, maxi(0, map.grid.columns - 1 - width))
		for i: int in range(members.size()):
			var col: int = first + i * spacing
			var cell: Vector2i = Vector2i(clampi(col, 0, map.grid.columns - 1), row)
			while placed.values().has(cell):
				cell.x = (cell.x + 1) % map.grid.columns
			placed[members[i]] = cell
	var cells: Array = []
	for hero: CharacterState in army.heroes:
		cells.append(placed[hero])
	for troop: TroopState in army.troops:
		cells.append(placed[troop])
	return cells


## An army from a PLAYER_ARMY or ENEMY_ARMY entry: its heroes (built like the party heroes) and
## regiments.
static func make_army(army_id: String, spec: Dictionary, rng: GameRng, errors: Array[String] = []) -> ArmyState:
	var army: ArmyState = ArmyState.create(army_id, str(spec.get("name", "Army")))
	for entry: Variant in spec.get("heroes", []) as Array:
		var hero_spec: Dictionary = entry as Dictionary
		var hero: CharacterState = TestFight.make_hero(hero_spec, rng, errors)
		if hero == null:
			return null
		var joined: ActionResult = army.add_hero(hero, str(hero_spec.get("kind", ArmyState.KIND_CHAMPION)), str(hero_spec.get("building", "")))
		if not joined.ok:
			errors.append(joined.message)
			return null
	for entry: Variant in spec.get("troops", []) as Array:
		var troop_spec: Dictionary = entry as Dictionary
		var troop: TroopState = TroopState.create(str(troop_spec.get("troop", "")), str(troop_spec.get("quality", "Common")),
			str(troop_spec.get("name", "")), float(troop_spec.get("soldiers_percent", 100.0)), errors)
		if troop == null:
			return null
		var added: ActionResult = army.add_troop(troop)
		if not added.ok:
			errors.append(added.message)
			return null
	return army
