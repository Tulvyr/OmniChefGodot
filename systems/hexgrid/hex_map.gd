class_name HexMap
extends RefCounted
## One battle map: a [HexGrid] plus the terrain of each tile and who stands where.
##
## Terrain types come from data/hexgrid/hex_rules.json ("open", "rough", "blocking"). Tiles not
## set are the default terrain (open). Only one occupant fits on a tile: a troop, Champion,
## Adventurer, the player or an enemy, each known by an id and a team. Units on different
## teams are enemies.

const TABLE: String = "hexgrid/hex_rules"

var grid: HexGrid
## Cell -> terrain id, only for tiles that aren't the default.
var _terrain: Dictionary = {}
## Cell -> occupant id.
var _occupant_at: Dictionary = {}
## Occupant id -> {"cell": Vector2i, "team": String}.
var _occupants: Dictionary = {}


func _init(grid_: HexGrid = null) -> void:
	grid = grid_ if grid_ != null else HexGrid.party()


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func terrain_types() -> Dictionary:
	return _data().dict_value(TABLE, "TERRAIN")


static func default_terrain() -> String:
	return _data().string_value(TABLE, "DEFAULT_TERRAIN")


# ----- terrain -----


func set_terrain(cell: Vector2i, terrain_id: String) -> ActionResult:
	if not grid.in_bounds(cell):
		return ActionResult.failure("That tile is off the map.")
	if not terrain_types().has(terrain_id):
		return ActionResult.failure("\"%s\" isn't a terrain type." % terrain_id)
	if not (terrain_types()[terrain_id] as Dictionary).get("passable", true) and _occupant_at.has(cell):
		return ActionResult.failure("%s is occupied, so it can't become %s." % [grid.label_of(cell), terrain_id])
	if terrain_id == default_terrain():
		_terrain.erase(cell)
	else:
		_terrain[cell] = terrain_id
	return ActionResult.success()


## Set terrain by label, e.g. set_terrain_at("C4", "rough").
func set_terrain_at(label: String, terrain_id: String) -> ActionResult:
	var cell: Vector2i = grid.cell_of(label)
	if cell == HexGrid.NO_CELL:
		return ActionResult.failure(grid.label_problem(label))
	return set_terrain(cell, terrain_id)


func terrain_at(cell: Vector2i) -> String:
	return str(_terrain.get(cell, default_terrain()))


func _terrain_rule(cell: Vector2i) -> Dictionary:
	return terrain_types().get(terrain_at(cell), {}) as Dictionary


## Movement points it takes to step onto [param cell].
func move_cost(cell: Vector2i) -> int:
	return int(_terrain_rule(cell).get("move_cost", 1))


