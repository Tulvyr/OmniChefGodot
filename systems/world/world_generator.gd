class_name WorldGenerator
extends RefCounted
## Builds a [WorldMap] from a seed, the way Civilization-style games do: tectonic plates, height,
## hills and mountains, temperature, wind and rain, biomes, rivers and lakes, what grows there,
## resources, then towns and other places. docs/WORLD_GENERATION.md explains each stage in plain
## words; every number is in data/world/world_map.json.
##
## Each stage is its own function that reads what the earlier stages left on the map, so tests
## can check one stage at a time. [method generate] runs them all. Each stage gets its own random
## stream made from the seed and the stage's name, so changing one stage never reshuffles the
## others.

const TABLE: String = "world/world_map"
const NAMES: String = "world/world_generation"
const MATERIALS: String = "town/materials"
const STAGES: Array[String] = ["plates", "elevation", "relief", "temperature", "rainfall", "biomes", "rivers",
	"features", "resources", "towns"]


## The whole world for [param seed_value] at [param size_name] ("small" ... "huge"; empty for
## the default). Returns null, with a message in [param errors], for an unknown size.
## [param timings] (optional) gets how long each stage took, in milliseconds.
static func generate(seed_value: int, size_name: String = "", errors: Array = [], timings: Dictionary = {}) -> WorldMap:
	var size_key: String = size_name if not size_name.is_empty() else _data().string_value(TABLE, "DEFAULT_SIZE")
	var size: Vector2i = WorldMap.size_of(size_key)
	if size == Vector2i.ZERO:
		errors.append("\"%s\" isn't a map size; use %s." % [size_name, ", ".join(_data().dict_value(TABLE, "SIZES").keys())])
		return null
	var started: int = Time.get_ticks_msec()
	var map: WorldMap = WorldMap.create(size.x, size.y, seed_value, size_key)
	timings["setup"] = Time.get_ticks_msec() - started
	for stage: String in STAGES:
		started = Time.get_ticks_msec()
		var rng: GameRng = stage_rng(seed_value, stage)
		match stage:
			"plates": make_plates(map, rng)
			"elevation": raise_land(map, rng)
			"relief": shape_relief(map)
			"temperature": set_temperature(map, rng)
			"rainfall": bring_rain(map, rng)
			"biomes": assign_biomes(map, rng)
			"rivers": run_rivers(map, rng)
			"features": grow_features(map, rng)
			"resources": place_resources(map, rng)
			"towns": place_towns(map, rng)
		timings[stage] = Time.get_ticks_msec() - started
	return map


## The random stream for one stage of one world.
static func stage_rng(seed_value: int, stage: String) -> GameRng:
	return GameRng.from_key("world:%d:%s" % [seed_value, stage])


# ----- 1. plates -----


