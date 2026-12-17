class_name AbilityPanel
extends PanelContainer
## The Abilities panel of the party battle: everything the fighter's class, Exotic and ultimates
## let it do, grouped, each with its rules and why it can't be used now. It decides nothing:
## [BattleAbilities] knows the rules, and the battle screen uses the ability.

signal ability_chosen(id: String)

const DIM: Color = Color(0.68, 0.68, 0.72)
const BAD: Color = Color(1.0, 0.6, 0.5)
const GOLD: Color = Color(1.0, 0.85, 0.4)
const SIZE: Vector2 = Vector2(660.0, 540.0)

var _title: Label
var _list: VBoxContainer


func _init() -> void:
	visible = false
	custom_minimum_size = SIZE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.13, 0.98)
	style.set_border_width_all(2)
	style.border_color = GOLD
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 18)
	column.add_child(_title)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	var cancel: Button = Button.new()
	cancel.name = "CloseAbilities"
	cancel.text = "Close (Esc)"
	cancel.pressed.connect(close)
	column.add_child(cancel)


## Open it for the fighter whose turn it is.
func open(battle: PartyBattle) -> void:
	var fighter: BattleUnit = battle.current()
	var meters: String = "Surge %.0f/%.0f" % [floorf(fighter.surge), BattleRules.surge_cap(fighter)]
	if fighter.resource != null:
		meters += ", " + fighter.resource.describe(fighter.key)
	_title.text = "%s: %s" % [fighter.display_name(), meters]
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var groups: Dictionary = GameDataStore.shared().dict_value(BattleAbilities.TABLE, "GROUPS")
	var known: PackedStringArray = battle.abilities(fighter)
	for group: Variant in groups:
		var mine: Array = Array(known).filter(func(id: String) -> bool: return BattleAbilities.group_of(id) == str(group))
		if mine.is_empty():
			continue
		_text(_list, str(groups[group]), GOLD, 14)
		for id: Variant in mine:
			_add_ability(battle, str(id))
	visible = true


func _add_ability(battle: PartyBattle, id: String) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_list.add_child(row)
	var why_not: String = BattleAbilities.problem(battle, id)
	var button: Button = Button.new()
	button.name = "Use_" + id.replace(".", "_")
	button.text = BattleAbilities.name_of(id)
	button.custom_minimum_size = Vector2(150.0, 32.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	button.disabled = not why_not.is_empty()
	button.pressed.connect(_choose.bind(id))
	row.add_child(button)
	var words: VBoxContainer = VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var cost: float = BattleAbilities.surge_cost(id)
	_text(words, BattleAbilities.describe(id) + (" Costs %.0f Surge." % cost if cost > 0.0 else ""), Color.WHITE if why_not.is_empty() else DIM, 13)
	if not why_not.is_empty():
		_text(words, why_not, BAD, 12)


func _text(parent: Control, text: String, color: Color, font_size: int) -> void:
	var label: Label = Label.new()
	label.text = text
	label.modulate = color
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)


func close() -> void:
	visible = false


func _choose(id: String) -> void:
	visible = false
	ability_chosen.emit(id)
