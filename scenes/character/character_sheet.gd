extends Control
## The character sheet: stats, HP and mana, level, gear, skills, True Words and the class path.
##
## It only shows a [CharacterState] and passes choices on; the rules live in systems/character.
## [CharacterSheetSession] says whom it shows and where Back goes. Esc goes back too.
##
## - Free points: + sets points aside, Confirm spends them, Undo takes them back.
## - Class path: an open tier has a Choose button, which lists the options. A choice is final.
## - The Testing only bar ([LevelTester]) exists only when the game runs from the editor.

const PANEL_COLOR: Color = Color(0.12, 0.12, 0.14)
const DIM: Color = Color(0.62, 0.62, 0.66)
const GOLD: Color = Color(1.0, 0.86, 0.45)
const GOOD: Color = Color(0.55, 0.9, 0.55)
const BADGE_COLORS: Dictionary = {
	"Common": Color(0.80, 0.80, 0.80), "Uncommon": Color(0.40, 0.85, 0.40), "Rare": Color(0.40, 0.62, 1.0),
	"Epic": Color(0.75, 0.48, 1.0), "Exotic": Color(0.25, 0.88, 0.85), "Pearlescent": Color(0.95, 0.80, 0.92),
	"Legendary": Color(1.0, 0.62, 0.20), "Artifact": Color(0.92, 0.80, 0.50), "Mythic": Color(1.0, 0.42, 0.42),
	"Transcendent": Color(0.62, 0.80, 1.0), "Divine": Color(1.0, 0.95, 0.65),
}
const SLOT_NAMES: Dictionary = {
	"onehand": "One hand", "offhand": "Offhand", "twohand": "Two hands", "ring1": "Ring 1", "ring2": "Ring 2",
}

var character: CharacterState
## Whether the testing bar is added. Only ever true when the game runs from the editor.
var testing_tools: bool = LevelTester.available()
## Stat -> free points set aside but not spent yet.
var pending: Dictionary = {}

var _tabs: HBoxContainer
var _header: Label
var _message: Label
var _left: VBoxContainer
var _middle: VBoxContainer
var _right: VBoxContainer
var _tester: LevelTester
var _picker: ColorRect
var _picker_tier: String = ""
var _picker_choice: String = ""
var _picker_details: Label
var _picker_confirm: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if CharacterSheetSession.characters.is_empty():
		CharacterSheetSession.show_test_character()
	_build_ui()
	if CharacterSheetSession.characters.is_empty():
		_message.text = "There's no character to show."
		return
	show_character(CharacterSheetSession.characters[0])


func _exit_tree() -> void:
	_watch(null)


func show_character(shown: CharacterState) -> void:
	_watch(shown)
	pending.clear()
	_close_picker()
	_message.text = ""
	if _tester != null:
		_tester.character = shown
	_refresh()


## Follow one character's changes, and stop following the last one.
func _watch(shown: CharacterState) -> void:
	if character != null and character.stats_changed.is_connected(_refresh):
		character.stats_changed.disconnect(_refresh)
	character = shown
	if character != null:
		character.stats_changed.connect(_refresh)


# ----- building the screen -----


func _build_ui() -> void:
	var back: ColorRect = ColorRect.new()
	back.color = Color(0.07, 0.07, 0.09)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var page: VBoxContainer = VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.add_theme_constant_override("separation", 6)
	add_child(page)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	page.add_child(_panel(top))
	_header = _label(top, "", 20)
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tabs = HBoxContainer.new()
	top.add_child(_tabs)
	var leave: Button = Button.new()
	leave.name = "BackButton"
	leave.text = "Back (Esc)"
	leave.pressed.connect(_go_back)
	top.add_child(leave)
	if testing_tools:
		_tester = LevelTester.new()
		page.add_child(_tester)
	_message = _label(page, "", 14, GOLD)
	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 6)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	_left = _column(columns, 0.8)
	_middle = _column(columns, 1.0)
	_right = _column(columns, 1.5)


## One scrolling column of the page.
func _column(parent: Control, share: float) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 3)
	scroll.add_child(column)
	var panel: PanelContainer = _panel(scroll)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = share
	parent.add_child(panel)
	return column


func _panel(content: Control, color: Color = PANEL_COLOR) -> PanelContainer:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_content_margin_all(8)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(content)
	return panel


func _label(parent: Control, text: String, font_size: int = 14, color: Color = Color.WHITE) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


