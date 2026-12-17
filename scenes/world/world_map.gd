extends Node2D
## The step 5 world map: your army and party, towns, goblin warbands and the land itself.
## Press F5, pick "World map" in the menu.
##
## This screen only shows [WorldState] and passes your clicks on; every rule lives in
## systems/world. How to play is in docs/EDITOR_GUIDE.md.
##
## - Drag with the right or middle mouse button (or WASD / arrow keys) to look around; the mouse
##   wheel zooms.
## - Click your army (A) or party (P) to select it. Click a hex to see the way there and how many
##   days it takes; click it again (or right-click it) to go. Tab picks your next unit.
## - End Turn (or Enter) ends the day.
## - When your army meets a warband, choose Fight (the 26×26 battle) or Auto-resolve; the panel
##   shows what auto-resolve will do before you choose.
## - F (testing aid) lifts the fog to show the whole map; press it again to bring it back.

const MENU_SCENE: String = "res://scenes/battle/battle_menu.tscn"
const BATTLE_SCENE: String = "res://scenes/battle/army_battle.tscn"
const TILE: Vector2i = Vector2i(32, 36)
const PANEL_LEFT: float = 960.0
const ZOOM_MIN: float = 0.15
const ZOOM_MAX: float = 2.5
const PAN_SPEED: float = 900.0

const BIOME_COLORS: Dictionary = {
	"forest": Color(0.33, 0.55, 0.28), "plains": Color(0.62, 0.74, 0.38), "hills": Color(0.62, 0.62, 0.38),
	"mountains": Color(0.52, 0.50, 0.47), "wetlands": Color(0.38, 0.56, 0.45), "coast": Color(0.86, 0.80, 0.56),
	"desert": Color(0.90, 0.80, 0.50), "tundra": Color(0.84, 0.88, 0.90), "volcanic": Color(0.45, 0.20, 0.16),
	"leylands": Color(0.58, 0.45, 0.78), "astral": Color(0.30, 0.27, 0.52), "primeval": Color(0.16, 0.40, 0.24),
	"ocean": Color(0.16, 0.30, 0.55), "lake": Color(0.27, 0.48, 0.76),
}
const OVERLAYS: Array[String] = ["woods", "jungle", "pine", "marsh", "hills", "mountains"]
const PLAYER_COLOR: Color = Color(0.25, 0.55, 1.0)
const HOSTILE_COLOR: Color = Color(0.9, 0.25, 0.2)

var world: WorldState
var camera: Camera2D
var _terrain: TileMapLayer
var _relief: TileMapLayer
var _features: TileMapLayer
var _fog: TileMapLayer
var _under_fog: Node2D
var _over_fog: Node2D
var _selected_id: String = ""
var _plan_cell: Vector2i = Vector2i(-1, -1)
var _plan_path: Array[Vector2i] = []
var _dragging: bool = false
var _right_press: Vector2 = Vector2.ZERO
var _hover_cell: Vector2i = Vector2i(-1, -1)
## The F key's testing aid: show the whole map.
var reveal_all: bool = false

var _date_label: Label
var _unit_label: Label
var _hex_label: Label
var _hint_label: Label
var _log: RichTextLabel
var _buttons: Dictionary = {}
var _battle_panel: PanelContainer
var _battle_title: Label
var _battle_text: Label


func _ready() -> void:
	if WorldSession.world == null:
		var errors: Array = []
		WorldSession.start_new(int(Time.get_unix_time_from_system()) % 1000000, "", errors)
	world = WorldSession.world
	_build_map()
	_build_ui()
	if world == null:
		_hint_label.text = "The world couldn't be made."
		return
	_paint_terrain()
	_paint_fog()
	var army: WorldMover = world.mover("army_1")
	_selected_id = army.id if army != null else ""
	camera.position = _center(army.cell if army != null else world.map.home_town()["cell"])
	_refresh()


# ----- building the screen -----


func _build_map() -> void:
	var tiles: TileSet = _make_tile_set()
	_terrain = _layer(tiles)
	_relief = _layer(tiles)
	_features = _layer(tiles)
	_under_fog = Node2D.new()
	_under_fog.draw.connect(_draw_places)
	add_child(_under_fog)
	_fog = _layer(tiles)
	_over_fog = Node2D.new()
	_over_fog.draw.connect(_draw_movers)
	add_child(_over_fog)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()


