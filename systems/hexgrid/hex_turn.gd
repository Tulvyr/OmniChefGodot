class_name HexTurn
extends RefCounted
## One unit's turn on the grid: move first (possibly in several hops, up to its speed), then
## attack. Attacking ends the turn, so there's no moving after an attack.
##
## This only checks the grid rules and moves the unit on the [HexMap]; hit chances and damage
## are the battle's job (step 3), which reads the attack this returns.

var unit_id: String = ""
var speed: int = 1
var movement_left: int = 1
var has_moved: bool = false
var has_attacked: bool = false
var ended: bool = false


## Start [param unit_id]'s turn with [param unit_speed] movement points (default speed if -1).
static func begin(unit_id_: String, unit_speed: int = -1) -> HexTurn:
	var turn: HexTurn = HexTurn.new()
	turn.unit_id = unit_id_
	turn.speed = unit_speed if unit_speed >= 0 else HexMovement.default_speed()
	turn.movement_left = turn.speed
	return turn


func can_move() -> bool:
	return not ended and not has_attacked and movement_left > 0


func can_attack() -> bool:
	return not ended and not has_attacked


## Tiles the unit can still move to this turn, with their cost.
func reachable(map: HexMap) -> Dictionary:
	if not can_move():
		return {}
	return HexMovement.reachable(map, unit_id, movement_left, not has_moved)


## Why the unit can't walk to [param target] now, or "".
func move_problem(map: HexMap, target: Vector2i) -> String:
	if ended:
		return "%s's turn is over." % unit_id
	if has_attacked:
		return "%s has attacked, so it can't move any more this turn." % unit_id
	if movement_left <= 0:
		return "%s has no movement left this turn." % unit_id
	return HexMovement.move_problem(map, unit_id, target, movement_left, not has_moved)


## Walk to [param target] by the cheapest path. Entering an enemy's zone of control uses up the
## rest of the movement. The details hold "path" (labels), "cost" and "movement_left".
func move_to(map: HexMap, target: Vector2i) -> ActionResult:
	var problem: String = move_problem(map, target)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var cost: int = HexMovement.cost_to(map, unit_id, target, movement_left, not has_moved)
	var path: Array[Vector2i] = HexMovement.path_to(map, unit_id, target, movement_left, not has_moved)
	var moved: ActionResult = map.relocate(unit_id, target)
	if not moved.ok:
		return moved
	has_moved = true
	movement_left = maxi(0, movement_left - cost)
	if map.next_to_enemy(target, map.team_of(unit_id)):
		movement_left = 0
	var labels: PackedStringArray = PackedStringArray()
	for cell: Vector2i in path:
		labels.append(map.grid.label_of(cell))
	return ActionResult.success("%s moves to %s." % [unit_id, map.grid.label_of(target)],
		{"path": labels, "cost": cost, "movement_left": movement_left})


func move_to_label(map: HexMap, label: String) -> ActionResult:
	var cell: Vector2i = map.grid.cell_of(label)
	if cell == HexGrid.NO_CELL:
		return ActionResult.failure(map.grid.label_problem(label))
	return move_to(map, cell)


## Attack [param target_id] with a "melee" or "ranged" attack. Ends the turn. The details hold
## "attacker", "target" and "kind" for the battle to resolve.
func attack(map: HexMap, target_id: String, attack_kind: String) -> ActionResult:
	if ended:
		return ActionResult.failure("%s's turn is over." % unit_id)
	var problem: String = HexReach.attack_problem(map, unit_id, target_id, attack_kind)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	has_attacked = true
	ended = true
	movement_left = 0
	return ActionResult.success("%s attacks %s." % [unit_id, target_id],
		{"attacker": unit_id, "target": target_id, "kind": attack_kind})


## Stop without attacking (or after moving).
func end_turn() -> void:
	ended = true
	movement_left = 0
