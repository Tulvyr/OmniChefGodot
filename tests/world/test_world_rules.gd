# The world map's rules: the calendar, travel costs (hills, woods and wetlands cost 2; a mountain
# ends the day plus 1 more day for a party or 3 for an army; water only for flyers), path finding,
# fog of war, the leaderless "march home only" rule, and armies meeting: the auto-resolve preview
# shows exactly what auto-resolve then does.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")

static var _world: WorldState = null


func after_test() -> void:
	GameDataStore.reset_shared()


## One small world shared by the tests that only read it (making one takes about a second).
func _shared_world() -> WorldState:
	if _world == null:
		_world = WorldState.create(11, "small")
	return _world


## A 7×3 strip: the top and bottom rows are sea, the middle row is open ground with the terrain
## given ("flat", "hills", "woods", "wetlands", "mountains", "water") at the columns given.
func _strip(special: Dictionary = {}) -> WorldMap:
	var map: WorldMap = WorldMap.create(7, 3)
	map.sea_level = 0.0
	for index: int in map.count():
		var cell: Vector2i = map.cell_of(index)
		map.water[index] = WorldMap.WATER_NONE if cell.y == 1 else WorldMap.WATER_OCEAN
		map.biome[index] = WorldMap.BIOMES.find("plains" if cell.y == 1 else "ocean")
		var kind: String = str(special.get(cell.x, "flat")) if cell.y == 1 else "water"
		match kind:
			"hills":
				map.relief[index] = WorldMap.RELIEF_HILLS
			"mountains":
				map.relief[index] = WorldMap.RELIEF_MOUNTAINS
			"woods":
				map.feature[index] = WorldMap.FEATURES.find("woods")
			"wetlands":
				map.biome[index] = WorldMap.BIOMES.find("wetlands")
			"water":
				map.water[index] = WorldMap.WATER_OCEAN
	return map


func _party(at: Vector2i) -> WorldMover:
	var heroes: Array[CharacterState] = [KIT.hero("Walker")]
	return WorldMover.for_party("party", "Party", heroes, at)


func _army(troop_id: String = "militia") -> WorldMover:
	var army: ArmyState = ArmyState.create("army", "Army")
	army.add_hero(KIT.hero("Lead"), ArmyState.KIND_PLAYER)
	army.add_troop(TroopState.create(troop_id))
	army.add_troop(TroopState.create(troop_id))
	return WorldMover.for_army("army", army, WorldMover.SIDE_PLAYER, Vector2i(0, 1))


func test_the_calendar_counts_days_and_years() -> void:
	var clock: GameClock = GameClock.create()
	assert_str(clock.timestamp()).is_equal("Year 1, Day 1, 00:00")
	clock.advance(1)
	assert_int(clock.day()).is_equal(2)
	clock.advance(364, 2, 5)
	assert_str(clock.timestamp()).is_equal("Year 2, Day 1, 02:05")
	assert_int(GameClock.from_dict(clock.to_dict()).elapsed_minutes).is_equal(clock.elapsed_minutes)


func test_terrain_costs() -> void:
	var map: WorldMap = _strip({1: "hills", 2: "woods", 3: "wetlands", 4: "mountains"})
	var walker: WorldMover = _party(Vector2i(0, 1))
	var at: Callable = func(column: int) -> int: return WorldTravel.cost(map, walker, map.index_of(Vector2i(column, 1)))
	assert_int(at.call(0)).is_equal(1)
	assert_int(at.call(1)).is_equal(2)
	assert_int(at.call(2)).is_equal(2)
	assert_int(at.call(3)).is_equal(2)
	assert_int(at.call(4)).is_equal(WorldTravel.MOUNTAIN)
	assert_int(WorldTravel.cost(map, walker, map.index_of(Vector2i(3, 0)))).is_equal(WorldTravel.IMPASSABLE)


