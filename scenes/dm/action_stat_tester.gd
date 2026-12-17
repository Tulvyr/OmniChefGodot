class_name ActionStatTester
extends PanelContainer
## TESTING ONLY: sets the hero's Strength, Agility, Vitality and weapon in the real-time combat
## arena, and shows what they do. Like [LevelTester] it exists only when the game runs from the
## Godot editor, so players can't reach it. The arena makes the changed hero ([signal changed]).

## The stats wanted (name -> value) and the TEST_WEAPONS entry picked (-1 for the hero's own).
signal changed(stats: Dictionary, weapon: int)

const STATS: Array[String] = ["Strength", "Agility", "Vitality"]
const MOST: int = 100

var _sliders: Dictionary = {}
var _values: Dictionary = {}
var _weapons: OptionButton
var _summary: Label
var _filling: bool = false


static func available() -> bool:
	return LevelTester.available()


static func test_weapons() -> Array:
	return GameDataStore.shared().array_value(ActionFighter.TABLE, "TEST_WEAPONS")


func _init() -> void:
	name = "ActionStatTester"
	visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.22, 0.13, 0.06, 0.96)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	_label(column, "Testing only (never in the exported game)").modulate = Color(1.0, 0.8, 0.5)
	for stat: String in STATS:
		var row: HBoxContainer = HBoxContainer.new()
		column.add_child(row)
		_label(row, stat).custom_minimum_size = Vector2(76.0, 0.0)
		var slider: HSlider = HSlider.new()
		slider.name = stat
		slider.max_value = MOST
		slider.custom_minimum_size = Vector2(210.0, 24.0)
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(func(_value: float) -> void: _tell())
		row.add_child(slider)
		_sliders[stat] = slider
		_values[stat] = _label(row, "")
	_weapons = OptionButton.new()
	_weapons.name = "Weapon"
	_weapons.focus_mode = Control.FOCUS_NONE
	for weapon: Variant in test_weapons():
		_weapons.add_item(str((weapon as Dictionary)["name"]) + (" (two hands, no shield)" if str((weapon as Dictionary)["slot"]) == "twohand" else " and shield"))
	_weapons.item_selected.connect(func(_index: int) -> void: _tell())
	column.add_child(_weapons)
	_summary = _label(column, "")


func _label(parent: Control, text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	parent.add_child(label)
	return label


func _tell() -> void:
	if _filling:
		return
	var stats: Dictionary = {}
	for stat: String in STATS:
		stats[stat] = int((_sliders[stat] as HSlider).value)
	changed.emit(stats, _weapons.selected)


## Show a fighter's stats and what they come to.
func show_fighter(fighter: ActionFighter) -> void:
	_filling = true
	for stat: String in STATS:
		(_sliders[stat] as HSlider).value = fighter.unit.stat(stat)
		(_values[stat] as Label).text = str(fighter.unit.stat(stat))
	_filling = false
	_summary.text = "Swing speed x%.2f   Stagger x%.2f\nStamina %.0f, refills %.0f a second\nBlocking the Brute's smash costs %.0f stamina\nHP %d" % [
		fighter.swing_speed(), fighter.blow_factor("impact"), fighter.max_stamina(), fighter.stamina_regen(),
		fighter.block_cost(float(ActionFighter.attack_rules("smash")["impact"])), fighter.unit.max_hp()]
