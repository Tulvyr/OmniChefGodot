class_name HexMovement
extends RefCounted
## Where a unit can walk this turn, and the cheapest way there.
##
## Rules (data/hexgrid/hex_rules.json holds the numbers):
## - A unit moves through neighbouring tiles. Each step costs the tile's move cost (open 1,
##   rough 2); blocked tiles can't be entered.
## - It can walk through allies but not through enemies, and it can only stop on an empty tile.
## - Zone of control: entering a tile next to an enemy ends its movement. A unit that starts its
##   turn next to an enemy may still walk away.
## - ALWAYS_ONE_STEP: a unit that hasn't moved yet this turn can always take one step, even onto
##   ground that costs more than its speed, so a speed-1 unit can still cross rough ground.

const TABLE: String = "hexgrid/hex_rules"


static func default_speed() -> int:
	return GameDataStore.shared().int_value(TABLE, "DEFAULT_SPEED")


static func _always_one_step() -> bool:
	return bool(GameDataStore.shared().value(TABLE, "ALWAYS_ONE_STEP"))


## Cheapest cost and previous cell for every tile the unit can reach or pass through with
## [param budget] movement points. [param fresh] means it hasn't moved yet this turn.
## Returns {"cost": {cell: int}, "previous": {cell: Vector2i}}.
static func _search(map: HexMap, unit_id: String, budget: int, fresh: bool) -> Dictionary:
	var start: Vector2i = map.cell_of(unit_id)
	var team: String = map.team_of(unit_id)
	var cost: Dictionary = {start: 0}
	var previous: Dictionary = {}
	var done: Dictionary = {}
	var frontier: Array[Vector2i] = [start]
	var one_step: bool = fresh and _always_one_step()
	while not frontier.is_empty():
		var best_index: int = 0
		for i: int in range(1, frontier.size()):
			if int(cost[frontier[i]]) < int(cost[frontier[best_index]]):
				best_index = i
		var cell: Vector2i = frontier[best_index]
		frontier.remove_at(best_index)
		if done.has(cell):
			continue
		done[cell] = true
		if cell != start and map.next_to_enemy(cell, team):
			continue  # zone of control: movement ends here
		for next: Vector2i in map.grid.neighbors(cell):
			if done.has(next) or not map.is_passable(next):
				continue
			var other: String = map.occupant_at(next)
			if not other.is_empty() and map.team_of(other) != team:
				continue  # can't walk through enemies
			var new_cost: int = int(cost[cell]) + map.move_cost(next)
			if new_cost > budget:
				if one_step and cell == start and budget > 0:
					new_cost = budget
				else:
					continue
			if not cost.has(next) or new_cost < int(cost[next]):
				cost[next] = new_cost
				previous[next] = cell
				frontier.append(next)
	return {"cost": cost, "previous": previous}


## Every empty tile the unit can end its move on, with what it costs: {cell: movement points}.
## The unit's own tile isn't included.
static func reachable(map: HexMap, unit_id: String, budget: int = -1, fresh: bool = true) -> Dictionary:
	if not map.has_occupant(unit_id):
		return {}
	var points: int = budget if budget >= 0 else default_speed()
	var cost: Dictionary = _search(map, unit_id, points, fresh)["cost"] as Dictionary
	var result: Dictionary = {}
	for cell: Vector2i in cost:
		if not map.is_occupied(cell):
			result[cell] = cost[cell]
	return result


## The cheapest path to [param target] (start not included, target last), or [] when the unit
## can't end its move there.
static func path_to(map: HexMap, unit_id: String, target: Vector2i, budget: int = -1, fresh: bool = true) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not map.has_occupant(unit_id) or map.is_occupied(target):
		return result
	var points: int = budget if budget >= 0 else default_speed()
	var search: Dictionary = _search(map, unit_id, points, fresh)
	var cost: Dictionary = search["cost"] as Dictionary
	if not cost.has(target):
		return result
	var previous: Dictionary = search["previous"] as Dictionary
	var cell: Vector2i = target
	var start: Vector2i = map.cell_of(unit_id)
	while cell != start:
		result.push_front(cell)
		cell = previous[cell] as Vector2i
	return result


## What a path to [param target] costs, or -1 if it can't be reached.
static func cost_to(map: HexMap, unit_id: String, target: Vector2i, budget: int = -1, fresh: bool = true) -> int:
	return int(reachable(map, unit_id, budget, fresh).get(target, -1))


## Why the unit can't move to [param target], or "" if it can.
static func move_problem(map: HexMap, unit_id: String, target: Vector2i, budget: int = -1, fresh: bool = true) -> String:
	if not map.has_occupant(unit_id):
		return "%s isn't on the map." % unit_id
	if not map.grid.in_bounds(target):
		return "That tile is off the map."
	var label: String = map.grid.label_of(target)
	if target == map.cell_of(unit_id):
		return "%s is already on %s." % [unit_id, label]
	if not map.is_passable(target):
		return "%s is blocked." % label
	if map.is_occupied(target):
		return "%s is already taken by %s." % [label, map.occupant_at(target)]
	if not reachable(map, unit_id, budget, fresh).has(target):
		return "%s can't reach %s this turn." % [unit_id, label]
	return ""
