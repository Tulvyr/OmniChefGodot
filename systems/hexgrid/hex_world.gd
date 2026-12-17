class_name HexWorld
extends RefCounted
## Where a hex battle map sits in a 3D world, and which tile a ray (a mouse click seen through
## the camera) hits. Measurements only: the rules stay in [HexMap] and the 3D scene does the
## drawing. Tiles are pointy-top, one unit from centre to corner, with the board's middle at
## (0, 0, 0): columns run along +x and rows along +z, so A1 is at the far left.
##
## How high each kind of ground stands is in data/hexgrid/hex_rules.json (BOARD_3D); it's for
## looks only and changes no rule.

const TABLE: String = "hexgrid/hex_rules"
const TILE_SIZE: float = 1.0
## How wide a figure is when you click it, from its middle.
const FIGURE_RADIUS: float = 0.45
## The directions straight out of a tile's six sides.
const SIDES: int = 6


## The size of the whole board: width along x, depth along z.
static func board_size(grid: HexGrid) -> Vector2:
	var width: float = sqrt(3.0) * TILE_SIZE
	return Vector2(width * (grid.columns + (0.5 if grid.rows > 1 else 0.0)), TILE_SIZE * (1.5 * grid.rows + 0.5))


## How high the top of a tile is.
static func height_of(map: HexMap, cell: Vector2i) -> float:
	return float(GameDataStore.shared().dict_value(TABLE, "BOARD_3D").get(map.terrain_at(cell), 0.2))


## The middle of a tile, on the ground (y = 0).
static func ground_point(grid: HexGrid, cell: Vector2i) -> Vector3:
	var flat: Vector2 = HexGrid.cell_center(cell, TILE_SIZE) - board_size(grid) * 0.5
	return Vector3(flat.x, 0.0, flat.y)


## The middle of a tile's top, where a figure stands.
static func top_point(map: HexMap, cell: Vector2i) -> Vector3:
	return ground_point(map.grid, cell) + Vector3.UP * height_of(map, cell)


## The tile a ray hits first, or [constant HexGrid.NO_CELL]. [param figures] gives the height of
## the figure standing on a tile, so that clicking a figure counts as clicking its tile.
static func pick(map: HexMap, from: Vector3, direction: Vector3, figures: Dictionary = {}) -> Vector2i:
	var best: Vector2i = HexGrid.NO_CELL
	var nearest: float = INF
	for cell: Vector2i in map.grid.all_cells():
		var base: Vector3 = ground_point(map.grid, cell)
		var top: float = height_of(map, cell)
		var hit: float = _hit_prism(from - base, direction, TILE_SIZE * sqrt(3.0) / 2.0, 0.0, top)
		if figures.has(cell):
			hit = minf(hit, _hit_prism(from - base, direction, FIGURE_RADIUS, top, top + float(figures[cell])))
		if hit < nearest:
			nearest = hit
			best = cell
	return best


## How far along a ray it enters an upright six-sided column around the y axis, or INF.
static func _hit_prism(from: Vector3, direction: Vector3, half_width: float, bottom: float, top: float) -> float:
	var enter: float = 0.0
	var leave: float = INF
	for side: int in range(SIDES + 2):
		var normal: Vector3 = Vector3.UP
		var limit: float = top
		if side < SIDES:
			normal = Vector3(cos(side * TAU / SIDES), 0.0, sin(side * TAU / SIDES))
			limit = half_width
		elif side == SIDES:
			normal = Vector3.DOWN
			limit = -bottom
		var gap: float = limit - normal.dot(from)
		var speed: float = normal.dot(direction)
		if is_zero_approx(speed):
			if gap < 0.0:
				return INF
		elif speed < 0.0:
			enter = maxf(enter, gap / speed)
		else:
			leave = minf(leave, gap / speed)
	return enter if enter <= leave else INF
