extends Node3D
## "Gear test (3D model)" from the test menu: the test hero's 3D model, with buttons to put on
## and take off the gear in data/rpg/gear_models.json (GEAR_TEST_ITEMS). It uses the same hero as
## the character sheet, so what you wear here shows on the sheet too.
## Drag with the left mouse button to turn the camera; the wheel zooms.

const MENU_SCENE: String = "res://scenes/battle/battle_menu.tscn"

var character: CharacterState = null
var model: CharacterModel = null
var camera: Camera3D = null
var status_label: Label = null
var _item_buttons: Dictionary = {}  # item name -> Button
var _yaw: float = 0.6
var _distance: float = 3.2


func _ready() -> void:
	CharacterSheetSession.show_test_character(scene_file_path)
	if not CharacterSheetSession.characters.is_empty():
		character = CharacterSheetSession.characters[0]
	_give_test_items()
	_build_world()
	model = CharacterModel.new()
	model.name = "CharacterModel"
	add_child(model)
	model.show_gear(character)
	model.play("Walking")
	_build_ui()
	if character != null:
		character.stats_changed.connect(_update_ui)
	_update_ui()


func _exit_tree() -> void:
	if character != null and character.stats_changed.is_connected(_update_ui):
		character.stats_changed.disconnect(_update_ui)


## Put on the item if it's in the bag, or take it off if it's worn.
func toggle_item(item_name: String) -> ActionResult:
	if character == null:
		return ActionResult.failure("No test hero.")
	var result: ActionResult
	if _worn_slot(item_name).is_empty():
		result = character.equip(item_name)
	else:
		result = character.unequip(item_name)
	status_label.text = result.message
	return result


func _process(_delta: float) -> void:
	camera.position = Vector3(sin(_yaw), 0.0, cos(_yaw)) * _distance + Vector3(0.0, 1.2, 0.0)
	camera.look_at(Vector3(0.0, 1.0, 0.0))


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		_yaw -= motion.relative.x * 0.01
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(1.2, _distance - 0.2)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(8.0, _distance + 0.2)


func _give_test_items() -> void:
	if character == null:
		return
	for fields: Variant in GameDataStore.shared().array_value(CharacterModel.TABLE, "GEAR_TEST_ITEMS"):
		var spec: Dictionary = fields as Dictionary
		var item_name: String = str(spec.get("name", ""))
		if character.find_inventory_item(item_name) != null or not _worn_slot(item_name).is_empty():
			continue
		var errors: Array[String] = []
		var item: ItemState = ItemState.create(spec, errors)
		if item == null:
			push_warning("Gear test item %s: %s" % [item_name, ", ".join(errors)])
			continue
		character.add_item(item)


func _worn_slot(item_name: String) -> String:
	if character == null:
		return ""
	for slot: Variant in character.equipped:
		var worn: ItemState = character.equipped[slot] as ItemState
		if worn != null and worn.name == item_name:
			return str(slot)
	return ""


func _build_world() -> void:
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.22, 0.24, 0.28)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.35, 0.35, 0.4)
	add_child(world)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	add_child(sun)
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(8.0, 8.0)
	ground.mesh = plane
	var ground_material: StandardMaterial3D = StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.35, 0.37, 0.35)
	ground.material_override = ground_material
	add_child(ground)
	camera = Camera3D.new()
	camera.fov = 45.0
	add_child(camera)


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var column: VBoxContainer = VBoxContainer.new()
	column.position = Vector2(16.0, 16.0)
	column.custom_minimum_size = Vector2(280.0, 0.0)
	column.add_theme_constant_override("separation", 6)
	layer.add_child(column)
	var title: Label = Label.new()
	title.text = "Gear test"
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)
	var worn_label: Label = Label.new()
	worn_label.name = "WornLabel"
	column.add_child(worn_label)
	for fields: Variant in GameDataStore.shared().array_value(CharacterModel.TABLE, "GEAR_TEST_ITEMS"):
		var item_name: String = str((fields as Dictionary).get("name", ""))
		var item_button: Button = Button.new()
		item_button.name = item_name.replace(" ", "") + "Button"
		item_button.pressed.connect(toggle_item.bind(item_name))
		column.add_child(item_button)
		_item_buttons[item_name] = item_button
	column.add_child(HSeparator.new())
	var moves: HBoxContainer = HBoxContainer.new()
	column.add_child(moves)
	for spec: Array in [["Walk", "Walking"], ["Run", "Running"]]:
		var move_button: Button = Button.new()
		move_button.text = str(spec[0])
		move_button.pressed.connect(model.play.bind(str(spec[1])))
		moves.add_child(move_button)
	var stop: Button = Button.new()
	stop.text = "Stop"
	stop.pressed.connect(func() -> void: model.animations.stop())
	moves.add_child(stop)
	var sheet: Button = Button.new()
	sheet.name = "SheetButton"
	sheet.text = "Character sheet"
	sheet.pressed.connect(func() -> void:
		CharacterSheetSession.show_test_character(scene_file_path)
		get_tree().change_scene_to_file(CharacterSheetSession.SCENE))
	column.add_child(sheet)
	var back: Button = Button.new()
	back.name = "MenuButton"
	back.text = "Menu"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	column.add_child(back)
	status_label = Label.new()
	status_label.name = "StatusLabel"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size = Vector2(280.0, 0.0)
	column.add_child(status_label)
	var help: Label = Label.new()
	help.text = "Drag to turn the camera, wheel to zoom."
	help.modulate = Color(0.8, 0.8, 0.8)
	column.add_child(help)


func _update_ui() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for slot: String in ["helmet", "chest", "gloves", "belt", "pants", "shoes", "back"]:
		var worn: ItemState = (character.equipped.get(slot) as ItemState) if character != null else null
		if worn != null:
			var shown: String = "" if not CharacterModel.model_path(worn.name).is_empty() else " (no model yet)"
			lines.append("%s: %s%s" % [slot.capitalize(), worn.name, shown])
	var worn_label: Label = find_child("WornLabel", true, false) as Label
	worn_label.text = "Wearing:\n" + ("\n".join(lines) if not lines.is_empty() else "nothing")
	for item_name: String in _item_buttons.keys():
		var item_button: Button = _item_buttons[item_name] as Button
		item_button.text = ("Take off " if not _worn_slot(item_name).is_empty() else "Put on ") + item_name
