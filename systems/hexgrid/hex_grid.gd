class_name HexGrid
extends RefCounted
## The shape of a hex battle map: its size, chess-style labels, neighbours, distance and lines.
## Rules only; terrain and units are in [HexMap].
##
## Layout: pointy-top hexes in offset rows. Every other row (rows 2, 4, 6, ... as labelled) is
## shifted half a tile to the right. Row 1 is the top row.
##
## Cells are [Vector2i] (column, row), both counted from 0: A1 is (0, 0), L12 is (11, 11).
## Labels are letter = column, number = row. For neighbours and distance the code converts to
## axial coordinates (q, r), where the six neighbours are always the same six offsets.
## See https://www.redblobgames.com/grids/hexagons/ for the maths ("odd-r" layout).

const TABLE: String = "hexgrid/hex_rules"
const LETTERS: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
## Axial offsets of the six neighbours: east, north-east, north-west, west, south-west, south-east.
const AXIAL_DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
## Marks "no cell", returned for a label that isn't on the map.
const NO_CELL: Vector2i = Vector2i(-1, -1)

var columns: int = 12
var rows: int = 12


func _init(columns_: int = 12, rows_: int = 12) -> void:
	columns = clampi(columns_, 1, LETTERS.length())
	rows = maxi(1, rows_)


## A grid of one of the sizes in data/hexgrid/hex_rules.json: "party" (12 x 12) or "army" (26 x 26).
static func named(kind: String) -> HexGrid:
	var size: Dictionary = GameDataStore.shared().dict_value(TABLE, "GRIDS").get(kind, {}) as Dictionary
	if size.is_empty():
		push_error("No grid size called \"%s\" in hex_rules.json" % kind)
		return HexGrid.new()
	return HexGrid.new(int(size["columns"]), int(size["rows"]))


static func party() -> HexGrid:
	return named("party")


static func army() -> HexGrid:
	return named("army")


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < columns and cell.y < rows


## Every cell, row by row from A1.
func all_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for row: int in rows:
		for column: int in columns:
			result.append(Vector2i(column, row))
	return result


# ----- labels -----


## "A1" for (0, 0); "" for a cell off the map.
func label_of(cell: Vector2i) -> String:
	if not in_bounds(cell):
		return ""
	return "%s%d" % [LETTERS[cell.x], cell.y + 1]


## The cell for a label such as "C7" (case and spaces ignored), or [constant NO_CELL] when the
## label is malformed or off this map (M14 on the 12 x 12 party grid).
func cell_of(label: String) -> Vector2i:
	var text: String = label.strip_edges().to_upper()
	if text.length() < 2:
		return NO_CELL
	var column: int = LETTERS.find(text[0])
	var number: String = text.substr(1)
	if column < 0 or not number.is_valid_int() or number.begins_with("+") or number.begins_with("-"):
		return NO_CELL
	var cell: Vector2i = Vector2i(column, int(number) - 1)
	return cell if in_bounds(cell) else NO_CELL


## Why [method cell_of] rejected a label, or "" if it's fine.
func label_problem(label: String) -> String:
	if cell_of(label) != NO_CELL:
		return ""
	var text: String = label.strip_edges().to_upper()
	var shape: RegEx = RegEx.create_from_string("^[A-Z][0-9]+$")
	if shape.search(text) == null:
		return "\"%s\" isn't a tile label; use a letter and a number, like C7." % label
	return "%s is off the map; this map runs from A1 to %s." % [text, label_of(Vector2i(columns - 1, rows - 1))]


# ----- coordinates -----


## Offset (column, row) to axial (q, r).
static func to_axial(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x - (cell.y - (cell.y & 1)) / 2, cell.y)


## Axial (q, r) to offset (column, row).
static func from_axial(axial: Vector2i) -> Vector2i:
	return Vector2i(axial.x + (axial.y - (axial.y & 1)) / 2, axial.y)


## Steps between two cells, ignoring terrain and units.
static func distance(a: Vector2i, b: Vector2i) -> int:
	var d: Vector2i = to_axial(a) - to_axial(b)
	return (absi(d.x) + absi(d.y) + absi(d.x + d.y)) / 2


## The neighbouring cells that are on the map, in a fixed order (east first, then
## anticlockwise).
func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var axial: Vector2i = to_axial(cell)
	for direction: Vector2i in AXIAL_DIRECTIONS:
		var next: Vector2i = from_axial(axial + direction)
		if in_bounds(next):
			result.append(next)
	return result


func are_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return distance(a, b) == 1


## Every cell on the map within [param radius] steps of [param center] (including it).
func cells_within(center: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell: Vector2i in all_cells():
		if distance(center, cell) <= radius:
			result.append(cell)
	return result


## The cells a straight line from [param a] to [param b] passes through, both ends included.
## [param nudge] (+1 or -1) decides which side wins when the line runs exactly along an edge
## between two hexes; line of sight tries both.
static func line(a: Vector2i, b: Vector2i, nudge: int = 1) -> Array[Vector2i]:
	var n: int = distance(a, b)
	var result: Array[Vector2i] = [a]
	if n == 0:
		return result
	var eps: float = 1e-6 * nudge
	var start: Vector2i = to_axial(a)
	var finish: Vector2i = to_axial(b)
	# Cube coordinates x = q, z = r, y = -q - r, nudged by unequal amounts (1, -3, 2) so every
	# kind of tie breaks the same way whichever end the line starts from.
	var ax: float = start.x + eps
	var az: float = start.y + 2.0 * eps
	var ay: float = -start.x - start.y - 3.0 * eps
	var bx: float = finish.x + eps
	var bz: float = finish.y + 2.0 * eps
	var by: float = -finish.x - finish.y - 3.0 * eps
	for i: int in range(1, n + 1):
		var t: float = float(i) / float(n)
		result.append(from_axial(_cube_round(lerpf(ax, bx, t), lerpf(ay, by, t), lerpf(az, bz, t))))
	return result


static func _cube_round(x: float, y: float, z: float) -> Vector2i:
	var rx: float = roundf(x)
	var ry: float = roundf(y)
	var rz: float = roundf(z)
	var dx: float = absf(rx - x)
	var dy: float = absf(ry - y)
	var dz: float = absf(rz - z)
	if dx > dy and dx > dz:
		rx = -ry - rz
	elif dy <= dz:
		rz = -rx - ry
	return Vector2i(int(rx), int(rz))


# ----- drawing -----


## The centre of a cell in pixels, for hexes [param size] pixels from centre to corner.
static func cell_center(cell: Vector2i, size: float) -> Vector2:
	var width: float = sqrt(3.0) * size
	return Vector2(width * (cell.x + 0.5 * (cell.y & 1)) + width / 2.0, size * 1.5 * cell.y + size)


## The six corners of a pointy-top hex around [param center].
static func hex_corners(center: Vector2, size: float) -> PackedVector2Array:
	var corners: PackedVector2Array = PackedVector2Array()
	for i: int in 6:
		var angle: float = deg_to_rad(60.0 * i - 30.0)
		corners.append(center + Vector2(cos(angle), sin(angle)) * size)
	return corners
