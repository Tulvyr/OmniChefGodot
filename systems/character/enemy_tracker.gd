class_name EnemyTracker
extends RefCounted
## Keeps the enemies of one encounter by id (E0001, E0002, ...) and in named groups.
## Ported from the Python enemies.py EnemyTracker.

var name: String = "Encounter"
## enemy_id -> EnemyState, in the order they were added.
var enemies: Dictionary = {}
## group name -> Array of enemy ids.
var groups: Dictionary = {}
var _next_id: int = 1


func _init(name_: String = "Encounter") -> void:
	name = name_ if not name_.is_empty() else "Encounter"


func _allocate_id() -> String:
	while true:
		var enemy_id: String = "E%04d" % _next_id
		_next_id += 1
		if not enemies.has(enemy_id):
			return enemy_id
	return ""


func _note_id(enemy_id: String) -> void:
	var digits: String = enemy_id.lstrip("Ee")
	if digits.is_valid_int():
		_next_id = maxi(_next_id, int(digits) + 1)


## Track an enemy (giving it an id if it has none or a taken one), optionally in a group.
func add_enemy(enemy: EnemyState, group: String = "") -> ActionResult:
	for existing: EnemyState in enemies.values():
		if existing == enemy:
			return ActionResult.failure("%s is already tracked." % enemy.name)
	if enemy.enemy_id.is_empty() or enemies.has(enemy.enemy_id):
		enemy.enemy_id = _allocate_id()
	else:
		_note_id(enemy.enemy_id)
	enemies[enemy.enemy_id] = enemy
	if not group.is_empty():
		if not groups.has(group):
			groups[group] = []
		var ids: Array = groups[group] as Array
		if not ids.has(enemy.enemy_id):
			ids.append(enemy.enemy_id)
	return ActionResult.success("", {"enemy_id": enemy.enemy_id})


## Track every enemy of [param group] under the group's name.
func add_group(group: EnemyGroup) -> void:
	for enemy: EnemyState in group.enemies:
		add_enemy(enemy, group.name if not group.name.is_empty() else "Enemies")


## An enemy by id, or by name when only one has it; null otherwise (see [method find_problem]).
func find(identifier: String) -> EnemyState:
	var key: String = identifier.strip_edges()
	if enemies.has(key):
		return enemies[key] as EnemyState
	var matches: Array[EnemyState] = []
	for enemy: EnemyState in enemies.values():
		if enemy.name.to_lower() == key.to_lower():
			matches.append(enemy)
	return matches[0] if matches.size() == 1 else null


## Why [method find] found nothing: "" when it did.
func find_problem(identifier: String) -> String:
	if find(identifier) != null:
		return ""
	var count: int = 0
	for enemy: EnemyState in enemies.values():
		if enemy.name.to_lower() == identifier.strip_edges().to_lower():
			count += 1
	if count > 1:
		return "More than one enemy is called %s; use its id instead." % identifier
	return "There's no enemy called %s." % identifier


func damage(identifier: String, amount: float, damage_type: String = "physical", mitigate: bool = true) -> ActionResult:
	var enemy: EnemyState = find(identifier)
	if enemy == null:
		return ActionResult.failure(find_problem(identifier))
	return ActionResult.success("", {"damage": enemy.take_damage(amount, damage_type, mitigate)})


func heal(identifier: String, amount: float) -> ActionResult:
	var enemy: EnemyState = find(identifier)
	if enemy == null:
		return ActionResult.failure(find_problem(identifier))
	return ActionResult.success("", {"healed": enemy.heal(amount)})


func alive() -> Array[EnemyState]:
	var result: Array[EnemyState] = []
	for enemy: EnemyState in enemies.values():
		if enemy.is_alive():
			result.append(enemy)
	return result


func dead() -> Array[EnemyState]:
	var result: Array[EnemyState] = []
	for enemy: EnemyState in enemies.values():
		if not enemy.is_alive():
			result.append(enemy)
	return result


## Stop tracking an enemy; returns it, or null if there's none.
func remove(identifier: String) -> EnemyState:
	var enemy: EnemyState = find(identifier)
	if enemy == null:
		return null
	enemies.erase(enemy.enemy_id)
	for group_name: String in groups:
		(groups[group_name] as Array).erase(enemy.enemy_id)
	return enemy


func remove_dead() -> Array[EnemyState]:
	var removed: Array[EnemyState] = dead()
	for enemy: EnemyState in removed:
		remove(enemy.enemy_id)
	return removed


func reset() -> void:
	for enemy: EnemyState in enemies.values():
		enemy.full_restore()


## The enemies of one group, or null if there's no such group.
func group(group_name: String) -> EnemyGroup:
	if not groups.has(group_name):
		return null
	var result: EnemyGroup = EnemyGroup.new(group_name)
	for enemy_id: Variant in groups[group_name]:
		if enemies.has(str(enemy_id)):
			result.enemies.append(enemies[str(enemy_id)] as EnemyState)
	return result


func summary(include_dead: bool = true) -> String:
	var lines: PackedStringArray = PackedStringArray(["=== %s ===" % name, "Enemies: %d/%d alive" % [alive().size(), enemies.size()]])
	for enemy: EnemyState in enemies.values():
		if include_dead or enemy.is_alive():
			lines.append(enemy.status_block(true))
	return "\n".join(lines)


func to_dict() -> Dictionary:
	var saved_groups: Dictionary = {}
	for group_name: String in groups:
		saved_groups[group_name] = (groups[group_name] as Array).duplicate()
	return {
		"name": name, "next_id": _next_id,
		"enemies": enemies.values().map(func(e: EnemyState) -> Dictionary: return e.to_dict()),
		"groups": saved_groups,
	}


## Rebuild a tracker from [method to_dict]; null with [param errors] filled when the save has
## duplicate ids, a broken enemy or a group naming an enemy that isn't there.
static func from_dict(data: Dictionary, errors: Array[String] = []) -> EnemyTracker:
	var tracker: EnemyTracker = EnemyTracker.new(str(data.get("name", "Encounter")))
	tracker._next_id = maxi(1, int(data.get("next_id", 1)))
	for raw: Variant in data.get("enemies", []):
		var enemy: EnemyState = EnemyState.from_dict(raw as Dictionary, errors)
		if enemy == null:
			return null
		if enemy.enemy_id.is_empty():
			enemy.enemy_id = tracker._allocate_id()
		elif tracker.enemies.has(enemy.enemy_id):
			errors.append("Two enemies share the id %s." % enemy.enemy_id)
			return null
		tracker.enemies[enemy.enemy_id] = enemy
		tracker._note_id(enemy.enemy_id)
	var saved_groups: Dictionary = data.get("groups", {}) as Dictionary
	for group_name: Variant in saved_groups:
		var ids: Array = []
		for enemy_id: Variant in saved_groups[group_name]:
			if not tracker.enemies.has(str(enemy_id)):
				errors.append("Group %s names an unknown enemy %s." % [group_name, enemy_id])
				return null
			ids.append(str(enemy_id))
		tracker.groups[str(group_name)] = ids
	return tracker