## A label that wraps over several lines.
func _text(parent: Control, text: String, color: Color = DIM, font_size: int = 12) -> Label:
	var label: Label = _label(parent, text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _heading(parent: Control, text: String) -> void:
	_label(parent, text, 16, GOLD)


func _bar(parent: Control, text: String, value: int, most: int, color: Color) -> void:
	var bar: ProgressBar = ProgressBar.new()
	bar.max_value = maxi(1, most)
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 22)
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	var label: Label = _label(bar, text, 13)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _clear(parent: Control) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


# ----- showing the character -----


func _refresh() -> void:
	_clear(_tabs)
	if CharacterSheetSession.characters.size() > 1:
		for each: CharacterState in CharacterSheetSession.characters:
			var tab: Button = Button.new()
			tab.text = each.name
			tab.toggle_mode = true
			tab.set_pressed_no_signal(each == character)
			tab.pressed.connect(show_character.bind(each))
			_tabs.add_child(tab)
	_header.text = "%s, level %d %s" % [character.name, character.level, character.class_path.label()]
	_clear(_left)
	_clear(_middle)
	_clear(_right)
	_show_stats()
	_show_gear()
	_show_class_path()


func _show_stats() -> void:
	var c: CharacterState = character
	_bar(_left, "HP %d / %d" % [c.hp, c.max_hp()], c.hp, c.max_hp(), Color(0.60, 0.16, 0.16))
	_bar(_left, "Mana %d / %d" % [c.mana, c.max_mana()], c.mana, c.max_mana(), Color(0.16, 0.30, 0.65))
	var next: int = c.experience_to_next_level()
	_bar(_left, "XP %d / %d" % [c.experience, next] if next > 0 else "Level cap reached",
		c.experience if next > 0 else 1, next, Color(0.45, 0.36, 0.10))
	_text(_left, "Title: %s" % c.title, Color.WHITE, 13)
	_text(_left, "Renown: %d (%s)" % [c.renown, c.renown_title()], Color.WHITE, 13)
	_text(_left, "Money: %s" % Money.format(c.money_copper), Color.WHITE, 13)
	var left: int = points_left()
	_heading(_left, "Stats" if c.free_points == 0 else "Stats: %d free point%s" % [left, "" if left == 1 else "s"])
	var totals: Dictionary = c.total_stats()
	for stat: String in StatFormulas.all_stats():
		var row: HBoxContainer = HBoxContainer.new()
		_left.add_child(row)
		var name_label: Label = _label(row, stat, 14, Color.WHITE if StatFormulas.is_primary(stat) else Color(0.72, 0.82, 0.95))
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var from_gear: int = int(totals[stat]) - int(c.base_stats[stat])
		if from_gear != 0:
			_label(row, "(%d %+d gear)" % [int(c.base_stats[stat]), from_gear], 12, DIM)
		var planned: int = int(pending.get(stat, 0))
		_label(row, str(int(totals[stat])) + (" +%d" % planned if planned > 0 else ""), 14, GOOD if planned > 0 else Color.WHITE)
		if c.free_points > 0:
			var plus: Button = Button.new()
			plus.name = "Plus" + stat
			plus.text = "+"
			plus.disabled = left == 0
			plus.add_theme_font_size_override("font_size", 11)
			plus.pressed.connect(plan_point.bind(stat))
			row.add_child(plus)
	if not pending.is_empty():
		var buttons: HBoxContainer = HBoxContainer.new()
		_left.add_child(buttons)
		for spec: Array in [["ConfirmPoints", "Confirm points", confirm_points], ["UndoPoints", "Undo", undo_points]]:
			var button: Button = Button.new()
			button.name = str(spec[0])
			button.text = str(spec[1])
			button.pressed.connect(spec[2] as Callable)
			buttons.add_child(button)
	_heading(_left, "In battle")
	_text(_left, "Armor %d (%.0f%% less physical damage)" % [c.total_armor(), c.physical_dr() * 100.0], Color.WHITE)
	_text(_left, "%.0f%% less magic damage" % (c.magic_dr() * 100.0), Color.WHITE)
	_text(_left, "Regains %.1f HP and %.1f mana every 5 seconds" % [c.hp5(), c.mp5()], Color.WHITE)