func _layer(tiles: TileSet) -> TileMapLayer:
	var layer: TileMapLayer = TileMapLayer.new()
	layer.tile_set = tiles
	add_child(layer)
	return layer


## One atlas drawn in code: row 0 the biomes, row 1 the overlays (woods ... mountains), row 2 fog
## (unexplored, explored but out of sight).
func _make_tile_set() -> TileSet:
	var columns: int = maxi(WorldMap.BIOMES.size(), OVERLAYS.size())
	var image: Image = Image.create(TILE.x * columns, TILE.y * 3, false, Image.FORMAT_RGBA8)
	var corners: PackedVector2Array = PackedVector2Array([Vector2(TILE.x / 2.0, 0), Vector2(TILE.x, TILE.y * 0.25),
		Vector2(TILE.x, TILE.y * 0.75), Vector2(TILE.x / 2.0, TILE.y), Vector2(0, TILE.y * 0.75), Vector2(0, TILE.y * 0.25)])
	for column: int in WorldMap.BIOMES.size():
		_fill_hex(image, Vector2i(column, 0), corners, BIOME_COLORS[WorldMap.BIOMES[column]] as Color, true)
	for column: int in OVERLAYS.size():
		_draw_overlay(image, Vector2i(column * TILE.x, TILE.y), OVERLAYS[column])
	_fill_hex(image, Vector2i(0, 2), corners, Color(0.05, 0.05, 0.07, 1.0), false)
	_fill_hex(image, Vector2i(1, 2), corners, Color(0.05, 0.05, 0.07, 0.5), false)
	var tiles: TileSet = TileSet.new()
	tiles.tile_shape = TileSet.TILE_SHAPE_HEXAGON
	tiles.tile_layout = TileSet.TILE_LAYOUT_STACKED
	tiles.tile_offset_axis = TileSet.TILE_OFFSET_AXIS_HORIZONTAL
	tiles.tile_size = TILE
	var source: TileSetAtlasSource = TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(image)
	source.texture_region_size = TILE
	for row: int in 3:
		for column: int in columns:
			source.create_tile(Vector2i(column, row))
	tiles.add_source(source, 0)
	return tiles


func _fill_hex(image: Image, slot: Vector2i, corners: PackedVector2Array, color: Color, outline: bool) -> void:
	for y: int in TILE.y:
		for x: int in TILE.x:
			var point: Vector2 = Vector2(x + 0.5, y + 0.5)
			if not Geometry2D.is_point_in_polygon(point, corners):
				continue
			var shade: Color = color
			if outline and not Geometry2D.is_point_in_polygon(point, _shrink(corners, 1.2)):
				shade = color.darkened(0.18)
			image.set_pixel(slot.x * TILE.x + x, slot.y * TILE.y + y, shade)


func _shrink(corners: PackedVector2Array, by: float) -> PackedVector2Array:
	var middle: Vector2 = Vector2(TILE.x / 2.0, TILE.y / 2.0)
	var result: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in corners:
		result.append(middle + (corner - middle) * (1.0 - by / (TILE.x / 2.0)))
	return result


## Small pictures on top of the biome colour: trees, marsh reeds, hills, a peak.
func _draw_overlay(image: Image, origin: Vector2i, kind: String) -> void:
	var tree: Color = Color(0.10, 0.32, 0.12)
	match kind:
		"woods", "jungle", "pine":
			var color: Color = tree if kind == "woods" else (Color(0.05, 0.42, 0.18) if kind == "jungle" else Color(0.08, 0.25, 0.20))
			var narrow: bool = kind == "pine"
			for spot: Vector2i in [Vector2i(9, 12), Vector2i(20, 10), Vector2i(14, 21), Vector2i(23, 22)]:
				_triangle(image, origin + spot, 4 if narrow else 6, 9, color)
		"marsh":
			for row: int in [12, 18, 24]:
				for x: int in range(7, 25, 2):
					image.set_pixel(origin.x + x, origin.y + row + (1 if x % 4 == 1 else 0), Color(0.2, 0.35, 0.55))
		"hills":
			for spot: Vector2i in [Vector2i(10, 22), Vector2i(21, 20)]:
				for x: int in range(-6, 7):
					var y: int = roundi(sqrt(maxf(0.0, 36.0 - x * x)) * 0.8)
					image.set_pixel(origin.x + spot.x + x, origin.y + spot.y - y, Color(0.38, 0.32, 0.18))
		"mountains":
			_triangle(image, origin + Vector2i(16, 8), 22, 20, Color(0.36, 0.33, 0.31))
			_triangle(image, origin + Vector2i(16, 8), 7, 6, Color(0.95, 0.95, 0.97))


