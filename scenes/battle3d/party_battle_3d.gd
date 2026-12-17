extends "res://scenes/battle/party_battle.gd"
## The party battle in 3D (a prototype, next to the 2D one). It's the same screen: every panel,
## button, click and rule comes from party_battle.gd. Only these differ:
## - the board is a [BattleBoard3D] seen through a [BattleCamera] (its controls are listed there)
## - a click finds its tile by following a ray from the camera ([HexWorld])
## - names, HP bars and damage numbers are drawn over the figures, always facing you

const NAME_COLOR: Color = Color(1.0, 1.0, 1.0, 0.95)
const BAR_SIZE: Vector2 = Vector2(46.0, 5.0)
const NUMBER_TIME: float = 1.1
const CAMERA_HELP: String = "Camera: wheel zooms, right-drag turns and tilts, middle-drag or arrows slide, Q/E turn, R/F tilt, Home resets"

var board: BattleBoard3D
var camera: BattleCamera
var _numbers: Array[Dictionary] = []  # damage and healing floating up: {key, text, color, from, height}


func _build_ui() -> void:
	board = BattleBoard3D.new()
	add_child(board)
	camera = BattleCamera.new()
	board.add_child(camera)
	super()
	# Solid, so the log stays readable in front of the board.
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.13, 0.15)
	_side_panel.add_theme_stylebox_override("panel", style)
	# The arrow keys move the camera, so they mustn't walk between buttons.
	for button: Variant in _buttons.values():
		(button as Button).focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	super()
	camera.make_current()


func _process(_delta: float) -> void:
	camera.keys_enabled = not _spell_panel.visible and not _ability_panel.visible
	queue_redraw()  # names and bars follow the figures


func _redraw() -> void:
	queue_redraw()
	if battle == null or board == null:
		return
	if board.battle != battle:
		_numbers.clear()
		_hovered = HexGrid.NO_CELL
		board.point_at(_hovered)
		board.show_battle(battle, {PartyBattle.SIDE_PARTY: PARTY_COLOR, PartyBattle.SIDE_FOES: FOE_COLOR})
	_show_hp_changes(0.0)
	board.refresh(_tile_colors(), _ringed(), _ring_color, _selected_key)


func _on_event(event: Dictionary) -> void:
	super(event)
	if battle == null or board.battle != battle:
		return
	board.play(event)
	var actor: BattleUnit = battle.fighter(str(event["actor"]))
	_show_hp_changes(board.figure_of(actor).busy_time() * 0.6 if actor != null else 0.0)


## Float a number over everyone whose HP changed, once the blow that did it has landed.
func _show_hp_changes(wait: float) -> void:
	for fighter: BattleUnit in battle.units:
		var figure: BattleFigure = board.figure_of(fighter)
		var change: int = fighter.hp() - figure.last_hp
		if change == 0:
			continue
		figure.last_hp = fighter.hp()
		_numbers.append({"key": fighter.key, "text": "%+d" % change, "from": Time.get_ticks_msec() + int(wait * 1000.0),
			"color": Color(0.5, 1.0, 0.55) if change > 0 else Color(1.0, 0.45, 0.35)})
		if change < 0:
			figure.flinch(wait)


# ----- clicking -----


func _unhandled_input(event: InputEvent) -> void:
	if camera.handle(event):
		return
	if event is InputEventMouseMotion:
		if battle == null:
			return
		var over: Vector2i = _cell_at((event as InputEventMouseMotion).position)
		if over != _hovered:
			_hovered = over
			board.point_at(over)
			if mode == "spell":
				_redraw()
		return
	super(event)


func _cell_at(point: Vector2) -> Vector2i:
	var heights: Dictionary = {}
	for fighter: BattleUnit in battle.units:
		if battle.map.has_occupant(fighter.key):
			heights[battle.cell_of(fighter)] = BattleFigure.height_for(fighter)
	return HexWorld.pick(battle.map, camera.project_ray_origin(point), camera.project_ray_normal(point), heights)


## Where a tile is on the screen.
func _center(cell: Vector2i) -> Vector2:
	return camera.unproject_position(HexWorld.top_point(battle.map, cell))


# ----- drawing over the 3D view -----


func _draw_board(font: Font) -> void:
	if board.battle != battle:
		return
	draw_string(font, Vector2(MAP_ORIGIN.x, 708.0), CAMERA_HELP, HORIZONTAL_ALIGNMENT_LEFT, PANEL_LEFT - 30.0, 12, Color(1.0, 1.0, 1.0, 0.6))
	# The farthest first, so the nearest name is on top.
	var shown: Array[BattleUnit] = battle.units.filter(func(fighter: BattleUnit) -> bool: return not board.figure_of(fighter).left_board)
	shown.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return _depth(a) > _depth(b))
	for fighter: BattleUnit in shown:
		_draw_tag(font, fighter)
	var now: int = Time.get_ticks_msec()
	_numbers = _numbers.filter(func(number: Dictionary) -> bool: return now < int(number["from"]) + int(NUMBER_TIME * 1000.0))
	for number: Dictionary in _numbers:
		var age: float = (now - int(number["from"])) / (NUMBER_TIME * 1000.0)
		var fighter: BattleUnit = battle.fighter(str(number["key"]))
		if age >= 0.0 and not _is_behind(fighter):
			var at: Vector2 = _head(fighter) + Vector2(-40.0, -26.0 - 34.0 * age)
			var color: Color = Color(number["color"] as Color, 1.0 - age * age)
			_text(font, at, str(number["text"]), 80.0, 22, color)


func _depth(fighter: BattleUnit) -> float:
	return camera.global_position.distance_to(board.figure_of(fighter).global_position)


func _head_point(fighter: BattleUnit) -> Vector3:
	return board.figure_of(fighter).global_position + Vector3.UP * (BattleFigure.height_for(fighter) + 0.1)


func _is_behind(fighter: BattleUnit) -> bool:
	return camera.is_position_behind(_head_point(fighter))


func _head(fighter: BattleUnit) -> Vector2:
	return camera.unproject_position(_head_point(fighter))


## A name, an HP bar, and letters for orders (gold), a lost turn (z) and afflictions (purple dot).
func _draw_tag(font: Font, fighter: BattleUnit) -> void:
	if _is_behind(fighter):
		return
	var head: Vector2 = _head(fighter)
	var bar: Rect2 = Rect2(head + Vector2(-BAR_SIZE.x / 2.0, -8.0), BAR_SIZE)
	draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(bar.position, Vector2(BAR_SIZE.x * clampf(fighter.hp_ratio(), 0.0, 1.0), BAR_SIZE.y)),
		Color(0.35, 0.65, 1.0) if fighter.side == PartyBattle.SIDE_PARTY else Color(1.0, 0.35, 0.3))
	var title: String = fighter.display_name().trim_prefix("Goblin ")
	_text(font, head + Vector2(-60.0, -13.0), title, 120.0, 12, NAME_COLOR)
	var order: String = _order_mark(fighter)
	if not order.is_empty():
		_text(font, bar.position + Vector2(-16.0, 7.0), order, 14.0, 12, Color(1.0, 0.9, 0.3))
	if fighter.stunned:
		_text(font, bar.position + Vector2(BAR_SIZE.x + 2.0, 7.0), "z", 14.0, 14, Color.YELLOW)
	if not fighter.afflictions.is_empty():
		draw_circle(bar.position + Vector2(BAR_SIZE.x + 20.0, 2.5), 4.0, Color(0.75, 0.3, 0.95))


func _text(font: Font, at: Vector2, text: String, width: float, font_size: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 4, Color(0, 0, 0, color.a * 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
