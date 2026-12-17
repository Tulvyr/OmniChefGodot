class_name SpellPanel
extends PanelContainer
## The Cast panel of the party battle: say a phrase with a True Word in it, or pick a ready-made
## one, and see what it would do before casting. It decides nothing: [PartyBattle] works the
## spell out, and the battle screen casts it.

## The player wants to cast this phrase.
signal phrase_chosen(phrase: String)
signal closed

const DIM: Color = Color(0.68, 0.68, 0.72)
const BAD: Color = Color(1.0, 0.6, 0.5)
const SIZE: Vector2 = Vector2(640.0, 470.0)

var battle: PartyBattle

var _title: Label
var _list: VBoxContainer
var _edit: LineEdit
var _preview: Label
var _confirm: Button
## Spellshape: how to deliver the spell. Hidden for everyone else.
var _shapes: OptionButton


func _init() -> void:
	visible = false
	custom_minimum_size = SIZE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.13, 0.98)
	style.set_border_width_all(2)
	style.border_color = Color(0.55, 0.65, 1.0)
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
	scroll.add_child(_list)
	_edit = LineEdit.new()
	_edit.name = "Phrase"
	_edit.placeholder_text = "Pick a phrase above, or speak your own with a True Word in it"
	_edit.text_changed.connect(_show_preview)
	_edit.text_submitted.connect(func(_text: String) -> void: choose())
	_edit.gui_input.connect(_on_edit_input)
	column.add_child(_edit)
	_shapes = OptionButton.new()
	_shapes.name = "Shape"
	_shapes.item_selected.connect(func(_index: int) -> void: _show_preview(""))
	column.add_child(_shapes)
	_preview = Label.new()
	_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview.custom_minimum_size = Vector2(0.0, 92.0)
	_preview.add_theme_font_size_override("font_size", 14)
	column.add_child(_preview)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	_confirm = Button.new()
	_confirm.name = "ConfirmSpell"
	_confirm.pressed.connect(choose)
	row.add_child(_confirm)
	var cancel: Button = Button.new()
	cancel.text = "Cancel (Esc)"
	cancel.pressed.connect(close)
	row.add_child(cancel)


## Open it for the fighter whose turn it is.
func open(battle_: PartyBattle) -> void:
	battle = battle_
	var caster: BattleUnit = battle.current()
	_title.text = "%s casts a spell (%d of %d mana)" % [caster.display_name(), caster.mana(), caster.max_mana()]
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for id: String in caster.character().true_words:
		_add_word(id)
	_shapes.clear()
	_shapes.add_item("As spoken")
	_shapes.set_item_metadata(0, "")
	for id: String in battle.spell_shapes(caster):
		var rules: Dictionary = SpellshapeModifier.shapes()[id] as Dictionary
		_shapes.add_item("%s: %s" % [rules["name"], rules["description"]])
		_shapes.set_item_metadata(_shapes.item_count - 1, id)
	_shapes.visible = _shapes.item_count > 1
	visible = true
	set_phrase("")
	if _edit.is_inside_tree():
		_edit.grab_focus()


func _add_word(id: String) -> void:
	var label: Label = Label.new()
	label.text = "%s (%s)" % [TrueWords.word_of(id), ", ".join(TrueWords.tags_of(id))]
	label.add_theme_font_size_override("font_size", 13)
	label.modulate = DIM
	_list.add_child(label)
	var flow: HFlowContainer = HFlowContainer.new()
	_list.add_child(flow)
	for phrase: String in SpellPhrases.for_word(id):
		var button: Button = Button.new()
		button.text = phrase
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(set_phrase.bind(phrase))
		flow.add_child(button)


func set_phrase(phrase: String) -> void:
	_edit.text = phrase
	_show_preview(phrase)


func phrase() -> String:
	return _edit.text.strip_edges()


## The shape picked, or "" to cast the phrase as spoken.
func shape() -> String:
	return str(_shapes.get_selected_metadata()) if _shapes.item_count > 0 else ""


func close() -> void:
	visible = false
	closed.emit()


func choose() -> void:
	if not _confirm.disabled:
		visible = false
		phrase_chosen.emit(phrase())


func _on_edit_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and key.keycode == KEY_ESCAPE:
		_edit.accept_event()
		close()


func _show_preview(_text: String) -> void:
	var said: String = phrase()
	_confirm.disabled = true
	_confirm.text = "Cast"
	_preview.modulate = Color.WHITE
	if said.is_empty():
		_preview.text = "\"Him\", \"me\", \"at my touch\" and \"while I stand\" change who a spell reaches and how long it lasts. Longer and bigger asks cost more mana."
		_preview.modulate = DIM
		return
	var view: Dictionary = battle.describe_spell(said, shape())
	_preview.text = "\n".join(view["lines"] as PackedStringArray)
	_confirm.disabled = not bool(view["ready"])
	_confirm.text = "Choose a target" if bool(view["needs_target"]) else "Cast"
	if _confirm.disabled:
		_preview.modulate = BAD
