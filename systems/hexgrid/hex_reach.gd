class_name HexReach
extends RefCounted
## Who a unit can attack from where it stands, and line of sight.
##
## - Melee reaches neighbouring tiles only (MELEE_RANGE in hex_rules.json).
## - Ranged reaches up to RANGED_RANGE tiles (4) and needs line of sight.
## - Line of sight: a straight line between the two tiles' centres. Blocking terrain on the way
##   blocks it; units don't. When the line runs exactly along the edge between two tiles, it is
##   clear if either side is clear.
## - Only enemies (units on another team) can be attacked.

const TABLE: String = "hexgrid/hex_rules"
const MELEE: String = "melee"
const RANGED: String = "ranged"


static func range_for(attack_kind: String) -> int:
	var key: String = "MELEE_RANGE" if attack_kind == MELEE else "RANGED_RANGE"
	return GameDataStore.shared().int_value(TABLE, key)


## True if nothing between [param from] and [param to] blocks sight (the two ends don't count).
static func has_line_of_sight(map: HexMap, from: Vector2i, to: Vector2i) -> bool:
	for nudge: int in [1, -1]:
		var clear: bool = true
		var cells: Array[Vector2i] = HexGrid.line(from, to, nudge)
		for i: int in range(1, cells.size() - 1):
			if map.blocks_sight(cells[i]):
				clear = false
				break
		if clear:
			return true
	return false


## Why [param attacker_id] can't make a [param attack_kind] attack on [param target_id] from
## where it stands, or "" if it can.
static func attack_problem(map: HexMap, attacker_id: String, target_id: String, attack_kind: String) -> String:
	if attack_kind != MELEE and attack_kind != RANGED:
		return "\"%s\" isn't an attack kind; use melee or ranged." % attack_kind
	for unit_id: String in [attacker_id, target_id]:
		if not map.has_occupant(unit_id):
			return "%s isn't on the map." % unit_id
	if attacker_id == target_id:
		return "%s can't attack itself." % attacker_id
	if not map.are_enemies(attacker_id, target_id):
		return "%s and %s are on the same side." % [attacker_id, target_id]
	var from: Vector2i = map.cell_of(attacker_id)
	var to: Vector2i = map.cell_of(target_id)
	var distance: int = HexGrid.distance(from, to)
	var reach: int = range_for(attack_kind)
	if distance > reach:
		if attack_kind == MELEE:
			return "%s is too far for a melee attack; melee only reaches the next tile." % target_id
		return "%s is %d tiles away; ranged attacks reach %d." % [target_id, distance, reach]
	if attack_kind == RANGED and not has_line_of_sight(map, from, to):
		return "%s can't see %s: something blocks the way." % [attacker_id, target_id]
	return ""


static func can_attack(map: HexMap, attacker_id: String, target_id: String, attack_kind: String) -> bool:
	return attack_problem(map, attacker_id, target_id, attack_kind).is_empty()


## Every enemy the unit can attack this way from where it stands, sorted by id.
static func targets(map: HexMap, attacker_id: String, attack_kind: String) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for other: String in map.occupant_ids():
		if other != attacker_id and can_attack(map, attacker_id, other, attack_kind):
			result.append(other)
	return result