func test_a_party_walks_four_open_hexes_a_day_and_an_army_three() -> void:
	var map: WorldMap = _strip()
	var walker: WorldMover = _party(Vector2i(0, 1))
	var path: Array[Vector2i] = WorldTravel.find_path(map, walker, Vector2i(4, 1))
	assert_int(path.size()).is_equal(4)
	assert_int(WorldTravel.days_needed(map, walker, path)).is_equal(1)
	var army: WorldMover = _army()
	assert_int(WorldTravel.days_needed(map, army, WorldTravel.find_path(map, army, Vector2i(4, 1)))).is_equal(2)


func test_a_mountain_costs_a_party_one_extra_day_and_an_army_three() -> void:
	var map: WorldMap = _strip({2: "mountains"})
	var walker: WorldMover = _party(Vector2i(0, 1))
	var path: Array[Vector2i] = WorldTravel.find_path(map, walker, Vector2i(4, 1))
	# Day 1: one hex, then into the mountain (the day ends); day 2: the extra day; day 3: on.
	assert_int(WorldTravel.days_needed(map, walker, path)).is_equal(3)
	var army: WorldMover = _army()
	# Day 1: one hex and into the mountain; days 2-4: three extra days; day 5: on.
	assert_int(WorldTravel.days_needed(map, army, WorldTravel.find_path(map, army, Vector2i(4, 1)))).is_equal(5)
	# Walking it day by day.
	walker.path = path
	assert_str(WorldTravel.step(map, walker)).is_equal("moved")
	assert_str(WorldTravel.step(map, walker)).is_equal("moved")
	assert_that(walker.cell).is_equal(Vector2i(2, 1))
	assert_str(WorldTravel.step(map, walker)).is_equal("tired")
	WorldTravel.start_day(walker)
	assert_str(WorldTravel.step(map, walker)).is_equal("tired")
	WorldTravel.start_day(walker)
	assert_str(WorldTravel.step(map, walker)).is_equal("moved")


func test_water_stops_walkers_but_not_flyers() -> void:
	var map: WorldMap = _strip({3: "water"})
	var walker: WorldMover = _party(Vector2i(0, 1))
	assert_array(WorldTravel.find_path(map, walker, Vector2i(5, 1))).is_empty()
	var flyers: WorldMover = _army("lesser_flyer")
	assert_bool(flyers.flies()).is_true()
	assert_int(WorldTravel.find_path(map, flyers, Vector2i(5, 1)).size()).is_greater(0)
	assert_bool(_army().flies()).is_false()


func test_fog_reveals_around_you_and_explored_land_stays_revealed() -> void:
	var map: WorldMap = _strip()
	var fog: WorldFog = WorldFog.create(map)
	fog.update(map, [[Vector2i(0, 1), 1]])
	assert_bool(fog.is_visible(map, Vector2i(1, 1))).is_true()
	assert_bool(fog.is_visible(map, Vector2i(4, 1))).is_false()
	fog.update(map, [[Vector2i(5, 1), 1]])
	assert_bool(fog.is_visible(map, Vector2i(1, 1))).is_false()
	assert_bool(fog.is_explored(map, Vector2i(1, 1))).is_true()
	assert_bool(fog.is_visible(map, Vector2i(4, 1))).is_true()


func test_a_new_world_puts_you_at_home_with_warbands_in_reach() -> void:
	var world: WorldState = _shared_world()
	var army: WorldMover = world.mover("army_1")
	assert_that(army.cell).is_equal(world.map.home_town()["cell"])
	assert_object(world.mover("party_1")).is_not_null()
	var near: int = 0
	var span: Array = GameDataStore.shared().array_value(WorldState.TABLE, "WARBAND_HOME_RANGE")
	for each: WorldMover in world.movers:
		if not each.is_player():
			var gap: int = HexGrid.distance(each.cell, army.cell)
			if gap >= int(span[0]) and gap <= int(span[1]):
				near += 1
	assert_int(near).is_greater_equal(GameDataStore.shared().int_value(WorldState.TABLE, "WARBANDS_NEAR_HOME"))
	assert_bool(world.fog.is_visible(world.map, army.cell)).is_true()
	assert_int(world.day()).is_equal(1)


