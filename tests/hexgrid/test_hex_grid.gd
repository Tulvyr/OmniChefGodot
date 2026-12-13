# Hex grid shape: sizes, labels, neighbours, distance and lines.
extends GdUnitTestSuite


func _labels(grid: HexGrid, cells: Array[Vector2i]) -> Array[String]:
	var result: Array[String] = []
	for cell: Vector2i in cells:
		result.append(grid.label_of(cell))
	result.sort()
	return result


func test_party_and_army_sizes_come_from_data() -> void:
	var party: HexGrid = HexGrid.party()
	assert_int(party.columns).is_equal(12)
	assert_int(party.rows).is_equal(12)
	assert_int(party.all_cells().size()).is_equal(144)
	var army: HexGrid = HexGrid.army()
	assert_int(army.columns).is_equal(26)
	assert_int(army.all_cells().size()).is_equal(676)


func test_labels_round_trip() -> void:
	var grid: HexGrid = HexGrid.army()
	for cell: Vector2i in grid.all_cells():
		assert_that(grid.cell_of(grid.label_of(cell))).is_equal(cell)
	assert_str(grid.label_of(Vector2i(0, 0))).is_equal("A1")
	assert_str(grid.label_of(Vector2i(16, 12))).is_equal("Q13")
	assert_str(grid.label_of(Vector2i(25, 25))).is_equal("Z26")
	assert_that(grid.cell_of(" q13 ")).is_equal(Vector2i(16, 12))


func test_labels_off_the_map_are_rejected() -> void:
	var party: HexGrid = HexGrid.party()
	for bad: String in ["M14", "M1", "A13", "A0", "L13", "", "A", "1A", "AA1", "A-1", "A+1", "A1.5", "?3"]:
		assert_that(party.cell_of(bad)).override_failure_message(bad).is_equal(HexGrid.NO_CELL)
		assert_str(party.label_problem(bad)).is_not_empty()
	assert_str(party.label_problem("M14")).contains("off the map")
	assert_str(party.label_problem("M14")).contains("L12")
	assert_str(party.label_problem("hello")).contains("isn't a tile label")
	assert_str(party.label_problem("L12")).is_empty()
	assert_that(HexGrid.army().cell_of("M14")).is_equal(Vector2i(12, 13))
	assert_str(party.label_of(Vector2i(12, 0))).is_empty()


func test_neighbours_follow_the_shifted_rows() -> void:
	var grid: HexGrid = HexGrid.party()
	# Row 2 is shifted right, so A1 touches A2 below it but not B2.
	assert_array(_labels(grid, grid.neighbors(grid.cell_of("A1")))).is_equal(["A2", "B1"])
	assert_array(_labels(grid, grid.neighbors(grid.cell_of("B2")))).is_equal(["A2", "B1", "B3", "C1", "C2", "C3"])
	assert_array(_labels(grid, grid.neighbors(grid.cell_of("C3")))).is_equal(["B2", "B3", "B4", "C2", "C4", "D3"])
	assert_int(grid.neighbors(grid.cell_of("L12")).size()).is_equal(2)
	for cell: Vector2i in grid.all_cells():
		for next: Vector2i in grid.neighbors(cell):
			assert_int(HexGrid.distance(cell, next)).is_equal(1)
			assert_bool(grid.neighbors(next).has(cell)).is_true()


func test_distance() -> void:
	var grid: HexGrid = HexGrid.party()
	assert_int(HexGrid.distance(grid.cell_of("A1"), grid.cell_of("A1"))).is_equal(0)
	assert_int(HexGrid.distance(grid.cell_of("A1"), grid.cell_of("B2"))).is_equal(2)
	assert_int(HexGrid.distance(grid.cell_of("A1"), grid.cell_of("L1"))).is_equal(11)
	assert_int(HexGrid.distance(grid.cell_of("A1"), grid.cell_of("A12"))).is_equal(11)
	assert_int(HexGrid.distance(grid.cell_of("A1"), grid.cell_of("L12"))).is_equal(17)
	assert_int(HexGrid.distance(grid.cell_of("L12"), grid.cell_of("A1"))).is_equal(17)


func test_cells_within_a_radius() -> void:
	var grid: HexGrid = HexGrid.army()
	var center: Vector2i = grid.cell_of("M13")
	assert_int(grid.cells_within(center, 1).size()).is_equal(7)
	assert_int(grid.cells_within(center, 4).size()).is_equal(61)
	assert_int(grid.cells_within(grid.cell_of("A1"), 1).size()).is_equal(3)


func test_axial_conversion_round_trips() -> void:
	for cell: Vector2i in HexGrid.army().all_cells():
		assert_that(HexGrid.from_axial(HexGrid.to_axial(cell))).is_equal(cell)


func test_lines_are_unbroken_and_end_at_both_cells() -> void:
	var grid: HexGrid = HexGrid.party()
	var cells: Array[Vector2i] = grid.all_cells()
	for a: Vector2i in cells:
		for b: Vector2i in [Vector2i(0, 0), Vector2i(11, 11), Vector2i(5, 7), Vector2i(10, 2)]:
			for nudge: int in [1, -1]:
				var path: Array[Vector2i] = HexGrid.line(a, b, nudge)
				assert_int(path.size()).is_equal(HexGrid.distance(a, b) + 1)
				assert_that(path[0]).is_equal(a)
				assert_that(path[path.size() - 1]).is_equal(b)
				for i: int in range(1, path.size()):
					assert_int(HexGrid.distance(path[i - 1], path[i])).is_equal(1)


func test_straight_line_along_a_row() -> void:
	var grid: HexGrid = HexGrid.party()
	assert_array(HexGrid.line(grid.cell_of("A3"), grid.cell_of("E3")).map(func(c: Vector2i) -> String: return grid.label_of(c))) \
		.is_equal(["A3", "B3", "C3", "D3", "E3"])


func test_pixel_layout_shifts_every_other_row() -> void:
	var a1: Vector2 = HexGrid.cell_center(Vector2i(0, 0), 10.0)
	var a2: Vector2 = HexGrid.cell_center(Vector2i(0, 1), 10.0)
	var b1: Vector2 = HexGrid.cell_center(Vector2i(1, 0), 10.0)
	assert_float(a2.x - a1.x).is_equal_approx(sqrt(3.0) * 5.0, 0.0001)
	assert_float(b1.x - a1.x).is_equal_approx(sqrt(3.0) * 10.0, 0.0001)
	assert_float(a2.y - a1.y).is_equal_approx(15.0, 0.0001)
	assert_int(HexGrid.hex_corners(a1, 10.0).size()).is_equal(6)