## A filled triangle with its tip at [param tip], [param width] wide and [param tall] high.
func _triangle(image: Image, tip: Vector2i, width: int, tall: int, color: Color) -> void:
	for dy: int in tall:
		var half: int = int(width / 2.0 * dy / float(tall))
		for dx: int in range(-half, half + 1):
			image.set_pixel(tip.x + dx, tip.y + dy, color)


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var top: PanelContainer = PanelContainer.new()
	top.add_theme_stylebox_override("panel", _solid(Color(0.12, 0.12, 0.14)))
	top.position = Vector2.ZERO
	top.size = Vector2(PANEL_LEFT, 40.0)
	layer.add_child(top)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	top.add_child(bar)
	_date_label = _label(bar, 17)
	_date_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for spec: Array in [["heroes", "Heroes (C)"], ["next", "Next unit (Tab)"], ["end", "End Turn (Enter)"], ["menu", "Menu"]]:
		var button: Button = Button.new()
		button.text = str(spec[1])
		button.pressed.connect(_on_button.bind(str(spec[0])))
		bar.add_child(button)
		_buttons[str(spec[0])] = button
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _solid(Color(0.12, 0.12, 0.14)))
	panel.position = Vector2(PANEL_LEFT, 0.0)
	panel.size = Vector2(1280.0 - PANEL_LEFT, 720.0)
	layer.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	_unit_label = _label(column, 14)
	_unit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unit_label.custom_minimum_size = Vector2(300, 110)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	for spec: Array in [["go", "Go"], ["home", "Go home"], ["stop", "Stop"]]:
		var button: Button = Button.new()
		button.text = str(spec[1])
		button.custom_minimum_size = Vector2(96, 30)
		button.pressed.connect(_on_button.bind(str(spec[0])))
		row.add_child(button)
		_buttons[str(spec[0])] = button
	_hint_label = _label(column, 13)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size = Vector2(300, 60)
	_hint_label.modulate = Color(1.0, 0.92, 0.6)
	_hex_label = _label(column, 13)
	_hex_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hex_label.custom_minimum_size = Vector2(300, 60)
	_label(column, 14).text = "What happened"
	_log = RichTextLabel.new()
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 12)
	column.add_child(_log)
	_build_battle_panel(layer)


func _build_battle_panel(layer: CanvasLayer) -> void:
	_battle_panel = PanelContainer.new()
	_battle_panel.position = Vector2(150.0, 90.0)
	_battle_panel.custom_minimum_size = Vector2(660.0, 0.0)
	_battle_panel.visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.97)
	style.set_border_width_all(2)
	style.border_color = Color(1.0, 0.5, 0.35)
	style.set_content_margin_all(16)
	_battle_panel.add_theme_stylebox_override("panel", style)
	layer.add_child(_battle_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_battle_panel.add_child(column)
	_battle_title = _label(column, 24)
	_battle_text = _label(column, 13)
	_battle_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_battle_text.custom_minimum_size = Vector2(620, 0)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	for spec: Array in [["fight", "Fight (play the 26×26 battle)"], ["auto", "Auto-resolve (exactly this result)"]]:
		var button: Button = Button.new()
		button.text = str(spec[1])
		button.custom_minimum_size = Vector2(0, 44)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_button.bind(str(spec[0])))
		row.add_child(button)
		_buttons[str(spec[0])] = button