func _show_gear() -> void:
	_heading(_middle, "Equipment")
	for slot: String in character.equipped:
		var item: ItemState = character.equipped[slot] as ItemState
		var slot_name: String = str(SLOT_NAMES.get(slot, slot.capitalize()))
		if item == null:
			_text(_middle, "%s: empty" % slot_name)
		else:
			_text(_middle, "%s: %s" % [slot_name, item.name], _badge_color(item.quality), 14)
			_text(_middle, _item_details(item))
	_heading(_middle, "Bag (%d of %d)" % [character.inventory.size(), character.inventory_limit])
	for item: ItemState in character.inventory:
		_text(_middle, item.name, _badge_color(item.quality), 14)
		_text(_middle, _item_details(item))
	var stock: String = Consumables.describe_stock(character.consumables)
	_text(_middle, stock if not stock.is_empty() else "No potions", Color.WHITE if not stock.is_empty() else DIM, 13)
	_heading(_middle, "Skills")
	for skill: SkillState in character.skills:
		_text(_middle, "%s, rank %d (%s)" % [skill.name, skill.rank, skill.associated_stat], Color.WHITE, 14)
		if not skill.description.is_empty():
			_text(_middle, skill.description)
	if character.skills.is_empty():
		_text(_middle, "None yet")
	_heading(_middle, "True Words")
	for id: String in character.true_words:
		_text(_middle, "%s, level %d" % [TrueWords.word_of(id), TrueWords.level_of(id)], Color.WHITE, 14)
		_text(_middle, ", ".join(TrueWords.tags_of(id)))
	if character.true_words.is_empty():
		_text(_middle, "None yet")


func _badge_color(badge: String) -> Color:
	return BADGE_COLORS.get(badge, Color.WHITE) as Color


func _item_details(item: ItemState) -> String:
	var bits: PackedStringArray = PackedStringArray([item.quality])
	if not item.bonus_text().is_empty():
		bits.append(item.bonus_text())
	bits.append_array(GearPerks.item_perk_texts(item))
	return ", ".join(bits)


func _show_class_path() -> void:
	_heading(_right, "Class path")
	_text(_right, "Choices are final. Most class abilities have no effect in battle yet.")
	for tier: String in ClassPathCatalog.ids("tiers"):
		_show_tier(tier)


func _show_tier(tier: String) -> void:
	var status: Dictionary = character.class_path.tier_status(tier, character.level)
	var state: String = str(status["state"])
	var active: bool = state == "done" or state == "open"
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	var panel: PanelContainer = _panel(box, Color(0.17, 0.17, 0.21) if active else Color(0.10, 0.10, 0.12))
	panel.name = "Tier_" + tier
	_right.add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	box.add_child(row)
	var color: Color = _badge_color(str(ClassPathCatalog.entry("tiers", tier)["badge"]))
	var title: Label = _label(row, ClassPathCatalog.tier_label(tier), 14, color if active else color.darkened(0.35))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match state:
		"done":
			_label(row, _choice_name(status, tier), 15)
			_show_details(box, tier, status)
		"open":
			var choose: Button = Button.new()
			choose.name = "Choose"
			choose.text = "Choose"
			choose.pressed.connect(open_picker.bind(tier))
			row.add_child(choose)
		"waiting":
			_label(row, "Needs a %s first" % ("Path" if tier == "path_ultimate" else "class"), 13, DIM)
		"unbuilt":
			_label(row, "Not in the game yet", 13, DIM)
		_:
			_label(row, "Opens at level %d" % ClassPathCatalog.tier_level(tier), 13, DIM)


func _choice_name(status: Dictionary, tier: String) -> String:
	if tier == "origin":
		return str(status["id"]).capitalize()
	return ClassPathCatalog.name_of(str(status["section"]), str(status["id"]))


func _show_details(box: VBoxContainer, tier: String, status: Dictionary) -> void:
	var path: ClassPath = character.class_path
	if tier != "origin":
		var entry: Dictionary = ClassPathCatalog.entry(str(status["section"]), str(status["id"]))
		var description: String = str(entry.get("description", ""))
		if tier in ["path_ultimate", "class_ultimate"] and not BattleAbilities.rules(str(status["id"])).is_empty():
			description = BattleAbilities.describe(str(status["id"]))
		if not description.is_empty():
			_text(box, description)
		elif bool(entry.get("placeholder", false)):
			_text(box, "Not designed yet.")
	if tier == "class":
		var signature: Dictionary = ClassPathCatalog.entry("signatures", path.signature_id())
		if not signature.is_empty():
			_text(box, "Signature: %s. %s" % [signature["name"], signature["description"]], Color.WHITE)
		# TEMPORARY, like the passives themselves: gone once the Signatures have battle rules.
		var passive: Dictionary = ClassPathCatalog.passive(path.class_id())
		if not passive.is_empty():
			_text(box, "Passive for now: %s. %s" % [passive["name"], passive["description"]])
	elif tier == "exotic":
		var resonance: String = ClassPathCatalog.resonance(path.exotic_id(), path.subclass_id())
		if not resonance.is_empty():
			_text(box, "Resonance: " + resonance, Color.WHITE)


