class_name WorldFog
extends RefCounted
## Fog of war for the player: what you can see now (around your towns, armies and parties) and
## what you have ever seen (explored hexes stay revealed, but you only see armies on hexes you can
## see now). Vision ranges are in data/world/world_travel.json.

var visible: PackedByteArray = PackedByteArray()
var explored: PackedByteArray = PackedByteArray()


static func create(map: WorldMap) -> WorldFog:
	var fog: WorldFog = WorldFog.new()
	fog.visible.resize(map.count())
	fog.explored.resize(map.count())
	return fog


## Work out what you see from [param eyes]: [[cell, radius], ...]. Standing on hills or mountains
## adds HIGH_GROUND_VISION. Everything seen becomes explored. Returns how many hexes were explored
## for the first time.
func update(map: WorldMap, eyes: Array) -> int:
	visible.fill(0)
	var high_ground: int = GameDataStore.shared().int_value(WorldTravel.TABLE, "HIGH_GROUND_VISION")
	var newly: int = 0
	for eye: Variant in eyes:
		var cell: Vector2i = (eye as Array)[0]
		var radius: int = int((eye as Array)[1])
		var center: int = map.index_of(cell)
		if map.relief[center] != WorldMap.RELIEF_FLAT:
			radius += high_ground
		for index: int in map.within(center, radius):
			visible[index] = 1
			if explored[index] == 0:
				explored[index] = 1
				newly += 1
	return newly


func is_visible(map: WorldMap, cell: Vector2i) -> bool:
	return map.in_bounds(cell) and visible[map.index_of(cell)] == 1


func is_explored(map: WorldMap, cell: Vector2i) -> bool:
	return map.in_bounds(cell) and explored[map.index_of(cell)] == 1


## How far each kind sees.
static func vision(kind: String) -> int:
	return int(GameDataStore.shared().dict_value(WorldTravel.TABLE, "VISION").get(kind, 1))
