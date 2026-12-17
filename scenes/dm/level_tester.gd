class_name LevelTester
extends PanelContainer
## TESTING ONLY: adds levels to the character on the character sheet.
##
## It exists only when the game is run from the Godot editor (F5 or F6). An exported game never
## has Godot's "editor" feature, not even a debug export, so players can't reach it.

const STEPS: Array[int] = [1, 5, 10]

var character: CharacterState


static func available() -> bool:
	return OS.has_feature("editor")


func _init() -> void:
	name = "LevelTester"
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.30, 0.16, 0.05)
	style.set_content_margin_all(6)
	add_theme_stylebox_override("panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var label: Label = Label.new()
	label.text = "Testing only (never in the exported game):"
	label.modulate = Color(1.0, 0.8, 0.5)
	row.add_child(label)
	for step: int in STEPS:
		_add_button(row, "Add%d" % step, "+%d level%s" % [step, "" if step == 1 else "s"], add_levels.bind(step))
	_add_button(row, "AddToUnlock", "To the next unlock", add_to_next_unlock)


func _add_button(row: HBoxContainer, name_: String, text: String, pressed: Callable) -> void:
	var button: Button = Button.new()
	button.name = name_
	button.text = text
	button.pressed.connect(pressed)
	row.add_child(button)


## Give the levels through the normal rules, so free points and the level cap work as in play.
func add_levels(count: int) -> ActionResult:
	if not available() or character == null:
		return ActionResult.failure("Adding levels only works when the game runs from the editor.")
	return character.level_up(count)


## Level up to the next class path tier.
func add_to_next_unlock() -> ActionResult:
	var target: int = 0
	if character != null:
		for tier: String in ClassPathCatalog.ids("tiers"):
			var opens: int = ClassPathCatalog.tier_level(tier)
			if opens > character.level and (target == 0 or opens < target):
				target = opens
	if target == 0:
		return ActionResult.failure("Every tier is already unlocked.")
	return add_levels(target - character.level)
