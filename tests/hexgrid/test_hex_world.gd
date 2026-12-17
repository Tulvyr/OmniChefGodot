# Where tiles sit in 3D, and which tile a ray hits (how clicks work in the 3D battle).
extends GdUnitTestSuite


func after_test() -> void:
	GameDataStore.reset_shared()


func _map() -> HexMap:
	return HexMap.new(HexGrid.party())


func test_neighbours_are_the_same_distance_apart_in_every_direction() -> void:
	var grid: HexGrid = HexGrid.party()
	for label: String in ["E6", "E7"]:
		var cell: Vector2i = grid.cell_of(label)
		for next: Vector2i in grid.neighbors(cell):
			assert_float(HexWorld.ground_point(grid, cell).distance_to(HexWorld.ground_point(grid, next))).is_equal_approx(sqrt(3.0), 0.001)


func test_the_board_is_centred_with_a1_at_the_far_left() -> void:
	var grid: HexGrid = HexGrid.party()
	var first: Vector3 = HexWorld.ground_point(grid, grid.cell_of("A1"))
	var last: Vector3 = HexWorld.ground_point(grid, grid.cell_of("L12"))
	assert_vector(first + last).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.001)
	assert_bool(first.x < 0.0 and first.z < 0.0).is_true()


func test_a_ray_straight_down_finds_every_tile() -> void:
	var map: HexMap = _map()
	for cell: Vector2i in map.grid.all_cells():
		for nudge: Vector3 in [Vector3.ZERO, Vector3(0.8, 0.0, 0.0), Vector3(0.0, 0.0, 0.9), Vector3(-0.4, 0.0, -0.7)]:
			assert_vector(HexWorld.pick(map, HexWorld.ground_point(map.grid, cell) + nudge + Vector3.UP * 20.0, Vector3.DOWN)).is_equal(cell)


func test_a_ray_past_the_board_finds_nothing() -> void:
	assert_vector(HexWorld.pick(_map(), Vector3(50.0, 20.0, 0.0), Vector3.DOWN)).is_equal(HexGrid.NO_CELL)
	assert_vector(HexWorld.pick(_map(), Vector3(0.0, 20.0, 0.0), Vector3.UP)).is_equal(HexGrid.NO_CELL)


func test_a_slanted_ray_hits_the_tall_thing_in_front() -> void:
	var map: HexMap = _map()
	var behind: Vector2i = map.grid.cell_of("E5")
	var front: Vector2i = map.grid.cell_of("E7")
	var from: Vector3 = HexWorld.top_point(map, behind) + Vector3(0.0, 3.0, 10.0)
	var direction: Vector3 = HexWorld.top_point(map, behind) - from
	assert_vector(HexWorld.pick(map, from, direction)).is_equal(behind)
	assert_vector(HexWorld.pick(map, from, direction, {front: 1.8})).is_equal(front)
	assert_bool(map.set_terrain(front, "blocking").ok).is_true()
	assert_vector(HexWorld.pick(map, from, direction)).is_equal(front)


func test_blocked_ground_stands_tallest() -> void:
	var map: HexMap = _map()
	map.set_terrain_at("B1", "rough")
	map.set_terrain_at("C1", "blocking")
	var heights: Array[float] = []
	for label: String in ["A1", "B1", "C1"]:
		heights.append(HexWorld.height_of(map, map.grid.cell_of(label)))
	assert_bool(heights[0] < heights[1] and heights[1] < heights[2]).is_true()
