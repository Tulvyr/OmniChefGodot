class_name WorldMap
extends RefCounted
## The world hex map: what every hex is (land or water, height, climate, biome, what grows there,
## rivers, resources) plus the towns and sites on it. [WorldGenerator] fills it in from a seed;
## the same seed and size always give the same map.
##
## Hexes are pointy-top in offset rows, the same layout as the battle grids ([HexGrid]): cells
## are Vector2i(column, row) from 0. Every per-hex value is kept in a packed array indexed by
## [method index_of] (row × width + column), which keeps a 25,000-hex map fast.

const TABLE: String = "world/world_map"

const WATER_NONE: int = 0
const WATER_OCEAN: int = 1
const WATER_LAKE: int = 2

const RELIEF_FLAT: int = 0
const RELIEF_HILLS: int = 1
const RELIEF_MOUNTAINS: int = 2

## Every biome, in a fixed order (the number stored per hex). The first 12 are the Python
## game's biomes; ocean and lake are for water hexes.
const BIOMES: Array[String] = ["forest", "plains", "hills", "mountains", "wetlands", "coast", "desert",
	"tundra", "volcanic", "leylands", "astral", "primeval", "ocean", "lake"]
const FEATURES: Array[String] = ["", "woods", "jungle", "pine", "marsh"]

var seed_value: int = 0
var size_name: String = ""
var width: int = 0
var height: int = 0

var plate: PackedInt32Array = PackedInt32Array()
var elevation: PackedFloat32Array = PackedFloat32Array()
var sea_level: float = 0.0
var water: PackedByteArray = PackedByteArray()
var relief: PackedByteArray = PackedByteArray()
var temperature: PackedFloat32Array = PackedFloat32Array()
var rainfall: PackedFloat32Array = PackedFloat32Array()
var biome: PackedByteArray = PackedByteArray()
var feature: PackedByteArray = PackedByteArray()
## For a river hex, the index of the hex it flows into (-1: no river). A river's last hex flows
## into the sea or a lake.
var river_to: PackedInt32Array = PackedInt32Array()
## How strongly plates push together at each hex (0 = not near a collision).
var collision: PackedFloat32Array = PackedFloat32Array()
## Tectonic plates: [{"drift": Vector2, "continental": bool, "size": hexes}].
var plates: Array[Dictionary] = []
## Resource nodes: hex index -> material id.
var resources: Dictionary = {}
## Towns: [{"id", "name", "cell", "faction", "home"}]; the home town is first.
var towns: Array[Dictionary] = []
## Other places: [{"id", "kind", "name", "cell"}] (hostile camps, ruins, dungeons, landmarks).
var sites: Array[Dictionary] = []

## Six neighbour indexes per hex (-1 off the map), in [constant HexGrid.AXIAL_DIRECTIONS] order.
var _neighbors: PackedInt32Array = PackedInt32Array()


static func create(width_: int, height_: int, seed_: int = 0, size_name_: String = "") -> WorldMap:
	var map: WorldMap = WorldMap.new()
	map.width = width_
	map.height = height_
	map.seed_value = seed_
	map.size_name = size_name_
	var count: int = width_ * height_
	map.plate.resize(count)
	map.elevation.resize(count)
	map.water.resize(count)
	map.relief.resize(count)
	map.temperature.resize(count)
	map.rainfall.resize(count)
	map.biome.resize(count)
	map.feature.resize(count)
	map.river_to.resize(count)
	map.river_to.fill(-1)
	map.collision.resize(count)
	map._neighbors.resize(count * 6)
	for index: int in count:
		var axial: Vector2i = HexGrid.to_axial(map.cell_of(index))
		for direction: int in 6:
			var next: Vector2i = HexGrid.from_axial(axial + HexGrid.AXIAL_DIRECTIONS[direction])
			map._neighbors[index * 6 + direction] = map.index_of(next) if map.in_bounds(next) else -1
	return map


## The width and height for a size name in world_map.json ("small" ... "huge"), or (0, 0).
static func size_of(name: String) -> Vector2i:
	var sizes: Dictionary = GameDataStore.shared().dict_value(TABLE, "SIZES")
	if not sizes.has(name):
		return Vector2i.ZERO
	var pair: Array = sizes[name] as Array
	return Vector2i(int(pair[0]), int(pair[1]))


# ----- cells -----


func count() -> int:
	return width * height


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func index_of(cell: Vector2i) -> int:
	return cell.y * width + cell.x


func cell_of(index: int) -> Vector2i:
	return Vector2i(index % width, index / width)


## Neighbour indexes of hex [param index] that are on the map.
func neighbors(index: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for direction: int in 6:
		var next: int = _neighbors[index * 6 + direction]
		if next >= 0:
			result.append(next)
	return result


## Hexes within [param radius] steps of [param index] (itself included).
func within(index: int, radius: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var center: Vector2i = cell_of(index)
	for row: int in range(maxi(0, center.y - radius), mini(height, center.y + radius + 1)):
		for column: int in range(maxi(0, center.x - radius - 1), mini(width, center.x + radius + 2)):
			var cell: Vector2i = Vector2i(column, row)
			if HexGrid.distance(cell, center) <= radius:
				result.append(index_of(cell))
	return result


# ----- what a hex is -----


func is_land(index: int) -> bool:
	return water[index] == WATER_NONE


func biome_name(index: int) -> String:
	return BIOMES[biome[index]]


func feature_name(index: int) -> String:
	return FEATURES[feature[index]]


func has_river(index: int) -> bool:
	return river_to[index] >= 0


## True if a river flows into [param index] or out of it.
func touches_river(index: int) -> bool:
	if has_river(index):
		return true
	for next: int in neighbors(index):
		if river_to[next] == index:
			return true
	return false


func next_to_ocean(index: int) -> bool:
	for next: int in neighbors(index):
		if water[next] == WATER_OCEAN:
			return true
	return false


func town_at(index: int) -> Dictionary:
	var cell: Vector2i = cell_of(index)
	for town: Dictionary in towns:
		if town["cell"] == cell:
			return town
	return {}


func site_at(index: int) -> Dictionary:
	var cell: Vector2i = cell_of(index)
	for site: Dictionary in sites:
		if site["cell"] == cell:
			return site
	return {}


func home_town() -> Dictionary:
	return towns[0] if not towns.is_empty() else {}


## A short description of a hex for the info panel, e.g. "Forest with woods, river (C12)".
func describe(index: int) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var text: String = biome_name(index).capitalize()
	if not feature_name(index).is_empty():
		text += " with %s" % feature_name(index)
	parts.append(text)
	if touches_river(index):
		parts.append("river")
	if resources.has(index):
		parts.append("resource: %s" % str(resources[index]).replace("_", " "))
	return ", ".join(parts)


## How much of the map is land, from 0 to 1.
func land_share() -> float:
	var land: int = 0
	for index: int in count():
		if water[index] == WATER_NONE:
			land += 1
	return float(land) / float(count())


func land_count() -> int:
	var land: int = 0
	for index: int in count():
		if water[index] == WATER_NONE:
			land += 1
	return land
