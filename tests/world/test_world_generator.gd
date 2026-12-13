# WorldGenerator: the same seed always makes the same world; the land share, hills and mountains
# match the data; the equator is warmer than the poles; mountains leave a dry rain shadow; rivers
# run downhill to the sea or a lake; resources suit their biome; towns keep their distance and
# home has a fair start.
extends GdUnitTestSuite

const TABLE: String = "world/world_map"

static var _small: WorldMap = null


func after_test() -> void:
	GameDataStore.reset_shared()


## One small world shared by the read-only tests (generating takes about half a second).
func _world() -> WorldMap:
	if _small == null:
		_small = WorldGenerator.generate(7, "small")
	return _small


func _data() -> GameDataStore:
	return GameDataStore.shared()


func test_the_same_seed_makes_the_same_world() -> void:
	var again: WorldMap = WorldGenerator.generate(7, "small")
	assert_bool(again.biome == _world().biome).is_true()
	assert_bool(again.river_to == _world().river_to).is_true()
	assert_array(again.towns).is_equal(_world().towns)
	var other: WorldMap = WorldGenerator.generate(8, "small")
	assert_bool(other.biome == _world().biome).is_false()


func test_sizes_come_from_data_and_unknown_sizes_are_refused() -> void:
	assert_int(_world().width).is_equal(96)
	assert_int(_world().height).is_equal(60)
	assert_that(WorldMap.size_of("huge")).is_equal(Vector2i(200, 125))
	var errors: Array = []
	assert_object(WorldGenerator.generate(1, "gigantic", errors)).is_null()
	assert_str(str(errors[0])).contains("gigantic")


func test_every_hex_has_a_plate_and_some_plates_are_continents() -> void:
	var map: WorldMap = _world()
	assert_int(map.plates.size()).is_greater_equal(_data().int_value(TABLE, "MIN_PLATES"))
	var continents: int = 0
	for plate: Dictionary in map.plates:
		if bool(plate["continental"]):
			continents += 1
	assert_int(continents).is_greater(0)
	assert_int(continents).is_less(map.plates.size())
	for index: int in map.count():
		assert_int(map.plate[index]).is_between(0, map.plates.size() - 1)


func test_the_land_share_matches_the_data() -> void:
	var wanted: float = _data().float_value(TABLE, "LAND_PERCENT") / 100.0
	var land_and_lakes: int = 0
	for index: int in _world().count():
		if _world().water[index] != WorldMap.WATER_OCEAN:
			land_and_lakes += 1
	assert_float(float(land_and_lakes) / _world().count()).is_between(wanted - 0.01, wanted + 0.01)


func test_hills_and_mountains_are_a_share_of_the_land_and_mountains_form_no_blocks() -> void:
	var map: WorldMap = _world()
	var land: int = 0
	var mountains: int = 0
	var hills: int = 0
	for index: int in map.count():
		if not map.is_land(index):
			continue
		land += 1
		if map.relief[index] == WorldMap.RELIEF_MOUNTAINS:
			mountains += 1
			var surrounded: bool = map.neighbors(index).size() == 6
			for next: int in map.neighbors(index):
				surrounded = surrounded and map.relief[next] == WorldMap.RELIEF_MOUNTAINS
			assert_bool(surrounded).is_false()
		elif map.relief[index] == WorldMap.RELIEF_HILLS:
			hills += 1
	var mountain_share: float = _data().float_value(TABLE, "MOUNTAIN_PERCENT_OF_LAND") / 100.0
	assert_float(float(mountains) / land).is_between(mountain_share * 0.5, mountain_share + 0.01)
	assert_float(float(hills) / land).is_greater(_data().float_value(TABLE, "HILLS_PERCENT_OF_LAND") / 100.0 - 0.02)


func test_the_equator_is_warmer_than_the_poles() -> void:
	var map: WorldMap = _world()
	var row_warmth: Callable = func(row: int) -> float:
		var total: float = 0.0
		for column: int in map.width:
			total += map.temperature[map.index_of(Vector2i(column, row))]
		return total / map.width
	assert_float(row_warmth.call(map.height / 2)).is_greater(float(row_warmth.call(0)) + 0.4)
	assert_float(row_warmth.call(map.height / 2)).is_greater(float(row_warmth.call(map.height - 1)) + 0.4)


