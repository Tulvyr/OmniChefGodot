class_name WorldTravel
extends RefCounted
## Moving on the world map, one day (End Turn) at a time. Numbers in data/world/world_travel.json.
##
## - Each day a party or army gets its movement points and spends them hex by hex. A hex costs
##   its terrain's cost: 1 for open ground; 2 for hills, woods, jungle, pine, marsh or wetlands
##   (the highest that applies, not added up). A hex it can't afford today it enters tomorrow; a
##   hex is always enterable with full points.
## - Mountains can be crossed: entering one takes the rest of the day plus 1 more day for a party
##   or 3 more for an army.
## - Water (sea and lakes) can't be crossed, except by an army whose regiments all fly. Flyers
##   pay 1 for every hex, mountains and water included.

const TABLE: String = "world/world_travel"
## [method cost] for a mountain hex (its real price is the rest of the day plus extra days).
const MOUNTAIN: int = 1000
const IMPASSABLE: int = -1


static func _data() -> GameDataStore:
	return GameDataStore.shared()


## What entering hex [param index] costs [param mover]: points, [constant MOUNTAIN] or
## [constant IMPASSABLE].
static func cost(map: WorldMap, mover: WorldMover, index: int) -> int:
	if mover.flies():
		return _data().int_value(TABLE, "FLYING_COST")
	if not map.is_land(index):
		return IMPASSABLE
	if map.relief[index] == WorldMap.RELIEF_MOUNTAINS:
		return MOUNTAIN
	var price: int = int(_data().dict_value(TABLE, "TERRAIN_COST").get("hills" if map.relief[index] == WorldMap.RELIEF_HILLS else "flat", 1))
	price = maxi(price, int(_data().dict_value(TABLE, "FEATURE_COST").get(map.feature_name(index), 0)))
	price = maxi(price, int(_data().dict_value(TABLE, "BIOME_COST").get(map.biome_name(index), 0)))
	return price


## Extra whole days a mountain costs [param mover] after the day it enters.
static func mountain_days(mover: WorldMover) -> int:
	return int(_data().dict_value(TABLE, "MOUNTAIN_EXTRA_DAYS").get(mover.kind, 1))


## The cheapest path from [param mover]'s hex to [param goal] (not including its own hex), or []
## if there is none. Hexes in [param blocked] (indexes) can't be walked through, but the goal may
## be one. A mountain counts as a whole day plus its extra days.
static func find_path(map: WorldMap, mover: WorldMover, goal: Vector2i, blocked: Dictionary = {}) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not map.in_bounds(goal) or goal == mover.cell:
		return result
	var start: int = map.index_of(mover.cell)
	var target: int = map.index_of(goal)
	if cost(map, mover, target) == IMPASSABLE:
		return result
	var points: int = mover.max_points()
	var mountain_price: float = float(points * (1 + mountain_days(mover)))
	var best: Dictionary = {start: 0.0}
	var came_from: Dictionary = {}
	var open: MinHeap = MinHeap.new()
	open.push(0.0, start)
	while not open.is_empty():
		var current: int = open.pop()
		if current == target:
			break
		for next: int in map.neighbors(current):
			if blocked.has(next) and next != target:
				continue
			var step: int = cost(map, mover, next)
			if step == IMPASSABLE:
				continue
			var price: float = mountain_price if step == MOUNTAIN else float(step)
			var total: float = float(best[current]) + price
			if not best.has(next) or total < float(best[next]):
				best[next] = total
				came_from[next] = current
				open.push(total + HexGrid.distance(map.cell_of(next), goal), next)
	if not came_from.has(target):
		return result
	var walk: int = target
	while walk != start:
		result.push_front(map.cell_of(walk))
		walk = int(came_from[walk])
	return result


## A new day: full movement points, or one more day spent crossing a mountain.
static func start_day(mover: WorldMover) -> void:
	if mover.resting_days > 0:
		mover.resting_days -= 1
		mover.movement_left = 0
	else:
		mover.movement_left = mover.max_points()


## Try to take the next hex of [param mover]'s path. Returns "moved", "tired" (no points left for
## it today), "blocked" (it can't go there; the path is dropped) or "done" (no path).
static func step(map: WorldMap, mover: WorldMover, blocked: Dictionary = {}) -> String:
	if mover.path.is_empty():
		return "done"
	var next: Vector2i = mover.path[0]
	var index: int = map.index_of(next)
	var price: int = cost(map, mover, index)
	if price == IMPASSABLE or blocked.has(index) or HexGrid.distance(next, mover.cell) != 1:
		mover.path.clear()
		return "blocked"
	if mover.movement_left <= 0:
		return "tired"
	if price == MOUNTAIN:
		_enter(mover)
		mover.movement_left = 0
		mover.resting_days = mountain_days(mover)
		return "moved"
	if mover.movement_left < price and mover.movement_left < mover.max_points():
		return "tired"
	_enter(mover)
	mover.movement_left = maxi(0, mover.movement_left - price)
	return "moved"


static func _enter(mover: WorldMover) -> void:
	mover.previous_cell = mover.cell
	mover.cell = mover.path.pop_front()


## How many days [param mover] needs to walk [param path] from where it is now, counting today
## (1 = it arrives today).
static func days_needed(map: WorldMap, mover: WorldMover, path: Array[Vector2i]) -> int:
	var ghost: WorldMover = WorldMover.new()
	ghost.kind = mover.kind
	ghost.army = mover.army
	ghost.cell = mover.cell
	ghost.path = path.duplicate()
	ghost.movement_left = mover.movement_left
	ghost.resting_days = mover.resting_days
	var days: int = 1
	for _guard: int in 10000:
		var result: String = step(map, ghost)
		if result == "done" or result == "blocked":
			break
		if result == "tired":
			start_day(ghost)
			days += 1
	return days