# ----- free points -----


func points_left() -> int:
	var planned: int = 0
	for stat: String in pending:
		planned += int(pending[stat])
	return character.free_points - planned


func plan_point(stat: String) -> void:
	if points_left() > 0:
		pending[stat] = int(pending.get(stat, 0)) + 1
		_refresh()


func undo_points() -> void:
	pending.clear()
	_refresh()


func confirm_points() -> void:
	var planned: Dictionary = pending.duplicate()
	pending.clear()
	_message.text = character.spend_free_points(planned).message
	_refresh()


# ----- choosing a tier -----


## Open the list of options for a tier.
func open_picker(tier: String) -> void:
	_close_picker()
	_picker_tier = tier
	_picker = ColorRect.new()
	_picker.color = Color(0.0, 0.0, 0.0, 0.65)
	_picker.name = "Picker"
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_picker)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.add_child(center)
	center.add_child(_panel(column))
	_label(column, "Choose: " + ClassPathCatalog.tier_label(tier), 22, GOLD)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(280, 420)
	row.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var group: ButtonGroup = ButtonGroup.new()
	var section: String = str(ClassPath.SECTIONS[tier])
	for id: String in character.class_path.options(tier):
		var option: Button = Button.new()
		option.name = "Option_" + id.replace(".", "_")
		option.text = ClassPathCatalog.name_of(section, id)
		option.toggle_mode = true
		option.button_group = group
		option.pressed.connect(preview_choice.bind(id))
		list.add_child(option)
	_picker_details = _text(row, "Pick one to read about it.", Color.WHITE, 15)
	_picker_details.custom_minimum_size = Vector2(440, 420)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_picker_confirm = Button.new()
	_picker_confirm.name = "ConfirmChoice"
	_picker_confirm.text = "Choose"
	_picker_confirm.disabled = true
	_picker_confirm.pressed.connect(confirm_choice)
	buttons.add_child(_picker_confirm)
	var cancel: Button = Button.new()
	cancel.name = "CancelChoice"
	cancel.text = "Not now (Esc)"
	cancel.pressed.connect(_close_picker)
	buttons.add_child(cancel)
	_label(buttons, "This choice is final.", 13, DIM)


## Show what an option is before choosing it.
func preview_choice(id: String) -> void:
	_picker_choice = id
	var section: String = str(ClassPath.SECTIONS[_picker_tier])
	var entry: Dictionary = ClassPathCatalog.entry(section, id)
	var lines: PackedStringArray = PackedStringArray([str(entry["name"])])
	if not str(entry.get("description", "")).is_empty():
		lines.append(str(entry["description"]))
	match _picker_tier:
		"discipline":
			lines.append("Classes: " + _names("classes", "discipline", id))
		"class":
			lines.append("Discipline: " + ClassPathCatalog.name_of("disciplines", str(entry["discipline"])))
			var signature: Dictionary = ClassPathCatalog.entry("signatures", ClassPathCatalog.signature_of(id))
			if not signature.is_empty():
				lines.append("Signature: %s. %s" % [signature["name"], signature["description"]])
			lines.append("Paths: " + _names("subclasses", "class", id))
		"exotic":
			var resonance: String = ClassPathCatalog.resonance(id, character.class_path.subclass_id())
			if not resonance.is_empty():
				lines.append("Resonance with your Path: " + resonance)
	_picker_details.text = "\n\n".join(lines)
	_picker_confirm.disabled = false
	_picker_confirm.text = "Choose " + str(entry["name"])


## The names of the entries whose [param field] is [param value], with commas.
func _names(section: String, field: String, value: String) -> String:
	var names: PackedStringArray = PackedStringArray()
	for id: String in ClassPathCatalog.ids_where(section, field, value):
		names.append(ClassPathCatalog.name_of(section, id))
	return ", ".join(names)


func confirm_choice() -> void:
	_message.text = character.choose_path(_picker_tier, _picker_choice).message
	_close_picker()
	_refresh()


func _close_picker() -> void:
	if _picker != null:
		remove_child(_picker)
		_picker.queue_free()
	_picker = null
	_picker_tier = ""
	_picker_choice = ""


# ----- leaving -----


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if _picker != null:
			_close_picker()
		else:
			_go_back()


func _go_back() -> void:
	get_tree().change_scene_to_file(CharacterSheetSession.back_scene)
