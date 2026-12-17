class_name ActionHud
extends Control
## The bars and messages of the real-time combat test: your HP and stamina, HP over hurt or
## targeted enemies, the lock-on dot, damage numbers, the controls, and the pause and end panel.

signal resume_pressed
signal restart_pressed
signal menu_pressed

const NUMBER_TIME: float = 0.9
const CONTROLS: PackedStringArray = [
	"WASD move   |   Mouse look   |   Left click light attack   |   E or Shift+click heavy attack   |   Hold right click to block",
	"Space roll   |   Hold Shift to sprint   |   Q lock on or off   |   Wheel next target   |   Esc pause"]

var arena: Node3D
var _numbers: Array[Dictionary] = []  # {at, text, color, age, size}
var _trailing: float = 1.0
var _panel: PanelContainer
var _title: Label
var _resume: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	_panel.position = Vector2(440.0, 230.0)
	_panel.custom_minimum_size = Vector2(400.0, 0.0)
	_panel.visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.1, 0.94)
	style.set_border_width_all(2)
	style.border_color = Color(0.75, 0.62, 0.35)
	style.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 34)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_resume = _button(column, "Resume", resume_pressed)
	_button(column, "Fight again", restart_pressed)
	_button(column, "Menu", menu_pressed)


func _button(column: VBoxContainer, text: String, chosen: Signal) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0.0, 42.0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: chosen.emit())
	column.add_child(button)
	return button


func show_panel(title: String, can_resume: bool) -> void:
	_title.text = title
	_resume.visible = can_resume
	_panel.visible = true


func hide_panel() -> void:
	_panel.visible = false


func clear() -> void:
	_numbers.clear()
	_trailing = 1.0
	hide_panel()


func add_number(at: Vector3, text: String, color: Color, big: bool = false) -> void:
	_numbers.append({"at": at, "text": text, "color": color, "age": 0.0, "size": 28 if big else 20})


func _hero() -> ActionBody:
	return arena.get("hero") as ActionBody if arena != null else null


func _process(delta: float) -> void:
	for number: Dictionary in _numbers:
		number["age"] = float(number["age"]) + delta
	_numbers = _numbers.filter(func(number: Dictionary) -> bool: return float(number["age"]) < NUMBER_TIME)
	if _hero() != null:
		_trailing = maxf(_hero().fighter.unit.hp_ratio(), _trailing - delta * 0.35)
	queue_redraw()


func _draw() -> void:
	var hero: ActionBody = _hero()
	if hero == null:
		return
	var font: Font = ThemeDB.fallback_font
	var unit: BattleUnit = hero.fighter.unit
	_bar(Rect2(30.0, 28.0, 340.0, 18.0), unit.hp_ratio(), Color(0.75, 0.16, 0.16), _trailing)
	_bar(Rect2(30.0, 52.0, 280.0, 12.0), hero.fighter.stamina / hero.fighter.max_stamina(), Color(0.3, 0.7, 0.3))
	draw_string(font, Vector2(36.0, 42.0), "%d / %d" % [unit.hp(), unit.max_hp()], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	var camera: Camera3D = (arena.get("camera") as ActionCamera).view
	for enemy: ActionBody in arena.get("enemies") as Array[ActionBody]:
		if enemy.fighter.is_alive():
			_draw_enemy(font, camera, enemy, enemy == arena.get("locked"))
	for number: Dictionary in _numbers:
		if camera.is_position_behind(number["at"] as Vector3):
			continue
		var age: float = float(number["age"]) / NUMBER_TIME
		var spot: Vector2 = camera.unproject_position(number["at"] as Vector3) + Vector2(-80.0, -46.0 * age)
		_text(font, spot, str(number["text"]), 160.0, int(number["size"]), Color(number["color"] as Color, 1.0 - age * age))
	for i: int in CONTROLS.size():
		_text(font, Vector2(30.0, 682.0 + 20.0 * i), CONTROLS[i], 1220.0, 13, Color(1, 1, 1, 0.75))


func _draw_enemy(font: Font, camera: Camera3D, enemy: ActionBody, locked: bool) -> void:
	var head: Vector3 = enemy.global_position + Vector3.UP * 2.0 * enemy.size
	if camera.is_position_behind(head):
		return
	var at: Vector2 = camera.unproject_position(head)
	if locked or enemy.fighter.unit.hp() < enemy.fighter.unit.max_hp():
		_bar(Rect2(at.x - 40.0, at.y - 6.0, 80.0, 7.0), enemy.fighter.unit.hp_ratio(), Color(0.8, 0.2, 0.15))
	if locked:
		_text(font, at + Vector2(-80.0, -12.0), enemy.fighter.unit.display_name(), 160.0, 14, Color.WHITE)
		var chest: Vector2 = camera.unproject_position(enemy.global_position + Vector3.UP * enemy.size)
		draw_circle(chest, 7.0, Color(0, 0, 0, 0.5))
		draw_circle(chest, 5.0, Color.WHITE)


func _text(font: Font, at: Vector2, text: String, width: float, font_size: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 5, Color(0, 0, 0, color.a * 0.8))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


func _bar(place: Rect2, share: float, color: Color, trailing: float = 0.0) -> void:
	draw_rect(place.grow(2.0), Color(0, 0, 0, 0.65))
	if trailing > share:
		draw_rect(Rect2(place.position, Vector2(place.size.x * clampf(trailing, 0.0, 1.0), place.size.y)), Color(0.85, 0.7, 0.25))
	draw_rect(Rect2(place.position, Vector2(place.size.x * clampf(share, 0.0, 1.0), place.size.y)), color)
