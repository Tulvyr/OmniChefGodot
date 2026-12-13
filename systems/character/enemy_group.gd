class_name EnemyGroup
extends RefCounted
## A named set of enemies, such as "Goblins". Ported from the Python enemies.py EnemyGroup.

var name: String = "Enemies"
var enemies: Array[EnemyState] = []


func _init(name_: String = "Enemies") -> void:
	name = name_


func alive() -> Array[EnemyState]:
	return enemies.filter(func(e: EnemyState) -> bool: return e.is_alive())


func dead() -> Array[EnemyState]:
	return enemies.filter(func(e: EnemyState) -> bool: return not e.is_alive())


func total_hp() -> int:
	var total: int = 0
	for e: EnemyState in enemies:
		total += e.hp
	return total


func total_max_hp() -> int:
	var total: int = 0
	for e: EnemyState in enemies:
		total += e.max_hp()
	return total


func reset() -> void:
	for e: EnemyState in enemies:
		e.full_restore()


func summary() -> String:
	var lines: PackedStringArray = PackedStringArray(["[%s] %d/%d alive" % [name, alive().size(), enemies.size()]])
	for e: EnemyState in enemies:
		lines.append(e.status_block(true))
	return "\n".join(lines)


func to_dict() -> Dictionary:
	return {"name": name, "enemies": enemies.map(func(e: EnemyState) -> Dictionary: return e.to_dict())}


static func from_dict(data: Dictionary) -> EnemyGroup:
	var group: EnemyGroup = EnemyGroup.new(str(data.get("name", "Enemies")))
	for raw: Variant in data.get("enemies", []):
		var e: EnemyState = EnemyState.from_dict(raw as Dictionary)
		if e != null:
			group.enemies.append(e)
	return group