func test_end_turn_moves_the_calendar_and_carries_on_along_the_path() -> void:
	var world: WorldState = WorldState.create(12, "small")
	var party: WorldMover = world.mover("party_1")
	var goal: Vector2i = party.cell
	for index: int in world.map.within(world.map.index_of(party.cell), 9):
		var cell: Vector2i = world.map.cell_of(index)
		if HexGrid.distance(cell, party.cell) >= 8 and not WorldTravel.find_path(world.map, party, cell, world._blocked_for(party)).is_empty():
			goal = cell
			break
	var sent: ActionResult = world.set_destination("party_1", goal)
	assert_bool(sent.ok).is_true()
	assert_int(int(sent.details["days"])).is_greater(1)
	var start_day: int = world.day()
	for _day: int in 30:
		if party.cell == goal or not world.encounter.is_empty():
			break
		assert_bool(world.end_turn().ok).is_true()
	assert_int(world.day()).is_greater(start_day)
	if world.encounter.is_empty():
		assert_that(party.cell).is_equal(goal)


func test_a_leaderless_army_can_only_march_home() -> void:
	var world: WorldState = WorldState.create(13, "small")
	var army: WorldMover = world.mover("army_1")
	for hero: CharacterState in army.army.heroes.duplicate():
		army.army.remove_hero(hero.character_id)
	assert_bool(army.army.can_only_march_home()).is_true()
	var elsewhere: Vector2i = world._free_land_near(army.cell)
	var refused: ActionResult = world.set_destination("army_1", elsewhere)
	assert_bool(refused.ok).is_false()
	assert_str(refused.message).contains("can only march home")


func test_the_preview_shows_exactly_what_auto_resolve_does() -> void:
	var spec_a: Dictionary = GameDataStore.shared().dict_value(TestArmyFight.TABLE, "PLAYER_ARMY")
	var spec_b: Dictionary = GameDataStore.shared().dict_value(TestArmyFight.TABLE, "ENEMY_ARMY")
	var mine: ArmyState = TestArmyFight.make_army("mine", spec_a, GameRng.from_seed(1))
	var theirs: ArmyState = TestArmyFight.make_army("theirs", spec_b, GameRng.from_seed(2))
	var before: Dictionary = mine.to_dict()
	var preview: Dictionary = WorldEncounter.preview(mine, theirs, 4242)
	assert_dict(mine.to_dict()).is_equal(before)
	assert_int((preview["player"] as Array).size()).is_equal(7)
	var real: Dictionary = WorldEncounter.auto_resolve(mine, theirs, 4242)
	assert_str(str(real["outcome"])).is_equal(str(preview["outcome"]))
	assert_array(real["player"] as Array).is_equal(preview["player"] as Array)
	assert_array(real["enemy"] as Array).is_equal(preview["enemy"] as Array)
	assert_dict(mine.to_dict()).is_not_equal(before)


func test_armies_meet_and_auto_resolve_settles_it() -> void:
	var world: WorldState = WorldState.create(14, "small")
	var army: WorldMover = world.mover("army_1")
	var nearest: WorldMover = null
	for each: WorldMover in world.movers:
		if not each.is_player() and (nearest == null or HexGrid.distance(each.cell, army.cell) < HexGrid.distance(nearest.cell, army.cell)):
			nearest = each
	var goal: Vector2i = army.cell
	for index: int in world.map.within(world.map.index_of(nearest.cell), 1):
		var cell: Vector2i = world.map.cell_of(index)
		if cell != nearest.cell and world.map.is_land(index) and world.mover_at(cell) == null \
				and not WorldTravel.find_path(world.map, army, cell, world._blocked_for(army)).is_empty():
			goal = cell
			break
	world.set_destination("army_1", goal)
	for _day: int in 40:
		if not world.encounter.is_empty():
			break
		world.end_turn()
	assert_dict(world.encounter).is_not_empty()
	assert_bool(world.end_turn().ok).is_false()
	var preview: Dictionary = world.encounter["preview"]
	var settled: ActionResult = world.auto_resolve()
	assert_bool(settled.ok).is_true()
	assert_dict(world.encounter).is_empty()
	assert_str(str(settled.details["outcome"])).is_equal(str(preview["outcome"]))
	assert_array((settled.details["report"] as Dictionary)["player"] as Array).is_equal(preview["player"] as Array)