func test_mountains_leave_a_dry_rain_shadow() -> void:
	# One row at the equator, where the wind blows west: sea on the east, flat land, a range in
	# the middle, more flat land behind it.
	var map: WorldMap = WorldMap.create(30, 1)
	for column: int in 30:
		map.water[column] = WorldMap.WATER_OCEAN if column >= 26 else WorldMap.WATER_NONE
		map.relief[column] = WorldMap.RELIEF_MOUNTAINS if column in [13, 14, 15] else WorldMap.RELIEF_FLAT
	var store: GameDataStore = GameDataStore.load_from("res://data")
	store.table(TABLE)["RAIN_NOISE"] = 0.0
	GameDataStore.set_shared(store)
	WorldGenerator.bring_rain(map, GameRng.from_seed(1))
	assert_float(map.rainfall[20]).is_greater(map.rainfall[10] + 0.3)
	assert_float(map.rainfall[24]).is_greater(map.rainfall[20])


func test_rivers_run_downhill_to_the_sea_or_a_lake() -> void:
	var map: WorldMap = _world()
	var filled: PackedFloat32Array = PackedFloat32Array()
	WorldGenerator.drainage(map, filled)
	var rivers: int = 0
	for index: int in map.count():
		if not map.has_river(index):
			continue
		rivers += 1
		var next: int = map.river_to[index]
		assert_bool(map.neighbors(index).has(next)).is_true()
		assert_float(filled[next]).is_less(filled[index])
		# Follow it: it ends in the sea.
		var current: int = index
		for _step: int in 2000:
			if map.water[current] == WorldMap.WATER_OCEAN or not map.has_river(current):
				break
			current = map.river_to[current]
		assert_int(int(map.water[current])).is_equal(WorldMap.WATER_OCEAN)
	assert_int(rivers).is_greater(20)


func test_resources_sit_on_land_in_a_biome_their_material_lists() -> void:
	var map: WorldMap = _world()
	var tags: Dictionary = {}
	for material: Variant in _data().array_value("town/materials", "materials"):
		tags[str((material as Dictionary)["id"])] = (material as Dictionary)["biome_tags"]
	assert_int(map.resources.size()).is_greater(50)
	for index: Variant in map.resources:
		assert_bool(map.is_land(int(index))).is_true()
		assert_array(tags[map.resources[index]] as Array).contains([map.biome_name(int(index))])


func test_towns_keep_their_distance_and_home_has_a_fair_start() -> void:
	var map: WorldMap = _world()
	var spacing: int = _data().int_value(TABLE, "MIN_TOWN_DISTANCE")
	assert_int(map.towns.size()).is_greater_equal(4)
	assert_bool(bool(map.towns[0]["home"])).is_true()
	assert_str(str(map.towns[0]["faction"])).is_equal("player")
	for a: int in map.towns.size():
		var cell: Vector2i = map.towns[a]["cell"]
		assert_bool(map.is_land(map.index_of(cell))).is_true()
		assert_int(int(map.relief[map.index_of(cell)])).is_not_equal(WorldMap.RELIEF_MOUNTAINS)
		assert_str(str(map.towns[a]["faction"])).is_not_empty()
		for b: int in range(a + 1, map.towns.size()):
			assert_int(HexGrid.distance(cell, map.towns[b]["cell"])).is_greater_equal(spacing)
	assert_int(WorldGenerator.good_land_near(map, map.index_of(map.towns[0]["cell"]), _data().int_value(TABLE, "HOME_FAIR_RADIUS"))) \
		.is_greater_equal(_data().int_value(TABLE, "HOME_MIN_GOOD_LAND"))


func test_sites_are_on_land_away_from_towns() -> void:
	var map: WorldMap = _world()
	var kinds: Dictionary = {}
	for site: Dictionary in map.sites:
		kinds[site["kind"]] = true
		assert_bool(map.is_land(map.index_of(site["cell"]))).is_true()
		for town: Dictionary in map.towns:
			assert_int(HexGrid.distance(site["cell"], town["cell"])).is_greater(_data().int_value(TABLE, "MIN_SITE_DISTANCE"))
	assert_array(kinds.keys()).contains(["hostile_camp", "ruins", "dungeon", "landmark"])