func _solid(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_content_margin_all(8)
	return style


func _label(parent: Control, font_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


# ----- painting the map -----


func _paint_terrain() -> void:
	var map: WorldMap = world.map
	for index: int in map.count():
		var cell: Vector2i = map.cell_of(index)
		_terrain.set_cell(cell, 0, Vector2i(map.biome[index], 0))
		if map.relief[index] == WorldMap.RELIEF_HILLS and map.feature[index] == 0:
			_relief.set_cell(cell, 0, Vector2i(OVERLAYS.find("hills"), 1))
		elif map.relief[index] == WorldMap.RELIEF_MOUNTAINS:
			_relief.set_cell(cell, 0, Vector2i(OVERLAYS.find("mountains"), 1))
		if map.feature[index] != 0:
			_features.set_cell(cell, 0, Vector2i(OVERLAYS.find(map.feature_name(index)), 1))


func _paint_fog() -> void:
	var map: WorldMap = world.map
	for index: int in map.count():
		var cell: Vector2i = map.cell_of(index)
		if world.fog.visible[index] == 1 or reveal_all:
			_fog.erase_cell(cell)
		elif world.fog.explored[index] == 1:
			_fog.set_cell(cell, 0, Vector2i(1, 2))
		else:
			_fog.set_cell(cell, 0, Vector2i(0, 2))


func _center(cell: Vector2i) -> Vector2:
	return _terrain.map_to_local(cell)


func _cell_at(point: Vector2) -> Vector2i:
	return _terrain.local_to_map(_terrain.to_local(point))


## Rivers, towns and places (drawn under the fog, so unexplored ones stay hidden).
func _draw_places() -> void:
	var map: WorldMap = world.map
	var font: Font = ThemeDB.fallback_font
	for index: int in map.count():
		if map.river_to[index] >= 0:
			_under_fog.draw_line(_center(map.cell_of(index)), _center(map.cell_of(map.river_to[index])), Color(0.25, 0.5, 0.95), 4.0)
	for site: Dictionary in map.sites:
		var at: Vector2 = _center(site["cell"])
		var color: Color = {"hostile_camp": Color(0.75, 0.2, 0.15), "ruins": Color(0.6, 0.6, 0.55),
			"dungeon": Color(0.35, 0.2, 0.45), "landmark": Color(0.95, 0.8, 0.3)}.get(site["kind"], Color.WHITE)
		_under_fog.draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), color)
		_under_fog.draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), Color.BLACK, false, 1.0)
	for town: Dictionary in map.towns:
		var at: Vector2 = _center(town["cell"])
		var mine: bool = str(town["faction"]) == "player"
		_under_fog.draw_circle(at, 11.0, PLAYER_COLOR if mine else Color(0.85, 0.75, 0.55))
		_under_fog.draw_arc(at, 11.0, 0.0, TAU, 20, Color.BLACK, 2.0)
		_under_fog.draw_rect(Rect2(at - Vector2(5, 3), Vector2(10, 7)), Color(0.25, 0.18, 0.12))
		_under_fog.draw_string(font, at + Vector2(-60, -15), str(town["name"]), HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color.WHITE)


## Your army and party, warbands you can see, the selected unit and its way.
func _draw_movers() -> void:
	var font: Font = ThemeDB.fallback_font
	var selected: WorldMover = world.mover(_selected_id)
	var way: Array[Vector2i] = _plan_path if not _plan_path.is_empty() else (selected.path if selected != null else [] as Array[Vector2i])
	if selected != null and not way.is_empty():
		var previous: Vector2 = _center(selected.cell)
		for cell: Vector2i in way:
			_over_fog.draw_line(previous, _center(cell), Color(1, 1, 1, 0.7), 2.0)
			_over_fog.draw_circle(_center(cell), 3.0, Color.WHITE)
			previous = _center(cell)
		_over_fog.draw_arc(_center(way[way.size() - 1]), 12.0, 0.0, TAU, 20, Color(1.0, 0.95, 0.4), 2.5)
	for each: WorldMover in world.movers:
		if not each.is_player() and not reveal_all and not world.fog.is_visible(world.map, each.cell):
			continue
		var at: Vector2 = _center(each.cell)
		var color: Color = PLAYER_COLOR if each.is_player() else HOSTILE_COLOR
		if each.id == _selected_id:
			_over_fog.draw_circle(at, 15.0, Color(1.0, 0.95, 0.4, 0.6))
		_over_fog.draw_circle(at, 11.0, color)
		_over_fog.draw_arc(at, 11.0, 0.0, TAU, 20, Color.BLACK, 2.0)
		var letter: String = "W" if not each.is_player() else ("A" if each.is_army() else "P")
		_over_fog.draw_string(font, at + Vector2(-8, 5), letter, HORIZONTAL_ALIGNMENT_CENTER, 16, 14, Color.WHITE)
		if each.resting_days > 0:
			_over_fog.draw_string(font, at + Vector2(8, -8), "%d" % each.resting_days, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.YELLOW)


# ----- showing the state -----


