extends Control
## The test menu (the main scene for now): the step 3 party fight, the step 4 army battle, or
## the step 5 world map (pick a size; Continue goes back to the world you were playing).
## Each screen has a Menu button that comes back here.

const PARTY_SCENE: String = "res://scenes/battle/party_battle.tscn"
const PARTY_3D_SCENE: String = "res://scenes/battle3d/party_battle_3d.tscn"
const ARMY_SCENE: String = "res://scenes/battle/army_battle.tscn"
const WORLD_SCENE: String = "res://scenes/world/world_map.tscn"

var _size_choice: OptionButton


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	center.add_child(column)
	var title: Label = Label.new()
	title.text = "OmniChef: test battles"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	for spec: Array in [
			["Party fight (12×12)", "Your 3 heroes against 3-5 goblins.", PARTY_SCENE],
			["Army battle (26×26)", "Your commander and 6 regiments against a goblin warband.", ARMY_SCENE]]:
		var button: Button = Button.new()
		button.name = str(spec[0]).get_slice(" ", 0) + "Button"
		button.text = str(spec[0])
		button.custom_minimum_size = Vector2(360, 54)
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(_open.bind(str(spec[2])))
		column.add_child(button)
		var note: Label = Label.new()
		note.text = str(spec[1])
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.modulate = Color(0.8, 0.8, 0.8)
		column.add_child(note)
	var trial: Button = Button.new()
	trial.name = "TrialButton"
	trial.text = "Fighter trial (level 50)"
	trial.custom_minimum_size = Vector2(360, 40)
	trial.tooltip_text = "All four Fighter Paths and a Spellshape Wizard against the Goblin King."
	trial.pressed.connect(_open.bind(PARTY_SCENE, TestFight.FIGHTER_TRIAL))
	column.add_child(trial)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for spec: Array in [["Party3DButton", "Party fight in 3D", TestFight.TABLE], ["Trial3DButton", "Fighter trial in 3D", TestFight.FIGHTER_TRIAL]]:
		var button: Button = Button.new()
		button.name = str(spec[0])
		button.text = str(spec[1])
		button.custom_minimum_size = Vector2(0, 40)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = "A prototype: the same fight and rules on a 3D board."
		button.pressed.connect(_open.bind(PARTY_3D_SCENE, str(spec[2])))
		row.add_child(button)
	_add_world_buttons(column)
	var sheet: Button = Button.new()
	sheet.name = "SheetButton"
	sheet.text = "Character sheet (test hero)"
	sheet.custom_minimum_size = Vector2(360, 40)
	sheet.pressed.connect(_open_sheet)
	column.add_child(sheet)


func _open_sheet() -> void:
	CharacterSheetSession.show_test_character(scene_file_path)
	_open(CharacterSheetSession.SCENE)


func _add_world_buttons(column: VBoxContainer) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var button: Button = Button.new()
	button.name = "WorldButton"
	button.text = "New world map"
	button.custom_minimum_size = Vector2(230, 54)
	button.add_theme_font_size_override("font_size", 20)
	button.pressed.connect(_new_world)
	row.add_child(button)
	_size_choice = OptionButton.new()
	_size_choice.custom_minimum_size = Vector2(122, 54)
	var sizes: Dictionary = GameDataStore.shared().dict_value("world/world_map", "SIZES")
	var default_size: String = GameDataStore.shared().string_value("world/world_map", "DEFAULT_SIZE")
	for size_name: Variant in sizes:
		var span: Array = sizes[size_name] as Array
		_size_choice.add_item("%s %d×%d" % [str(size_name).capitalize(), int(span[0]), int(span[1])])
		_size_choice.set_item_metadata(_size_choice.item_count - 1, str(size_name))
		if str(size_name) == default_size:
			_size_choice.select(_size_choice.item_count - 1)
	row.add_child(_size_choice)
	if WorldSession.world != null:
		var again: Button = Button.new()
		again.text = "Continue world (Day %d)" % WorldSession.world.day()
		again.custom_minimum_size = Vector2(360, 40)
		again.pressed.connect(_open.bind(WORLD_SCENE))
		column.add_child(again)
	var note: Label = Label.new()
	note.text = "Move your army and party, end the day, meet goblin warbands."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.modulate = Color(0.8, 0.8, 0.8)
	column.add_child(note)


func _new_world() -> void:
	var size_name: String = str(_size_choice.get_item_metadata(_size_choice.selected))
	var errors: Array = []
	if WorldSession.start_new(int(Time.get_unix_time_from_system()) % 1000000, size_name, errors):
		_open(WORLD_SCENE)


func _open(scene_path: String, fight: String = TestFight.TABLE) -> void:
	TestFight.chosen = fight
	get_tree().change_scene_to_file(scene_path)
