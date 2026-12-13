extends Node2D
## A debug view of the step 2 hex grid rules, not the real battle screen (that's step 3).
## Open scenes/hexgrid/hex_grid_debug.tscn and press F6 to run it.
##
## - Blue tiles: where the Hero can still move this turn. Click one to move there.
## - Click the Goblin to attack it (melee if next to it, otherwise ranged if in reach and sight).
## - Brown tiles are rough (cost 2), dark tiles are blocked.
## - Enter starts a new turn for the Hero. Space switches between the 12x12 party grid and the
##   26x26 army grid. Clicking any other tile shows its label and terrain.

const HERO: String = "Hero"
const GOBLIN: String = "Goblin"
const HERO_SPEED: int = 3
const MARGIN: float = 20.0
const COLORS: Dictionary = {
	"open": Color(0.30, 0.42, 0.30),
	"rough": Color(0.50, 0.38, 0.22),
	"blocking": Color(0.15, 0.15, 0.17),
}

var map: HexMap
var turn: HexTurn
var hex_size: float = 28.0
var status: String = ""
var _army: bool = false


func _ready() -> void:
	_build()


func _build() -> void:
	map = HexMap.new(HexGrid.army() if _army else HexGrid.party())
	for label: String in ["D4", "D5", "E7", "H3", "H4", "H5"]:
		map.set_terrain_at(label, "rough")
	for label: String in ["F5", "F6", "F7", "C9", "I8"]:
		map.set_terrain_at(label, "blocking")
	map.place_at(HERO, "party", "B6")
	map.place_at(GOBLIN, "enemy", "J6")
	_new_turn()
	status = "%s grid. Click a blue tile to move, click the Goblin to attack, Enter for a new turn, Space to switch grids." \
		% ("Army 26x26" if _army else "Party 12x12")


func _new_turn() -> void:
	turn = HexTurn.begin(HERO, HERO_SPEED)
	queue_redraw()


func _fit_size() -> void:
	var view: Vector2 = get_viewport_rect().size - Vector2(MARGIN * 2.0, MARGIN * 2.0 + 40.0)
	var by_width: float = view.x / (sqrt(3.0) * (map.grid.columns + 0.5))
	var by_height: float = view.y / (1.5 * map.grid.rows + 0.5)
	hex_size = minf(by_width, by_height)


func _center(cell: Vector2i) -> Vector2:
	return HexGrid.cell_center(cell, hex_size) + Vector2(MARGIN, MARGIN)


func _cell_at(point: Vector2) -> Vector2i:
	var best: Vector2i = HexGrid.NO_CELL
	var best_distance: float = INF
	for cell: Vector2i in map.grid.all_cells():
		var d: float = point.distance_to(_center(cell))
		if d < best_distance:
			best_distance = d
			best = cell
	return best if best_distance <= hex_size else HexGrid.NO_CELL


func _draw() -> void:
	_fit_size()
	var font: Font = ThemeDB.fallback_font
	var reach: Dictionary = turn.reachable(map)
	var targets: PackedStringArray = PackedStringArray()
	if turn.can_attack():
		targets.append_array(HexReach.targets(map, HERO, HexReach.MELEE))
		targets.append_array(HexReach.targets(map, HERO, HexReach.RANGED))
	var label_size: int = maxi(8, int(hex_size * 0.4))
	for cell: Vector2i in map.grid.all_cells():
		var center: Vector2 = _center(cell)
		var corners: PackedVector2Array = HexGrid.hex_corners(center, hex_size - 1.0)
		var fill: Color = COLORS.get(map.terrain_at(cell), Color.GRAY) as Color
		if reach.has(cell):
			fill = fill.lerp(Color(0.3, 0.5, 1.0), 0.55)
		draw_colored_polygon(corners, fill)
		var outline: PackedVector2Array = corners.duplicate()
		outline.append(corners[0])
		draw_polyline(outline, Color(0, 0, 0, 0.5), 1.0)
		draw_string(font, center + Vector2(-hex_size * 0.55, hex_size * 0.55), map.grid.label_of(cell),
			HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color(1, 1, 1, 0.55))
	for unit_id: String in map.occupant_ids():
		var center: Vector2 = _center(map.cell_of(unit_id))
		var color: Color = Color(0.3, 0.6, 1.0) if map.team_of(unit_id) == "party" else Color(0.9, 0.3, 0.25)
		draw_circle(center, hex_size * 0.45, color)
		if targets.has(unit_id):
			draw_arc(center, hex_size * 0.6, 0.0, TAU, 32, Color.YELLOW, 3.0)
		draw_string(font, center + Vector2(-hex_size * 0.2, hex_size * 0.18), unit_id.left(1),
			HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(10, int(hex_size * 0.6)), Color.WHITE)
	var info: String = "Hero movement left: %d | %s" % [turn.movement_left, "turn over (Enter for a new turn)" if turn.ended else "can attack"]
	var bottom: float = get_viewport_rect().size.y
	draw_string(font, Vector2(MARGIN, bottom - 34.0), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_string(font, Vector2(MARGIN, bottom - 12.0), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.8, 0.8))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_click(_cell_at(click.position))
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
				_new_turn()
				status = "New turn for the Hero."
			elif key.keycode == KEY_SPACE:
				_army = not _army
				_build()
			queue_redraw()


func _click(cell: Vector2i) -> void:
	if cell == HexGrid.NO_CELL:
		return
	var label: String = map.grid.label_of(cell)
	var who: String = map.occupant_at(cell)
	if who == GOBLIN:
		var kind: String = HexReach.MELEE if HexReach.can_attack(map, HERO, GOBLIN, HexReach.MELEE) else HexReach.RANGED
		var result: ActionResult = turn.attack(map, GOBLIN, kind)
		status = ("%s (%s)" % [result.message, kind]) if result.ok else result.message
	elif turn.reachable(map).has(cell):
		var moved: ActionResult = turn.move_to(map, cell)
		status = "%s Path: %s" % [moved.message, ", ".join(moved.details.get("path", PackedStringArray()) as PackedStringArray)] if moved.ok else moved.message
	else:
		var sight: String = "in sight" if HexReach.has_line_of_sight(map, map.cell_of(HERO), cell) else "out of sight"
		status = "%s: %s, %d tiles from the Hero, %s." % [label, map.terrain_at(cell), HexGrid.distance(map.cell_of(HERO), cell), sight]
	queue_redraw()
