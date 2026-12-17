class_name HexShapes
extends RefCounted
## The area shapes abilities use on a [HexGrid]: a radius, a straight line and a cone. They only
## list tiles; who stands there and what blocks the way is the battle's business.


## Every tile within [param radius] of [param center], itself included.
static func radius(grid: HexGrid, center: Vector2i, size: int) -> Array[Vector2i]:
	return grid.cells_within(center, size)


## The [param length] tiles in a straight line from [param from] through [param toward], starting
## next to [param from].
static func line(grid: HexGrid, from: Vector2i, toward: Vector2i, length: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var gap: int = HexGrid.distance(from, toward)
	if gap == 0:
		return result
	# Aim far enough past the target in the same direction, then keep the first tiles.
	var start: Vector2i = HexGrid.to_axial(from)
	var step: Vector2i = HexGrid.to_axial(toward) - start
	var far: Vector2i = HexGrid.from_axial(start + step * ceili(float(length) / gap))
	for cell: Vector2i in HexGrid.line(from, far):
		if cell != from and HexGrid.distance(from, cell) <= length and grid.in_bounds(cell):
			result.append(cell)
	return result


## A wedge of [param length] tiles from [param from] toward [param toward]: one tile wide next to
## it, then three.
static func cone(grid: HexGrid, from: Vector2i, toward: Vector2i, length: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if from == toward:
		return result
	var origin: Vector2 = HexGrid.cell_center(from, 1.0)
	var aim: Vector2 = HexGrid.cell_center(toward, 1.0) - origin
	for cell: Vector2i in grid.cells_within(from, length):
		if cell != from and absf(aim.angle_to(HexGrid.cell_center(cell, 1.0) - origin)) <= deg_to_rad(31.0):
			result.append(cell)
	return result