## True if units can stand on and walk through the tile (ignoring who is on it).
func is_passable(cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and bool(_terrain_rule(cell).get("passable", true))


func blocks_sight(cell: Vector2i) -> bool:
	return bool(_terrain_rule(cell).get("blocks_sight", false))


# ----- occupants -----


## Put a unit on the map. Refused if the tile is off the map, blocked or taken, or the id is
## already placed.
func place(occupant_id: String, team: String, cell: Vector2i) -> ActionResult:
	if occupant_id.is_empty():
		return ActionResult.failure("A unit needs an id.")
	if _occupants.has(occupant_id):
		return ActionResult.failure("%s is already on the map." % occupant_id)
	var problem: String = _entry_problem(cell)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	_occupants[occupant_id] = {"cell": cell, "team": team}
	_occupant_at[cell] = occupant_id
	return ActionResult.success()


func place_at(occupant_id: String, team: String, label: String) -> ActionResult:
	var cell: Vector2i = grid.cell_of(label)
	if cell == HexGrid.NO_CELL:
		return ActionResult.failure(grid.label_problem(label))
	return place(occupant_id, team, cell)


func _entry_problem(cell: Vector2i) -> String:
	if not grid.in_bounds(cell):
		return "That tile is off the map."
	if not is_passable(cell):
		return "%s is blocked." % grid.label_of(cell)
	if _occupant_at.has(cell):
		return "%s is already taken by %s." % [grid.label_of(cell), _occupant_at[cell]]
	return ""


## Take a unit off the map (for example when it dies or flees).
func remove(occupant_id: String) -> ActionResult:
	if not _occupants.has(occupant_id):
		return ActionResult.failure("%s isn't on the map." % occupant_id)
	_occupant_at.erase(cell_of(occupant_id))
	_occupants.erase(occupant_id)
	return ActionResult.success()


## Move a unit straight to an empty tile, with no movement rules (those are in
## [HexMovement] and [HexTurn]); for setting up maps and for the DM.
func relocate(occupant_id: String, cell: Vector2i) -> ActionResult:
	if not _occupants.has(occupant_id):
		return ActionResult.failure("%s isn't on the map." % occupant_id)
	if cell == cell_of(occupant_id):
		return ActionResult.success()
	var problem: String = _entry_problem(cell)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	_occupant_at.erase(cell_of(occupant_id))
	(_occupants[occupant_id] as Dictionary)["cell"] = cell
	_occupant_at[cell] = occupant_id
	return ActionResult.success()


func has_occupant(occupant_id: String) -> bool:
	return _occupants.has(occupant_id)


func is_occupied(cell: Vector2i) -> bool:
	return _occupant_at.has(cell)


## Who is on [param cell], or "".
func occupant_at(cell: Vector2i) -> String:
	return str(_occupant_at.get(cell, ""))


## Where a unit stands, or [constant HexGrid.NO_CELL].
func cell_of(occupant_id: String) -> Vector2i:
	if not _occupants.has(occupant_id):
		return HexGrid.NO_CELL
	return (_occupants[occupant_id] as Dictionary)["cell"] as Vector2i


func team_of(occupant_id: String) -> String:
	return str((_occupants.get(occupant_id, {}) as Dictionary).get("team", ""))


## Every unit on the map, sorted by id.
func occupant_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(_occupants.keys())
	ids.sort()
	return ids


func are_enemies(a_id: String, b_id: String) -> bool:
	return has_occupant(a_id) and has_occupant(b_id) and team_of(a_id) != team_of(b_id)


## True if an enemy of [param team] stands next to [param cell] (its zone of control).
func next_to_enemy(cell: Vector2i, team: String) -> bool:
	for next: Vector2i in grid.neighbors(cell):
		var other: String = occupant_at(next)
		if not other.is_empty() and team_of(other) != team:
			return true
	return false


# ----- saving -----


## Labels instead of cells, so the save is readable: {"columns", "rows", "terrain": {"C4":
## "rough"}, "occupants": {"hero": {"cell": "A1", "team": "party"}}}.
func to_dict() -> Dictionary:
	var terrain: Dictionary = {}
	for cell: Vector2i in _terrain:
		terrain[grid.label_of(cell)] = _terrain[cell]
	var units: Dictionary = {}
	for occupant_id: String in _occupants:
		units[occupant_id] = {"cell": grid.label_of(cell_of(occupant_id)), "team": team_of(occupant_id)}
	return {"columns": grid.columns, "rows": grid.rows, "terrain": terrain, "occupants": units}


## Rebuild a map from [method to_dict]; null with [param errors] filled if anything doesn't fit.
static func from_dict(data: Dictionary, errors: Array[String] = []) -> HexMap:
	var map: HexMap = HexMap.new(HexGrid.new(int(data.get("columns", 12)), int(data.get("rows", 12))))
	var terrain: Dictionary = data.get("terrain", {}) as Dictionary
	for label: Variant in terrain:
		var result: ActionResult = map.set_terrain_at(str(label), str(terrain[label]))
		if not result.ok:
			errors.append(result.message)
	var units: Dictionary = data.get("occupants", {}) as Dictionary
	for occupant_id: Variant in units:
		var entry: Dictionary = units[occupant_id] as Dictionary
		var result: ActionResult = map.place_at(str(occupant_id), str(entry.get("team", "")), str(entry.get("cell", "")))
		if not result.ok:
			errors.append(result.message)
	return null if not errors.is_empty() else map