## Split the map into tectonic plates: seed points, each hex joins the nearest one (with a
## wobble so borders aren't straight). Each plate drifts one way; enough plates are made
## continental to cover the land share, the rest are oceanic.
static func make_plates(map: WorldMap, rng: GameRng) -> void:
	var plate_count: int = maxi(_data().int_value(TABLE, "MIN_PLATES"),
		roundi(_data().float_value(TABLE, "PLATES_PER_1000_HEXES") * map.count() / 1000.0))
	var wobble: float = _data().float_value(TABLE, "PLATE_BORDER_WOBBLE")
	var noise: FastNoiseLite = _noise(rng, 0.06)
	var seeds: Array[Vector2i] = []
	var drifts: Array[Vector2] = []
	var offsets: Array[Vector2] = []
	for p: int in plate_count:
		seeds.append(HexGrid.to_axial(Vector2i(rng.roll_int(0, map.width - 1), rng.roll_int(0, map.height - 1))))
		drifts.append(Vector2.RIGHT.rotated(rng.roll_float(0.0, TAU)))
		offsets.append(Vector2(rng.roll_float(0.0, 5000.0), rng.roll_float(0.0, 5000.0)))
	var sizes: PackedInt32Array = PackedInt32Array()
	sizes.resize(plate_count)
	for index: int in map.count():
		var cell: Vector2i = map.cell_of(index)
		var axial: Vector2i = HexGrid.to_axial(cell)
		var best: int = 0
		var best_distance: float = INF
		for p: int in plate_count:
			var d: Vector2i = axial - seeds[p]
			var steps: float = (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2.0
			steps += wobble * noise.get_noise_2d(cell.x + offsets[p].x, cell.y + offsets[p].y)
			if steps < best_distance:
				best_distance = steps
				best = p
		map.plate[index] = best
		sizes[best] += 1
	# Continental plates, picked in a seeded order, until they cover the land share.
	var order: Array = rng.shuffled(range(plate_count))
	var target: float = _data().float_value(TABLE, "LAND_PERCENT") / 100.0 * map.count()
	var covered: int = 0
	map.plates.clear()
	for p: int in plate_count:
		map.plates.append({"drift": drifts[p], "continental": false, "size": sizes[p]})
	for p: Variant in order:
		if covered >= target:
			break
		if sizes[int(p)] == 0:
			continue
		map.plates[int(p)]["continental"] = true
		covered += sizes[int(p)]


# ----- 2. elevation -----


## Height for every hex: continental plates high and oceanic low, plus noise; raised where
## plates collide (mountain ranges, coastal ranges, island arcs) and lowered where they pull
## apart; kept low near the map's edges. Then the sea level is set so the land share matches,
## and small enclosed seas become lakes.
static func raise_land(map: WorldMap, rng: GameRng) -> void:
	var data: GameDataStore = _data()
	var continental: float = data.float_value(TABLE, "CONTINENTAL_HEIGHT")
	var oceanic: float = data.float_value(TABLE, "OCEANIC_HEIGHT")
	var strength: float = data.float_value(TABLE, "NOISE_STRENGTH")
	var noise: FastNoiseLite = _noise(rng, data.float_value(TABLE, "NOISE_FREQUENCY"))
	noise.fractal_octaves = 5
	for index: int in map.count():
		var cell: Vector2i = map.cell_of(index)
		var base: float = continental if bool(map.plates[map.plate[index]]["continental"]) else oceanic
		map.elevation[index] = base + strength * noise.get_noise_2d(cell.x, cell.y * 0.866)
	# Plate boundaries.
	var collide: float = data.float_value(TABLE, "COLLISION_UPLIFT")
	var arc: float = data.float_value(TABLE, "ISLAND_ARC_UPLIFT")
	var rift: float = data.float_value(TABLE, "RIFT_DROP")
	var reach: int = data.int_value(TABLE, "UPLIFT_REACH")
	var uplift: PackedFloat32Array = PackedFloat32Array()
	uplift.resize(map.count())
	var sink: PackedFloat32Array = PackedFloat32Array()
	sink.resize(map.count())
	for index: int in map.count():
		var own: Dictionary = map.plates[map.plate[index]]
		var here: Vector2 = HexGrid.cell_center(map.cell_of(index), 1.0)
		var push: float = 0.0
		var pull: float = 0.0
		var against_land: bool = false
		for next: int in map.neighbors(index):
			if map.plate[next] == map.plate[index]:
				continue
			var other: Dictionary = map.plates[map.plate[next]]
			var toward: Vector2 = (HexGrid.cell_center(map.cell_of(next), 1.0) - here).normalized()
			var closing: float = ((own["drift"] as Vector2) - (other["drift"] as Vector2)).dot(toward)
			if closing > push:
				push = closing
				against_land = bool(other["continental"])
			pull = minf(pull, closing)
		if push > 0.0:
			var amount: float = 0.0
			if bool(own["continental"]):
				amount = collide * push * (1.0 if against_land else 0.75)
			elif not against_land:
				amount = arc * push
			if amount > 0.0:
				map.collision[index] = push
				for near: int in map.within(index, reach):
					var falloff: float = 1.0 - float(HexGrid.distance(map.cell_of(near), map.cell_of(index))) / float(reach + 1)
					uplift[near] = maxf(uplift[near], amount * falloff)
		if pull < 0.0:
			for near: int in map.within(index, 1):
				sink[near] = maxf(sink[near], rift * -pull)
	var edge: int = data.int_value(TABLE, "EDGE_OCEAN_HEXES")
	for index: int in map.count():
		var cell: Vector2i = map.cell_of(index)
		var from_edge: int = mini(mini(cell.x, map.width - 1 - cell.x), mini(cell.y, map.height - 1 - cell.y))
		var edge_drop: float = 0.0 if from_edge >= edge else 0.25 * float(edge - from_edge) / float(edge)
		map.elevation[index] += uplift[index] - sink[index] - edge_drop
	# Sea level: the height below which (100 - LAND_PERCENT)% of the map lies.
	var sorted: PackedFloat32Array = map.elevation.duplicate()
	sorted.sort()
	var land: float = data.float_value(TABLE, "LAND_PERCENT") / 100.0
	map.sea_level = sorted[clampi(int((1.0 - land) * map.count()), 0, map.count() - 1)]
	for index: int in map.count():
		map.water[index] = WorldMap.WATER_OCEAN if map.elevation[index] < map.sea_level else WorldMap.WATER_NONE
	_small_seas_to_lakes(map, data.int_value(TABLE, "MAX_LAKE_HEXES"))


## Water areas no bigger than [param largest] hexes that don't touch the map edge are lakes.
static func _small_seas_to_lakes(map: WorldMap, largest: int) -> void:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(map.count())
	for start: int in map.count():
		if seen[start] == 1 or map.water[start] != WorldMap.WATER_OCEAN:
			continue
		var area: PackedInt32Array = PackedInt32Array([start])
		seen[start] = 1
		var at_edge: bool = false
		var head: int = 0
		while head < area.size():
			var index: int = area[head]
			head += 1
			var cell: Vector2i = map.cell_of(index)
			if cell.x == 0 or cell.y == 0 or cell.x == map.width - 1 or cell.y == map.height - 1:
				at_edge = true
			for next: int in map.neighbors(index):
				if seen[next] == 0 and map.water[next] == WorldMap.WATER_OCEAN:
					seen[next] = 1
					area.append(next)
		if not at_edge and area.size() <= largest:
			for index: int in area:
				map.water[index] = WorldMap.WATER_LAKE


# ----- 3. relief -----


## Hills and mountains: land hexes ranked by how steep they are compared with their neighbours
## (plus a little for height). The steepest MOUNTAIN_PERCENT_OF_LAND% become mountains, the next
## HILLS_PERCENT_OF_LAND% hills. A mountain with mountains on all six sides becomes a hill.
static func shape_relief(map: WorldMap) -> void:
	var weight: float = _data().float_value(TABLE, "RELIEF_HEIGHT_WEIGHT")
	var scored: Array = []
	for index: int in map.count():
		map.relief[index] = WorldMap.RELIEF_FLAT
		if not map.is_land(index):
			continue
		var steep: float = 0.0
		for next: int in map.neighbors(index):
			steep = maxf(steep, absf(map.elevation[index] - maxf(map.elevation[next], map.sea_level)))
		scored.append([steep + weight * (map.elevation[index] - map.sea_level), index])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	var mountains: int = roundi(scored.size() * _data().float_value(TABLE, "MOUNTAIN_PERCENT_OF_LAND") / 100.0)
	var hills: int = roundi(scored.size() * _data().float_value(TABLE, "HILLS_PERCENT_OF_LAND") / 100.0)
	for rank: int in scored.size():
		var index: int = int((scored[rank] as Array)[1])
		if rank < mountains:
			map.relief[index] = WorldMap.RELIEF_MOUNTAINS
		elif rank < mountains + hills:
			map.relief[index] = WorldMap.RELIEF_HILLS
	# Break up solid blocks of mountains: one with mountains all round is a high hill instead,
	# so ranges stay ranges.
	var solid: Array[int] = []
	for index: int in map.count():
		if map.relief[index] != WorldMap.RELIEF_MOUNTAINS:
			continue
		var all_round: bool = map.neighbors(index).size() == 6
		for next: int in map.neighbors(index):
			if map.relief[next] != WorldMap.RELIEF_MOUNTAINS:
				all_round = false
		if all_round:
			solid.append(index)
	for index: int in solid:
		map.relief[index] = WorldMap.RELIEF_HILLS


# ----- 4. temperature -----


## Warm at the equator (the middle row), cold at the poles, colder the higher the land.
static func set_temperature(map: WorldMap, rng: GameRng) -> void:
	var drop: float = _data().float_value(TABLE, "TEMPERATURE_HEIGHT_DROP")
	var wiggle: float = _data().float_value(TABLE, "TEMPERATURE_NOISE")
	var noise: FastNoiseLite = _noise(rng, 0.05)
	var top: float = _highest(map)
	for index: int in map.count():
		var cell: Vector2i = map.cell_of(index)
		var warmth: float = 1.0 - latitude(map, cell.y)
		if map.is_land(index):
			warmth -= drop * height_above_sea(map, index, top)
		warmth += wiggle * noise.get_noise_2d(cell.x, cell.y)
		map.temperature[index] = clampf(warmth, 0.0, 1.0)


## 0 at the equator (the middle row) up to 1 at the top and bottom rows.
static func latitude(map: WorldMap, row: int) -> float:
	return absf((row + 0.5) / map.height - 0.5) * 2.0


## How high a land hex is above the sea, from 0 (the shore) to 1 (the highest hex).
static func height_above_sea(map: WorldMap, index: int, top: float = -1.0) -> float:
	var highest: float = top if top > 0.0 else _highest(map)
	return clampf((map.elevation[index] - map.sea_level) / maxf(highest - map.sea_level, 0.0001), 0.0, 1.0)


static func _highest(map: WorldMap) -> float:
	var top: float = -INF
	for value: float in map.elevation:
		top = maxf(top, value)
	return top


# ----- 5. rainfall -----


## Wind carries moisture from the sea across each row (east or west by latitude band). Every land
## hex takes some of it as rain; hills and mountains take much more, leaving a dry rain shadow
## behind them. Rainfall is how moist the air is when it arrives, plus a little noise; the
## equator is a bit wetter and the latitudes around 30° a bit drier, as on Earth.
static func bring_rain(map: WorldMap, rng: GameRng) -> void:
	var data: GameDataStore = _data()
	var per_hex: float = data.float_value(TABLE, "RAIN_PER_HEX")
	var mountain_rain: float = data.float_value(TABLE, "MOUNTAIN_RAIN")
	var hills_rain: float = data.float_value(TABLE, "HILLS_RAIN")
	var wiggle: float = data.float_value(TABLE, "RAIN_NOISE")
	var bands: Array = data.array_value(TABLE, "WIND_BANDS")
	var noise: FastNoiseLite = _noise(rng, 0.07)
	for row: int in map.height:
		var lat: float = latitude(map, row)
		var direction: int = 1
		for band: Variant in bands:
			if lat >= float((band as Array)[0]) and lat < float((band as Array)[1]):
				direction = int((band as Array)[2])
		var moisture: float = 0.6
		for step: int in map.width:
			var column: int = step if direction > 0 else map.width - 1 - step
			var index: int = row * map.width + column
			if map.water[index] == WorldMap.WATER_OCEAN:
				moisture = 1.0
			elif map.water[index] == WorldMap.WATER_LAKE:
				moisture = minf(1.0, moisture + 0.3)
			var climate: float = 0.12 * (1.0 - lat * 3.0) if lat < 0.33 else (-0.1 if lat < 0.5 else 0.0)
			map.rainfall[index] = clampf(moisture + climate + wiggle * noise.get_noise_2d(column, row), 0.0, 1.0)
			if map.is_land(index):
				var taken: float = per_hex
				if map.relief[index] == WorldMap.RELIEF_MOUNTAINS:
					taken += mountain_rain
				elif map.relief[index] == WorldMap.RELIEF_HILLS:
					taken += hills_rain
				moisture = maxf(0.0, moisture * (1.0 - taken))


# ----- 6. biomes -----


## Each hex's biome: water is ocean or lake; hills and mountains are their own biomes; other
## land is picked from temperature and rainfall by BIOME_RULES; flat shore plains and desert
## become coast. Then the rare magical biomes are painted on in small patches.
static func assign_biomes(map: WorldMap, rng: GameRng) -> void:
	var rules: Array = _data().array_value(TABLE, "BIOME_RULES")
	var coast_from: PackedStringArray = _data().string_list(TABLE, "COAST_FROM")
	var top: float = _highest(map)
	for index: int in map.count():
		var name: String = "plains"
		if map.water[index] == WorldMap.WATER_OCEAN:
			name = "ocean"
		elif map.water[index] == WorldMap.WATER_LAKE:
			name = "lake"
		elif map.relief[index] == WorldMap.RELIEF_MOUNTAINS:
			name = "mountains"
		elif map.relief[index] == WorldMap.RELIEF_HILLS:
			name = "hills"
		else:
			name = _climate_biome(rules, map.temperature[index], map.rainfall[index], height_above_sea(map, index, top))
			if coast_from.has(name) and map.next_to_ocean(index):
				name = "coast"
		map.biome[index] = WorldMap.BIOMES.find(name)
	_paint_magic(map, rng, top)


static func _climate_biome(rules: Array, warmth: float, rain: float, height: float) -> String:
	for rule: Variant in rules:
		var r: Dictionary = rule as Dictionary
		if warmth > float(r.get("max_temperature", 9.0)) or warmth < float(r.get("min_temperature", -9.0)):
			continue
		if rain > float(r.get("max_rainfall", 9.0)) or rain < float(r.get("min_rainfall", -9.0)):
			continue
		if height > float(r.get("max_height_above_sea", 9.0)):
			continue
		return str(r["biome"])
	return "plains"


static func _paint_magic(map: WorldMap, rng: GameRng, top: float) -> void:
	var land: int = map.land_count()
	var magic: Dictionary = _data().dict_value(TABLE, "MAGIC_BIOMES")
	var names: Array = magic.keys()
	names.sort()
	for name: Variant in names:
		var spec: Dictionary = magic[name] as Dictionary
		var allowed: Array[int] = []
		for on: Variant in spec["on"] as Array:
			allowed.append(WorldMap.BIOMES.find(str(on)))
		var fits: Callable = func(index: int) -> bool:
			if not allowed.has(int(map.biome[index])):
				return false
			if bool(spec.get("near_collision", false)) and map.collision[index] <= 0.0:
				return false
			if bool(spec.get("lowland", false)) and height_above_sea(map, index, top) > 0.15:
				return false
			return true
		var patches: int = roundi(float(spec["patches_per_1000_land"]) * land / 1000.0)
		var size_range: Array = spec["size"] as Array
		var target: int = WorldMap.BIOMES.find(str(name))
		for _patch: int in patches:
			var start: int = -1
			for _try: int in 60:
				var candidate: int = rng.roll_int(0, map.count() - 1)
				if fits.call(candidate):
					start = candidate
					break
			if start < 0:
				continue
			var want: int = rng.roll_int(int(size_range[0]), int(size_range[1]))
			var grown: PackedInt32Array = PackedInt32Array([start])
			var head: int = 0
			while head < grown.size() and grown.size() < want:
				for next: int in map.neighbors(grown[head]):
					if grown.size() < want and not grown.has(next) and fits.call(next):
						grown.append(next)
				head += 1
			for index: int in grown:
				map.biome[index] = target


# ----- 7. rivers and lakes -----


## Rivers start on wet high ground and run downhill to the sea. First every land hex gets a way
## down to the sea (a "priority flood": water spreads inland from the coast, always over the
## lowest hex next, so every hex knows which neighbour it drains into, even out of a hollow).
## Rivers follow those ways down until they reach the sea or join another river. Where a river
## passes through a deep hollow, the hollow fills up as a lake.
static func run_rivers(map: WorldMap, rng: GameRng) -> void:
	var data: GameDataStore = _data()
	var wanted: int = roundi(data.float_value(TABLE, "RIVERS_PER_1000_LAND") * map.land_count() / 1000.0)
	var min_rain: float = data.float_value(TABLE, "RIVER_SOURCE_MIN_RAIN")
	var min_length: int = data.int_value(TABLE, "RIVER_MIN_LENGTH")
	var lake_depth: float = data.float_value(TABLE, "LAKE_DEPTH")
	var filled: PackedFloat32Array = PackedFloat32Array()
	var drains_to: PackedInt32Array = drainage(map, filled)
	var sources: Array = []
	for index: int in map.count():
		if map.is_land(index) and map.relief[index] != WorldMap.RELIEF_FLAT and map.rainfall[index] >= min_rain:
			sources.append(index)
	sources = rng.shuffled(sources)
	var made: int = 0
	for source: Variant in sources:
		if made >= wanted:
			break
		var start: int = int(source)
		if map.touches_river(start):
			continue
		var path: PackedInt32Array = PackedInt32Array()
		var current: int = start
		while current >= 0 and map.water[current] != WorldMap.WATER_OCEAN and not map.has_river(current) and path.size() < 600:
			path.append(current)
			current = drains_to[current]
		if path.size() < min_length:
			continue
		for index: int in path:
			map.river_to[index] = drains_to[index]
			if filled[index] - map.elevation[index] >= lake_depth and map.relief[index] != WorldMap.RELIEF_MOUNTAINS:
				map.water[index] = WorldMap.WATER_LAKE
				map.biome[index] = WorldMap.BIOMES.find("lake")
				map.relief[index] = WorldMap.RELIEF_FLAT
				map.feature[index] = 0
		made += 1


## For every land hex, the neighbour its water drains into on the way to the sea (-1 for the
## sea). [param filled] gets each hex's height with its hollows filled up to the brim.
static func drainage(map: WorldMap, filled: PackedFloat32Array) -> PackedInt32Array:
	var drains_to: PackedInt32Array = PackedInt32Array()
	drains_to.resize(map.count())
	drains_to.fill(-1)
	filled.resize(map.count())
	var done: PackedByteArray = PackedByteArray()
	done.resize(map.count())
	var heap: _Heap = _Heap.new()
	for index: int in map.count():
		filled[index] = map.elevation[index]
		if map.water[index] == WorldMap.WATER_OCEAN:
			filled[index] = minf(map.elevation[index], map.sea_level)
			done[index] = 1
			heap.push(filled[index], index)
	while not heap.is_empty():
		var current: int = heap.pop()
		for next: int in map.neighbors(current):
			if done[next] == 1:
				continue
			done[next] = 1
			filled[next] = maxf(map.elevation[next], filled[current] + 0.00001)
			drains_to[next] = current
			heap.push(filled[next], next)
	return drains_to


## A small min-heap of (key, hex index) pairs for the flood.
class _Heap:
	var keys: PackedFloat32Array = PackedFloat32Array()
	var values: PackedInt32Array = PackedInt32Array()

	func is_empty() -> bool:
		return values.is_empty()

	func push(key: float, value: int) -> void:
		keys.append(key)
		values.append(value)
		var at: int = values.size() - 1
		while at > 0:
			var parent: int = (at - 1) / 2
			if keys[parent] <= key:
				break
			keys[at] = keys[parent]
			values[at] = values[parent]
			at = parent
		keys[at] = key
		values[at] = value

	func pop() -> int:
		var top: int = values[0]
		var last_key: float = keys[keys.size() - 1]
		var last_value: int = values[values.size() - 1]
		keys.resize(keys.size() - 1)
		values.resize(values.size() - 1)
		var size: int = values.size()
		if size == 0:
			return top
		var at: int = 0
		while true:
			var child: int = at * 2 + 1
			if child >= size:
				break
			if child + 1 < size and keys[child + 1] < keys[child]:
				child += 1
			if keys[child] >= last_key:
				break
			keys[at] = keys[child]
			values[at] = values[child]
			at = child
		keys[at] = last_key
		values[at] = last_value
		return top


# ----- 8. features -----


## What grows on a hex: woods in forests (jungle when hot) and primeval lands, marsh in wetlands,
## pine woods on cold wet tundra and wet hills, and woods on some wet plains.
static func grow_features(map: WorldMap, rng: GameRng) -> void:
	var data: GameDataStore = _data()
	var jungle: float = data.float_value(TABLE, "JUNGLE_MIN_TEMPERATURE")
	var pine_rain: float = data.float_value(TABLE, "PINE_MIN_RAINFALL")
	var plains_rain: float = data.float_value(TABLE, "PLAINS_WOODS_MIN_RAINFALL")
	var plains_percent: float = data.float_value(TABLE, "PLAINS_WOODS_PERCENT")
	var hills_percent: float = data.float_value(TABLE, "HILLS_WOODS_PERCENT")
	for index: int in map.count():
		var grows: String = ""
		match map.biome_name(index):
			"forest", "primeval":
				grows = "jungle" if map.temperature[index] >= jungle else "woods"
			"wetlands":
				grows = "marsh"
			"tundra":
				if map.rainfall[index] >= pine_rain:
					grows = "pine"
			"hills":
				if map.rainfall[index] >= pine_rain and rng.chance_percent(hills_percent):
					grows = "pine" if map.temperature[index] < 0.4 else "woods"
			"plains":
				if map.rainfall[index] >= plains_rain and rng.chance_percent(plains_percent):
					grows = "woods"
		map.feature[index] = WorldMap.FEATURES.find(grows)


# ----- 9. resources -----


## Resource nodes on RESOURCE_PERCENT_OF_LAND% of the land: a natural material that occurs in the
## hex's biome (materials.json lists them), rarer qualities picked less often.
static func place_resources(map: WorldMap, rng: GameRng) -> void:
	var data: GameDataStore = _data()
	var percent: float = data.float_value(TABLE, "RESOURCE_PERCENT_OF_LAND")
	var weights: Dictionary = data.dict_value(TABLE, "RESOURCE_QUALITY_WEIGHTS")
	var by_biome: Dictionary = {}
	for material: Variant in data.array_value(MATERIALS, "materials"):
		var m: Dictionary = material as Dictionary
		if not bool(m.get("natural_source_allowed", false)) or bool(m.get("dungeon_only", false)):
			continue
		for tag: Variant in m.get("biome_tags", []) as Array:
			if not by_biome.has(tag):
				by_biome[tag] = {}
			(by_biome[tag] as Dictionary)[str(m["id"])] = int(weights.get(str(m.get("quality", "Common")), 1))
	map.resources.clear()
	for index: int in map.count():
		if not map.is_land(index) or not rng.chance_percent(percent):
			continue
		var pool: Dictionary = by_biome.get(map.biome_name(index), {}) as Dictionary
		if not pool.is_empty():
			map.resources[index] = str(rng.pick_weighted(pool))


# ----- 10. towns and sites -----


## Towns on the best spots, at least MIN_TOWN_DISTANCE apart: each land hex is scored on the land
## around it (food, wood, hills), fresh water, the sea and resources nearby. Your home town is the
## best spot that also has enough good land within HOME_FAIR_RADIUS (a fair start). The others
## are picked in a seeded order from the best few spots still free. Towns are grouped into
## factions around the first ones placed. Then hostile camps, ruins, dungeons and landmarks go on
## free land.
static func place_towns(map: WorldMap, rng: GameRng) -> void:
	var data: GameDataStore = _data()
	var scores: Dictionary = data.dict_value(TABLE, "TOWN_SCORES")
	var radius: int = data.int_value(TABLE, "TOWN_SCORE_RADIUS")
	var spacing: int = data.int_value(TABLE, "MIN_TOWN_DISTANCE")
	var land: int = map.land_count()
	var ranked: Array = []
	for index: int in map.count():
		if not map.is_land(index) or map.relief[index] == WorldMap.RELIEF_MOUNTAINS:
			continue
		var score: float = 0.0
		for near: int in map.within(index, radius):
			if map.water[near] == WorldMap.WATER_OCEAN:
				score += float(scores.get("sea", 0)) * 0.25
			elif map.water[near] == WorldMap.WATER_LAKE:
				score += float(scores.get("lake", 0)) * 0.5
			else:
				score += float(scores.get(map.biome_name(near), 0))
			if map.resources.has(near):
				score += float(scores.get("resource", 0))
		if map.touches_river(index):
			score += float(scores.get("river", 0)) * 3.0
		if map.next_to_ocean(index):
			score += float(scores.get("sea", 0)) * 2.0
		ranked.append([score, index])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	map.towns.clear()
	map.sites.clear()
	var blocked: PackedByteArray = PackedByteArray()
	blocked.resize(map.count())
	var town_names: Array = []
	# Home: the best spot with enough good land around it.
	var fair_radius: int = data.int_value(TABLE, "HOME_FAIR_RADIUS")
	var fair_land: int = data.int_value(TABLE, "HOME_MIN_GOOD_LAND")
	var home: int = -1
	for entry: Variant in ranked:
		var index: int = int((entry as Array)[1])
		if good_land_near(map, index, fair_radius) >= fair_land:
			home = index
			break
	if home < 0 and not ranked.is_empty():
		home = int((ranked[0] as Array)[1])
	if home < 0:
		return
	_add_town(map, home, true, rng, town_names, blocked, spacing)
	var wanted: int = maxi(4, roundi(data.float_value(TABLE, "TOWNS_PER_1000_LAND") * land / 1000.0))
	var pick_from: int = data.int_value(TABLE, "TOWN_PICK_FROM_TOP")
	while map.towns.size() < wanted:
		var free: Array[int] = []
		for entry: Variant in ranked:
			var index: int = int((entry as Array)[1])
			if blocked[index] == 0:
				free.append(index)
				if free.size() >= pick_from:
					break
		if free.is_empty():
			break
		_add_town(map, free[rng.roll_int(0, free.size() - 1)], false, rng, town_names, blocked, spacing)
	_assign_factions(map, rng)
	_place_sites(map, rng, blocked)


## Land hexes within [param radius] of [param index] that are good to live off: not mountains,
## desert, tundra or water.
static func good_land_near(map: WorldMap, index: int, radius: int) -> int:
	var good: int = 0
	for near: int in map.within(index, radius):
		if map.is_land(near) and map.relief[near] != WorldMap.RELIEF_MOUNTAINS and not ["desert", "tundra"].has(map.biome_name(near)):
			good += 1
	return good


static func _add_town(map: WorldMap, index: int, home: bool, rng: GameRng, used: Array, blocked: PackedByteArray, spacing: int) -> void:
	var name: String = _unique_name(rng, _data().string_list(NAMES, "town_prefixes"), _data().string_list(NAMES, "town_suffixes"), used)
	map.towns.append({"id": "town_%d" % (map.towns.size() + 1), "name": name, "cell": map.cell_of(index), "home": home, "faction": ""})
	for near: int in map.within(index, spacing - 1):
		blocked[near] = 1


static func _unique_name(rng: GameRng, first: PackedStringArray, second: PackedStringArray, used: Array, between: String = "") -> String:
	for _try: int in 40:
		var name: String = str(rng.pick(Array(first))) + between + str(rng.pick(Array(second)))
		if not used.has(name):
			used.append(name)
			return name
	var fallback: String = "%s%s%s %d" % [first[0], between, second[0], used.size() + 1]
	used.append(fallback)
	return fallback


## The home town is yours; the others join factions around a few capitals (the first towns
## placed after home), each joining the nearest capital.
static func _assign_factions(map: WorldMap, rng: GameRng) -> void:
	if map.towns.is_empty():
		return
	map.towns[0]["faction"] = "player"
	var others: int = map.towns.size() - 1
	var faction_count: int = clampi(others / 5, mini(3, others), 8)
	var used: Array = []
	var capitals: Array[Dictionary] = []
	for number: int in faction_count:
		var town: Dictionary = map.towns[number + 1]
		town["faction"] = _unique_name(rng, _data().string_list(NAMES, "faction_name_adjectives"),
			_data().string_list(NAMES, "faction_name_nouns"), used, " ")
		capitals.append(town)
	for number: int in range(faction_count + 1, map.towns.size()):
		var town: Dictionary = map.towns[number]
		var nearest: Dictionary = capitals[0]
		for capital: Dictionary in capitals:
			if HexGrid.distance(capital["cell"], town["cell"]) < HexGrid.distance(nearest["cell"], town["cell"]):
				nearest = capital
		town["faction"] = nearest["faction"]


static func _place_sites(map: WorldMap, rng: GameRng, blocked: PackedByteArray) -> void:
	var data: GameDataStore = _data()
	var counts: Dictionary = data.dict_value(TABLE, "SITES_PER_1000_LAND")
	var spacing: int = data.int_value(TABLE, "MIN_SITE_DISTANCE")
	var names: Dictionary = data.dict_value(NAMES, "location_names")
	var land: int = map.land_count()
	var kinds: Array = counts.keys()
	kinds.sort()
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(map.count())
	for town: Dictionary in map.towns:
		for near: int in map.within(map.index_of(town["cell"]), spacing):
			taken[near] = 1
	for kind: Variant in kinds:
		var wanted: int = roundi(float(counts[kind]) * land / 1000.0)
		var pool: Array = (names.get(kind, []) as Array).duplicate()
		for number: int in wanted:
			var spot: int = -1
			for _try: int in 200:
				var candidate: int = rng.roll_int(0, map.count() - 1)
				if map.is_land(candidate) and taken[candidate] == 0:
					spot = candidate
					break
			if spot < 0:
				break
			var name: String = str(pool[number % pool.size()]) if not pool.is_empty() else str(kind).capitalize()
			if number >= pool.size() and not pool.is_empty():
				name += " %d" % (number / pool.size() + 1)
			map.sites.append({"id": "%s_%d" % [kind, number + 1], "kind": str(kind), "name": name, "cell": map.cell_of(spot)})
			for near: int in map.within(spot, spacing - 1):
				taken[near] = 1


# ----- helpers -----


static func _noise(rng: GameRng, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = rng.roll_int(0, 2147483646)
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	return noise


static func _data() -> GameDataStore:
	return GameDataStore.shared()