func _refresh() -> void:
	_under_fog.queue_redraw()
	_over_fog.queue_redraw()
	_date_label.text = "Year %d, Day %d" % [world.clock.year(), world.clock.day_of_year()]
	var selected: WorldMover = world.mover(_selected_id)
	if selected == null:
		_unit_label.text = "Click your army (A) or party (P)."
	else:
		var lines: PackedStringArray = PackedStringArray([selected.summary()])
		lines.append("Movement today: %d of %d" % [selected.movement_left, selected.max_points()])
		if selected.resting_days > 0:
			lines.append("Crossing a mountain: %d more day%s" % [selected.resting_days, "" if selected.resting_days == 1 else "s"])
		if not selected.path.is_empty():
			lines.append("On the way: %d day%s left" % [WorldTravel.days_needed(world.map, selected, selected.path),
				"" if WorldTravel.days_needed(world.map, selected, selected.path) == 1 else "s"])
		if selected.is_army():
			if selected.army.commander() != null:
				lines.append("Commander: %s (Leadership %d)" % [selected.army.commander().name, selected.army.leadership()])
			if selected.army.can_only_march_home():
				lines.append("No hero left: it can only march home.")
		lines.append("On: " + world.map.describe(world.map.index_of(selected.cell)))
		_unit_label.text = "\n".join(lines)
	_log.clear()
	var start: int = maxi(0, world.messages.size() - 12)
	for line: String in world.messages.slice(start):
		_log.add_text(line + "\n")
	_show_battle()


func _show_battle() -> void:
	_battle_panel.visible = not world.encounter.is_empty()
	(_buttons["end"] as Button).disabled = _battle_panel.visible
	if not _battle_panel.visible:
		return
	var player: WorldMover = world.mover(str(world.encounter["player"]))
	var enemy: WorldMover = world.mover(str(world.encounter["enemy"]))
	var preview: Dictionary = world.encounter["preview"]
	_battle_title.text = "%s meets %s!" % [player.name, enemy.name]
	var lines: PackedStringArray = PackedStringArray()
	lines.append("If you auto-resolve: %s after %d rounds. This is the battle that will be fought." % [str(preview["summary"]), int(preview["rounds"])])
	lines.append("")
	lines.append("Your army:")
	for line: Variant in preview["player"] as Array:
		lines.append("    " + str(line))
	lines.append("")
	lines.append("%s:" % enemy.name)
	for line: Variant in preview["enemy"] as Array:
		lines.append("    " + str(line))
	lines.append("")
	lines.append("Or Fight it yourself on the 26×26 field (the same field; you play your side).")
	_battle_text.text = "\n".join(lines)


# ----- input -----


func _on_button(which: String) -> void:
	var selected: WorldMover = world.mover(_selected_id) if world != null else null
	match which:
		"menu":
			get_tree().change_scene_to_file(MENU_SCENE)
			return
		"heroes":
			if world.encounter.is_empty():
				CharacterSheetSession.show_characters(world.player_heroes(), scene_file_path)
				get_tree().change_scene_to_file(CharacterSheetSession.SCENE)
				return
			_hint_label.text = "Settle the battle first."
		"end":
			var ended: ActionResult = world.end_turn()
			if not ended.ok:
				_hint_label.text = ended.message
			_plan_path.clear()
			_paint_fog()
		"next":
			var mine: Array[WorldMover] = world.player_movers()
			if not mine.is_empty():
				var at: int = mine.find(selected)
				selected = mine[(at + 1) % mine.size()]
				_selected_id = selected.id
				camera.position = _center(selected.cell)
				_plan_path.clear()
		"go":
			if selected != null and _plan_cell != Vector2i(-1, -1):
				_go(selected, _plan_cell)
		"home":
			if selected != null:
				_go(selected, selected.home_cell)
		"stop":
			if selected != null:
				world.stop(selected.id)
				_plan_path.clear()
		"fight":
			if WorldSession.fight():
				get_tree().change_scene_to_file(BATTLE_SCENE)
				return
		"auto":
			var settled: ActionResult = world.auto_resolve()
			_hint_label.text = settled.message
			_paint_fog()
	_refresh()


func _go(walker: WorldMover, cell: Vector2i) -> void:
	var sent: ActionResult = world.set_destination(walker.id, cell)
	_hint_label.text = sent.message
	_plan_path.clear()
	_plan_cell = Vector2i(-1, -1)
	_paint_fog()


