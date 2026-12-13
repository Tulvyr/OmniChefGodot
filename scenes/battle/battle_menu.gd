extends Control
## The battle menu (the main scene for now): pick the step 3 party fight or the step 4 army
## battle. Each battle has a Menu button that comes back here.

const PARTY_SCENE: String = "res://scenes/battle/party_battle.tscn"
const ARMY_SCENE: String = "res://scenes/battle/army_battle.tscn"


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


func _open(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)