func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo:
			if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
				if world.encounter.is_empty():
					_on_button("end")
			elif key.keycode == KEY_C:
				_on_button("heroes")
			elif key.keycode == KEY_TAB:
				_on_button("next")
			elif key.keycode == KEY_F:
				reveal_all = not reveal_all
				_paint_fog()
				_hint_label.text = "Showing the whole map (testing aid). F hides it again." if reveal_all else "Fog of war is back."
				_refresh()
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if _dragging:
			camera.position -= motion.relative / camera.zoom
		var cell: Vector2i = _cell_at(get_global_mouse_position())
		if cell != _hover_cell:
			_hover_cell = cell
			_show_hex(cell)
		return
	if not (event is InputEventMouseButton):
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click.button_index == MOUSE_BUTTON_WHEEL_UP or click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if click.pressed:
			var factor: float = 1.15 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
			var before: Vector2 = get_global_mouse_position()
			camera.zoom = Vector2.ONE * clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
			camera.position += before - get_global_mouse_position()
		return
	if click.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = click.pressed
		return
	if click.button_index == MOUSE_BUTTON_RIGHT:
		if click.pressed:
			_dragging = true
			_right_press = click.position
		else:
			_dragging = false
			if click.position.distance_to(_right_press) < 6.0:
				var selected: WorldMover = world.mover(_selected_id)
				var target: Vector2i = _cell_at(get_global_mouse_position())
				if selected != null and world.map.in_bounds(target):
					_go(selected, target)
					_refresh()
		return
	if click.button_index != MOUSE_BUTTON_LEFT or not click.pressed or not world.encounter.is_empty():
		return
	_click_cell(_cell_at(get_global_mouse_position()))


## Left click: select one of yours, or plan a way to the hex (a second click on it goes).
func _click_cell(cell: Vector2i) -> void:
	if not world.map.in_bounds(cell):
		return
	var who: WorldMover = world.mover_at(cell)
	if who != null and who.is_player():
		_selected_id = who.id
		_plan_path.clear()
		_plan_cell = Vector2i(-1, -1)
		_hint_label.text = "%s selected. Click a hex to see the way there." % who.name
		_refresh()
		return
	var selected: WorldMover = world.mover(_selected_id)
	if selected == null:
		return
	if cell == _plan_cell:
		_go(selected, cell)
		_refresh()
		return
	_plan_cell = cell
	_plan_path = WorldTravel.find_path(world.map, selected, cell, world._blocked_for(selected))
	if _plan_path.is_empty():
		_hint_label.text = "%s can't get there." % selected.name
	else:
		var days: int = WorldTravel.days_needed(world.map, selected, _plan_path)
		_hint_label.text = "%d hex%s, %d day%s. Click it again (or Go, or right-click) to set off." % [_plan_path.size(),
			"" if _plan_path.size() == 1 else "es", days, "" if days == 1 else "s"]
	_refresh()


func _show_hex(cell: Vector2i) -> void:
	if not world.map.in_bounds(cell):
		_hex_label.text = ""
		return
	if not world.fog.is_explored(world.map, cell) and not reveal_all:
		_hex_label.text = "Unexplored (%d, %d)" % [cell.x, cell.y]
		return
	var index: int = world.map.index_of(cell)
	var lines: PackedStringArray = PackedStringArray([world.map.describe(index)])
	var town: Dictionary = world.map.town_at(index)
	if not town.is_empty():
		lines.append("Town: %s (%s)" % [town["name"], "yours" if str(town["faction"]) == "player" else str(town["faction"])])
	var site: Dictionary = world.map.site_at(index)
	if not site.is_empty():
		lines.append("%s: %s" % [str(site["kind"]).replace("_", " ").capitalize(), site["name"]])
	var who: WorldMover = world.mover_at(cell)
	if who != null and (who.is_player() or world.fog.is_visible(world.map, cell)):
		lines.append(who.summary())
	var selected: WorldMover = world.mover(_selected_id)
	if selected != null and (world.map.is_land(index) or selected.flies()):
		var price: int = WorldTravel.cost(world.map, selected, index)
		if price == WorldTravel.MOUNTAIN:
			lines.append("Mountain: ends the day, then %d more day%s" % [WorldTravel.mountain_days(selected), "" if WorldTravel.mountain_days(selected) == 1 else "s"])
		elif price > 0:
			lines.append("Costs %d movement" % price)
	_hex_label.text = "\n".join(lines)


func _process(delta: float) -> void:
	if camera == null:
		return
	var pan: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan.y += 1
	if pan != Vector2.ZERO:
		camera.position += pan.normalized() * PAN_SPEED * delta / camera.zoom.x
