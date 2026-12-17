extends Node2D
## The playable step 3 battle: your party against goblins on the 12×12 grid. Press F5 and pick
## it from the battle menu.
##
## This screen only shows the battle and passes your clicks on; every rule lives in
## systems/battle (PartyBattle, BattleAI, TestFight). How to play is in docs/EDITOR_GUIDE.md.
##
## - On your turn, blue tiles are where the glowing unit can move: click one to walk there.
## - Enemies you can hit have a red ring: click one to attack it straight away, or press Attack
##   first and then click one (Attack always waits for your click, even with one enemy in reach).
## - Skill and Item open a list; then click the target (an enemy for striking skills, yourself or
##   a neighbouring ally for items). Defend, Flee (edge tiles only) and End turn act at once.
## - Cast opens the spell panel ([SpellPanel]); then click whom the spell is for. A spell for
##   several targets goes off once it has them all, or on Enter.
## - Orange tiles are about to be hit by a big enemy attack: be gone before that enemy's next turn.
##   Walking away from an enemy next to you lets it strike (once a round); the hint says who would.
## - Abilities lists what the fighter's class, Exotic and ultimates can do ([AbilityPanel]). Pick
##   one, then click a ringed fighter or a green tile if it needs one.
## - The 3D battle (scenes/battle3d/party_battle_3d.gd) extends this screen: it keeps the panels,
##   buttons and clicks, and replaces only how the board is drawn and which tile a click is on.
## - Esc cancels an Attack, Skill, Cast or Item choice. Restart on the end screen starts a new fight.
## - Click one of your heroes to select it; Orders gives it a standing order (Hold, Guard area,
##   Target, Kite) so it plays its own turns until you set it back to Manual. Auto battle (or the
##   A key) hands your whole party to the AI and back, at any time.

const MAP_ORIGIN: Vector2 = Vector2(18.0, 74.0)
const HEX_SIZE: float = 33.0
const PANEL_LEFT: float = 790.0
const AI_DELAY: float = 0.55
const MENU_SCENE: String = "res://scenes/battle/battle_menu.tscn"
const TERRAIN_COLORS: Dictionary = {
	"open": Color(0.32, 0.44, 0.30),
	"rough": Color(0.52, 0.40, 0.22),
	"blocking": Color(0.14, 0.14, 0.16),
}
const PARTY_COLOR: Color = Color(0.28, 0.55, 0.95)
const FOE_COLOR: Color = Color(0.85, 0.30, 0.25)

var battle: PartyBattle
var seed_value: int = 1
## "" (move, or click an enemy to attack), or a target mode waiting for a click: "attack",
## "skill:<name>", "item:<id>", "ability:<id>" or "spell".
var mode: String = ""
## In "spell" mode: the phrase, whom it can be cast on, how many it covers and who is picked.
var _spell_phrase: String = ""
var _spell_targets: Array[BattleUnit] = []
var _spell_most: int = 1
var _spell_picks: Array[String] = []
## The Spellshape shape picked for it, or "".
var _spell_shape: String = ""
## In "ability" mode: whom or where it can be aimed.
var _ability_targets: Array[BattleUnit] = []
var _ability_cells: Array[Vector2i] = []
var _hovered: Vector2i = HexGrid.NO_CELL
var _busy: bool = false
## Your hero whose details are shown and which Orders applies to.
var _selected_key: String = ""
var _shown_turn: String = ""

var _side_panel: PanelContainer
var _turn_label: Label
var _info_label: Label
var _hint_label: Label
var _log: RichTextLabel
var _buttons: Dictionary = {}
var _skill_menu: PopupMenu
var _item_menu: PopupMenu
var _orders_menu: PopupMenu
var _spell_panel: SpellPanel
var _ability_panel: AbilityPanel
var _end_panel: PanelContainer
var _end_title: Label
var _end_text: Label


func _ready() -> void:
	_build_ui()
	_start(int(Time.get_unix_time_from_system()) % 100000)


# ----- setting up -----


func _start(new_seed: int) -> void:
	seed_value = new_seed
	var errors: Array[String] = []
	battle = TestFight.build(seed_value, {}, errors, TestFight.chosen)
	_log.clear()
	_end_panel.visible = false
	_spell_panel.visible = false
	_ability_panel.visible = false
	mode = ""
	_selected_key = ""
	if battle == null:
		_hint_label.text = "The test fight couldn't be built: " + " ".join(errors)
		return
	battle.event_logged.connect(_on_event)
	for event: Dictionary in battle.events:
		_on_event(event)
	_refresh()
	_run_ai()


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var panel: PanelContainer = PanelContainer.new()
	panel.position = Vector2(PANEL_LEFT, 10.0)
	panel.size = Vector2(1270.0 - PANEL_LEFT, 700.0)
	layer.add_child(panel)
	_side_panel = panel
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_turn_label = _label(column, 18)
	_info_label = _label(column, 14)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.custom_minimum_size = Vector2(0, 70)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	column.add_child(grid)
	for spec: Array in [["attack", "Attack"], ["skill", "Skill"], ["abilities", "Abilities"], ["cast", "Cast"], ["item", "Item"], ["defend", "Defend"],
			["flee", "Flee"], ["end", "End turn"], ["orders", "Orders..."], ["auto", "Auto battle: off"]]:
		var button: Button = Button.new()
		button.text = str(spec[1])
		button.custom_minimum_size = Vector2(150, 34)
		button.pressed.connect(_on_button.bind(str(spec[0])))
		grid.add_child(button)
		_buttons[str(spec[0])] = button
	_hint_label = _label(column, 14)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size = Vector2(0, 44)
	_hint_label.modulate = Color(1.0, 0.92, 0.6)
	var log_title: Label = _label(column, 14)
	log_title.text = "Combat log"
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 13)
	column.add_child(_log)
	_skill_menu = PopupMenu.new()
	_skill_menu.id_pressed.connect(_on_skill_chosen)
	layer.add_child(_skill_menu)
	_orders_menu = PopupMenu.new()
	_orders_menu.id_pressed.connect(_on_order_chosen)
	layer.add_child(_orders_menu)
	var menu_button: Button = Button.new()
	menu_button.text = "Menu"
	menu_button.position = Vector2(1196.0, 14.0)
	menu_button.custom_minimum_size = Vector2(66, 26)
	menu_button.pressed.connect(_to_menu)
	layer.add_child(menu_button)
	_item_menu = PopupMenu.new()
	_item_menu.id_pressed.connect(_on_item_chosen)
	layer.add_child(_item_menu)
	_spell_panel = SpellPanel.new()
	_spell_panel.position = Vector2(70.0, 110.0)
	_spell_panel.phrase_chosen.connect(_on_phrase_chosen)
	layer.add_child(_spell_panel)
	_ability_panel = AbilityPanel.new()
	_ability_panel.position = Vector2(60.0, 80.0)
	_ability_panel.ability_chosen.connect(_on_ability_chosen)
	layer.add_child(_ability_panel)
	_end_panel = PanelContainer.new()
	_end_panel.position = Vector2(180.0, 220.0)
	_end_panel.custom_minimum_size = Vector2(440.0, 240.0)
	_end_panel.visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.95)
	style.set_border_width_all(2)
	style.border_color = Color(1.0, 0.85, 0.4)
	style.set_content_margin_all(16)
	_end_panel.add_theme_stylebox_override("panel", style)
	layer.add_child(_end_panel)
	var end_column: VBoxContainer = VBoxContainer.new()
	end_column.add_theme_constant_override("separation", 10)
	_end_panel.add_child(end_column)
	_end_title = _label(end_column, 32)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_text = _label(end_column, 14)
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_text.custom_minimum_size = Vector2(420, 100)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	end_column.add_child(row)
	var restart: Button = Button.new()
	restart.text = "Restart (new fight)"
	restart.custom_minimum_size = Vector2(0, 40)
	restart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart.pressed.connect(func() -> void: _start(randi() % 100000))
	row.add_child(restart)
	var back: Button = Button.new()
	back.text = "Menu"
	back.custom_minimum_size = Vector2(120, 40)
	back.pressed.connect(_to_menu)
	row.add_child(back)


func _to_menu() -> void:
	battle = null
	get_tree().change_scene_to_file(MENU_SCENE)


func _label(parent: Control, font_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


# ----- whose turn -----


func _player_turn() -> bool:
	return battle != null and not battle.is_over() and not _plays_itself(battle.current()) and not _busy


## The AI plays it (an enemy, or yours on auto battle), or it has a standing order.
func _plays_itself(fighter: BattleUnit) -> bool:
	return fighter.controlled_by_ai or UnitOrders.has_order(fighter)


## Let the goblins (and your heroes on orders or auto battle) act, one at a time with a short
## pause so you can follow them.
func _run_ai() -> void:
	if _busy:
		return
	_busy = true
	while battle != null and not battle.is_over() and _plays_itself(battle.current()):
		_refresh()
		await get_tree().create_timer(AI_DELAY).timeout
		if battle == null or battle.is_over() or not _plays_itself(battle.current()):
			break
		var acted: ActionResult
		if battle.current().controlled_by_ai:
			acted = BattleAI.take_turn(battle)
		else:
			acted = UnitOrders.take_turn(battle)
			if acted == null:
				_hint_label.text = "%s's target is gone, so its order ended." % battle.current().display_name()
				break
		if not acted.ok and not battle.is_over():
			battle.wait()
	_busy = false
	_refresh()


## Hand your whole party to the AI, or take it back.
func _toggle_auto() -> void:
	if battle == null or battle.is_over():
		return
	_spell_panel.visible = false
	_ability_panel.visible = false
	UnitOrders.set_side_auto(battle, PartyBattle.SIDE_PARTY, not UnitOrders.side_auto(battle, PartyBattle.SIDE_PARTY))
	mode = ""
	_refresh()
	_run_ai()


func _selected() -> BattleUnit:
	var picked: BattleUnit = battle.fighter(_selected_key) if battle != null else null
	if picked == null or not picked.is_active() or picked.side != PartyBattle.SIDE_PARTY:
		return null
	return picked


func _open_orders() -> void:
	if battle == null or battle.is_over():
		return
	var picked: BattleUnit = _selected()
	if picked == null:
		_hint_label.text = "Click one of your heroes first, then Orders."
		return
	_orders_menu.clear()
	_orders_menu.add_item("Manual (no order)", 0)
	_orders_menu.add_item("Hold: stay put, attack what's in reach, else defend", 1)
	_orders_menu.add_item("Guard area: attack enemies within %d tiles, then return" % GameDataStore.shared().int_value("battle/battle_grid", "GUARD_RADIUS"), 2)
	_orders_menu.add_item("Target: hunt one enemy (click it next)", 3)
	_orders_menu.add_item("Kite: step back from enemies, then shoot", 4)
	_orders_menu.set_item_disabled(4, picked.attack_kind() != HexReach.RANGED)
	_orders_menu.popup(Rect2i(Vector2i(int(PANEL_LEFT), 230), Vector2i(10, 10)))


func _on_order_chosen(id: int) -> void:
	var picked: BattleUnit = _selected()
	if picked == null:
		return
	if id == 0:
		UnitOrders.clear(picked)
		_hint_label.text = "%s is back under your control." % picked.display_name()
	elif id == 3:
		mode = "order_target"
		_hint_label.text = "Target: click the enemy %s should hunt (Esc to cancel)." % picked.display_name()
		_redraw()
		return
	else:
		var given: ActionResult = UnitOrders.give(battle, picked, [UnitOrders.HOLD, UnitOrders.GUARD, UnitOrders.TARGET, UnitOrders.KITE][id - 1])
		_hint_label.text = given.message
	_refresh()
	_run_ai()


func _after_action(result: ActionResult) -> void:
	if not result.ok:
		_hint_label.text = result.message
		_redraw()
		return
	mode = ""
	_refresh()
	_run_ai()


func _refresh() -> void:
	_redraw()
	if battle == null:
		return
	if battle.is_over():
		_show_end()
		_turn_label.text = "Round %d: the battle is over" % battle.round_number
		_info_label.text = ""
		_hint_label.text = "Restart starts a new fight."
		for button: Variant in _buttons.values():
			(button as Button).disabled = true
		return
	var actor: BattleUnit = battle.current()
	var whose: String = "Your move: " if actor.side == PartyBattle.SIDE_PARTY else "Enemy turn: "
	_turn_label.text = "Round %d  |  %s%s" % [battle.round_number, whose, actor.display_name()]
	_info_label.text = _describe(actor)
	var mine: bool = _player_turn()
	for button: Variant in _buttons.values():
		(button as Button).disabled = not mine
	(_buttons["orders"] as Button).disabled = false
	(_buttons["auto"] as Button).disabled = false
	(_buttons["auto"] as Button).text = "Auto battle: %s (A)" % ("ON" if UnitOrders.side_auto(battle, PartyBattle.SIDE_PARTY) else "off")
	var turn_id: String = "%d:%d" % [battle.round_number, battle.turn_index]
	if mine and turn_id != _shown_turn:
		_selected_key = actor.key
		_shown_turn = turn_id
	var picked: BattleUnit = battle.fighter(_selected_key)
	if mine and picked != null and picked != actor and picked.is_active():
		_info_label.text = _describe(picked)
	if mine:
		(_buttons["skill"] as Button).disabled = battle.skill_moves(actor).is_empty()
		(_buttons["abilities"] as Button).disabled = battle.abilities(actor).is_empty()
		(_buttons["item"] as Button).disabled = actor.consumables().is_empty()
		(_buttons["cast"] as Button).disabled = not actor.is_character() or actor.character().true_words.is_empty()
		if mode.is_empty():
			_hint_label.text = "Click a blue tile to move (%d movement left), or a red-ringed enemy to attack." % battle.turn.movement_left
			if not battle.telegraphs_on(actor, battle.cell_of(actor)).is_empty():
				_hint_label.text = "An attack is about to land on this orange tile! " + _hint_label.text
			elif battle.turn.movement_left > 0:
				var threats: PackedStringArray = PackedStringArray()
				for threat: BattleUnit in battle.opportunity_threats(actor, battle.cell_of(actor)):
					threats.append(threat.display_name())
				if not threats.is_empty():
					_hint_label.text += " Walking away lets %s strike you." % ", ".join(threats)
	elif mode != "order_target":
		_hint_label.text = "The goblins are thinking..." if actor.side != PartyBattle.SIDE_PARTY else "%s acts on its own (%s)." % [
			actor.display_name(), "auto battle" if actor.controlled_by_ai else UnitOrders.describe(actor, battle)]


func _describe(fighter: BattleUnit) -> String:
	var lines: PackedStringArray = PackedStringArray()
	var kind: String = "bow" if fighter.attack_kind() == HexReach.RANGED else "melee"
	var role: String = fighter.class_label() if fighter.is_character() else "%s %s" % [fighter.rank(), fighter.enemy_type()]
	lines.append("%s (level %d %s, %s)  HP %d/%d  Mana %d/%d" % [fighter.display_name(), fighter.level(), role, kind,
		fighter.hp(), fighter.max_hp(), fighter.mana(), fighter.max_mana()])
	var notes: PackedStringArray = PackedStringArray()
	if fighter.is_character():
		notes.append("Surge %.0f/%.0f" % [floorf(fighter.surge), BattleRules.surge_cap(fighter)])
		if fighter.resource != null:
			notes.append(fighter.resource.describe(fighter.key))
	for condition: Variant in fighter.conditions:
		notes.append(str(condition).replace("_", " "))
	if battle.telegraph_of(fighter) != null:
		notes.append("preparing " + Telegraph.name_of(battle.telegraph_of(fighter).ability))
	for affliction: Variant in fighter.afflictions:
		notes.append(str(affliction))
	if fighter.defending:
		notes.append("defending")
	if fighter.barrier > 0.0:
		notes.append("barrier %.0f" % fighter.barrier)
	if fighter.is_bound():
		notes.append("bound (%.0f)" % fighter.binding)
	if fighter.is_character() and not fighter.consumables().is_empty():
		notes.append("pack: " + Consumables.describe_stock(fighter.consumables()))
	for skill_name: Variant in battle.skill_moves(fighter):
		notes.append("%s %s" % [skill_name, "ready" if battle.skill_ready(fighter, str(skill_name)) else "cooling down"])
	if not notes.is_empty():
		lines.append(", ".join(notes))
	if fighter.side == PartyBattle.SIDE_PARTY:
		lines.append("Orders: %s" % UnitOrders.describe(fighter, battle))
	return "\n".join(lines)


func _show_end() -> void:
	var outcome: Dictionary = battle.result()
	var titles: Dictionary = {"victory": "Victory!", "defeat": "Defeat", "escaped": "You escaped"}
	_end_title.text = str(titles.get(outcome["outcome"], str(outcome["outcome"])))
	var lines: PackedStringArray = PackedStringArray(["The fight lasted %d rounds." % battle.round_number])
	for key: Variant in outcome["experience"] as Dictionary:
		lines.append("%s gains %d XP." % [battle.fighter(str(key)).display_name(), int((outcome["experience"] as Dictionary)[key])])
	for key: Variant in outcome["loot"] as Dictionary:
		lines.append("%s loots %s." % [battle.fighter(str(key)).display_name(), str((outcome["loot"] as Dictionary)[key])])
	for key: String in outcome["injured"] as PackedStringArray:
		lines.append("%s is injured." % battle.fighter(key).display_name())
	_end_text.text = "\n".join(lines)
	_end_panel.visible = true


func _on_event(event: Dictionary) -> void:
	var action: String = str(event["action"])
	var text: String = str(event["text"])
	if action == "turn":
		_log.append_text("[color=#8a8a8a]— %s —[/color]\n" % text)
		return
	var actor: BattleUnit = battle.fighter(str(event["actor"])) if battle != null else null
	var color: String = "#e8e8e8"
	if actor != null:
		color = "#9cc2ff" if actor.side == PartyBattle.SIDE_PARTY else "#ff9c8f"
	if action in ["end", "experience", "loot", "injury"]:
		color = "#ffe08a"
	_log.append_text("[color=%s]%s[/color]\n" % [color, text.replace("[", "(").replace("]", ")")])


# ----- buttons and clicks -----


func _on_button(which: String) -> void:
	if which == "auto":
		_toggle_auto()
		return
	if which == "orders":
		_open_orders()
		return
	if not _player_turn():
		return
	var actor: BattleUnit = battle.current()
	match which:
		"attack":
			if battle.weapon_targets(actor).is_empty():
				mode = ""
				_hint_label.text = "No enemy is in reach: move first, or pick another action."
			else:
				mode = "attack"
				_hint_label.text = "Attack: click a red-ringed enemy (Esc to cancel)."
		"skill":
			_skill_menu.clear()
			var moves: Dictionary = battle.skill_moves(actor)
			var index: int = 0
			for skill_name: Variant in moves:
				var ready: bool = battle.skill_ready(actor, str(skill_name))
				_skill_menu.add_item("%s (%s)%s" % [skill_name, str(moves[skill_name]).replace("_", " "), "" if ready else " - not ready"], index)
				_skill_menu.set_item_metadata(index, str(skill_name))
				_skill_menu.set_item_disabled(index, not ready)
				index += 1
			_skill_menu.popup(Rect2i(Vector2i(int(PANEL_LEFT), 150), Vector2i(10, 10)))
		"item":
			_item_menu.clear()
			var stock: Dictionary = actor.consumables()
			var index: int = 0
			for consumable_id: Variant in stock:
				_item_menu.add_item("%s ×%d" % [Consumables.name_of(str(consumable_id)), int(stock[consumable_id])], index)
				_item_menu.set_item_metadata(index, str(consumable_id))
				index += 1
			_item_menu.popup(Rect2i(Vector2i(int(PANEL_LEFT), 150), Vector2i(10, 10)))
		"cast":
			mode = ""
			_ability_panel.visible = false
			_spell_panel.open(battle)
			return
		"abilities":
			mode = ""
			_spell_panel.visible = false
			_ability_panel.open(battle)
		"defend":
			_after_action(battle.defend())
		"flee":
			_after_action(battle.flee())
		"end":
			_after_action(battle.wait())
	_redraw()


func _on_skill_chosen(id: int) -> void:
	if not _player_turn():
		return
	var skill_name: String = str(_skill_menu.get_item_metadata(_skill_menu.get_item_index(id)))
	var actor: BattleUnit = battle.current()
	var move: String = str(battle.skill_moves(actor).get(skill_name, ""))
	if move == "second_wind" or move == "steadfast":
		_after_action(battle.use_skill(skill_name))
		return
	mode = "skill:" + skill_name
	_hint_label.text = "%s: click a red-ringed enemy (Esc to cancel)." % skill_name
	_redraw()


## An ability from the panel: use it at once if it needs no target, else wait for a click.
func _on_ability_chosen(id: String) -> void:
	if not _player_turn():
		return
	match BattleAbilities.target_kind(battle.current(), id):
		"none":
			_after_action(battle.use_ability(id))
			return
		"cell":
			_hint_label.text = "%s: click a green tile (Esc to cancel)." % BattleAbilities.name_of(id)
		_:
			_hint_label.text = "%s: click a ringed fighter (Esc to cancel)." % BattleAbilities.name_of(id)
	mode = "ability:" + id
	_ability_targets = BattleAbilities.targets(battle, id)
	_ability_cells = BattleAbilities.cells(battle, id)
	_redraw()


## A phrase from the spell panel: cast it at once if it's about the caster, else pick targets.
func _on_phrase_chosen(phrase: String) -> void:
	if not _player_turn():
		return
	_spell_shape = _spell_panel.shape()
	var view: Dictionary = battle.describe_spell(phrase, _spell_shape)
	if not bool(view["needs_target"]):
		_after_action(battle.cast(phrase))
		return
	mode = "spell"
	_spell_phrase = phrase
	_spell_targets = battle.spell_targets(phrase, _spell_shape)
	_spell_most = mini(int(view["most_targets"]), _spell_targets.size())
	_spell_picks.clear()
	_hint_label.text = "\"%s\": click a ringed target (Esc to cancel)." % phrase if _spell_most == 1 \
		else "\"%s\": click up to %d ringed targets; Enter casts with fewer (Esc to cancel)." % [phrase, _spell_most]
	_redraw()


func _pick_spell_target(who: BattleUnit) -> void:
	if who == null or not _spell_targets.has(who):
		_hint_label.text = "That spell can't be cast there. Click a ringed target, or press Esc to cancel."
		return
	if _spell_picks.has(who.key):
		_spell_picks.erase(who.key)
	else:
		_spell_picks.append(who.key)
	if _spell_picks.size() >= _spell_most:
		_cast_at_picks()
	_redraw()


func _cast_at_picks() -> void:
	if not _spell_picks.is_empty():
		var picks: Array[String] = _spell_picks.duplicate()
		_spell_picks.clear()
		_after_action(battle.cast(_spell_phrase, picks, _spell_shape))


func _on_item_chosen(id: int) -> void:
	if not _player_turn():
		return
	var consumable_id: String = str(_item_menu.get_item_metadata(_item_menu.get_item_index(id)))
	mode = "item:" + consumable_id
	_hint_label.text = "%s: click yourself or an ally next to you (Esc to cancel)." % Consumables.name_of(consumable_id)
	_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE and _spell_panel.visible:
			_spell_panel.close()
		elif key.pressed and not key.echo and key.keycode == KEY_ESCAPE and _ability_panel.visible:
			_ability_panel.close()
		elif key.pressed and not key.echo and key.keycode == KEY_ESCAPE and not mode.is_empty():
			mode = ""
			_refresh()
		elif key.pressed and not key.echo and (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER) and mode == "spell" and _player_turn():
			_cast_at_picks()
		elif key.pressed and not key.echo and key.keycode == KEY_A:
			_toggle_auto()
		return
	if event is InputEventMouseMotion and mode == "spell" and battle != null:
		var over: Vector2i = _cell_at((event as InputEventMouseMotion).position)
		if over != _hovered:
			_hovered = over
			_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or battle == null or battle.is_over() or _spell_panel.visible or _ability_panel.visible:
		return
	var cell: Vector2i = _cell_at(click.position)
	if cell == HexGrid.NO_CELL:
		return
	var actor: BattleUnit = battle.current()
	var who: BattleUnit = battle.fighter(battle.map.occupant_at(cell)) if battle.map.is_occupied(cell) else null
	if mode == "order_target":
		if who != null and who.side != PartyBattle.SIDE_PARTY and _selected() != null:
			var given: ActionResult = UnitOrders.give(battle, _selected(), UnitOrders.TARGET, who.key)
			mode = ""
			_hint_label.text = given.message
			_refresh()
			_run_ai()
		else:
			_hint_label.text = "Click an enemy to hunt, or press Esc to cancel."
		return
	if not _player_turn():
		# Not your move: you can still look at units and pick one of yours for Orders.
		if who != null:
			if who.side == PartyBattle.SIDE_PARTY:
				_selected_key = who.key
			_info_label.text = _describe(who)
			_redraw()
		return
	if mode == "spell":
		_pick_spell_target(who)
		return
	if mode.begins_with("ability:"):
		_after_action(battle.use_ability(mode.trim_prefix("ability:"), who.key if who != null else "", cell))
		return
	if mode.begins_with("item:"):
		if who != null:
			_after_action(battle.use_item(mode.trim_prefix("item:"), who.key))
		return
	if who != null and who.side != actor.side:
		if mode.begins_with("skill:"):
			_after_action(battle.use_skill(mode.trim_prefix("skill:"), who.key))
		else:
			_after_action(battle.attack(who.key))
		return
	if not mode.is_empty():
		_hint_label.text = "Click a red-ringed enemy, or press Esc to cancel."
		return
	if who != null:
		if who.side == PartyBattle.SIDE_PARTY:
			_selected_key = who.key
		_info_label.text = _describe(who)
		_redraw()
		return
	if battle.reachable_cells().has(cell):
		var moved: ActionResult = battle.move(cell)
		if not moved.ok:
			_hint_label.text = moved.message
		elif bool(moved.details.get("turn_over", false)):
			_after_action(moved)
			return
		_refresh()
	else:
		_hint_label.text = "%s: %s ground; you can't move there now." % [battle.map.grid.label_of(cell), battle.map.terrain_at(cell)]


# ----- drawing -----


## Show the battle as it is now.
func _redraw() -> void:
	queue_redraw()


func _center(cell: Vector2i) -> Vector2:
	return HexGrid.cell_center(cell, HEX_SIZE) + MAP_ORIGIN


func _cell_at(point: Vector2) -> Vector2i:
	var best: Vector2i = HexGrid.NO_CELL
	var best_distance: float = INF
	for cell: Vector2i in battle.map.grid.all_cells():
		var d: float = point.distance_to(_center(cell))
		if d < best_distance:
			best_distance = d
			best = cell
	return best if best_distance <= HEX_SIZE else HexGrid.NO_CELL


func _draw() -> void:
	if battle == null:
		return
	_draw_board(ThemeDB.fallback_font)
	_draw_turn_order(ThemeDB.fallback_font)


## The colour of every tile: its ground, where you can move, Presence zones, what you're aiming
## and announced attacks.
func _tile_colors() -> Dictionary:
	var mine: bool = _player_turn()
	var reach: Dictionary = battle.reachable_cells() if mine else {}
	var marked: Dictionary = {}  # tiles an announced attack will hit
	for telegraph: Telegraph in battle.telegraphs:
		for cell: Vector2i in telegraph.cells:
			marked[cell] = true
	var tint: Dictionary = {}  # tiles with something to show: Presence zones, then what you're aiming
	for fighter: BattleUnit in battle.units:
		for cell: Vector2i in Presence.tiles(battle, fighter):
			tint[cell] = Color(1.0, 0.85, 0.4, 0.18)
	if mine and mode.begins_with("ability:"):
		for cell: Vector2i in _ability_cells:
			tint[cell] = Color(0.3, 1.0, 0.4, 0.45)
	if mine and mode == "spell" and not _spell_shape.is_empty() and battle.map.is_occupied(_hovered):
		var aimed: BattleUnit = battle.fighter(battle.map.occupant_at(_hovered))
		if _spell_targets.has(aimed):
			for cell: Vector2i in battle.shape_cells(_spell_shape, aimed):
				tint[cell] = Color(0.75, 0.45, 1.0, 0.55)
	var result: Dictionary = {}
	for cell: Vector2i in battle.map.grid.all_cells():
		var fill: Color = TERRAIN_COLORS.get(battle.map.terrain_at(cell), Color.GRAY) as Color
		if reach.has(cell):
			fill = fill.lerp(Color(0.35, 0.55, 1.0), 0.5)
		if tint.has(cell):
			fill = fill.lerp(Color(tint[cell] as Color, 1.0), (tint[cell] as Color).a)
		if marked.has(cell):
			fill = fill.lerp(Color(1.0, 0.45, 0.1), 0.6)
		result[cell] = fill
	return result


## Who has a ring to click right now.
func _ringed() -> Array[BattleUnit]:
	var mine: bool = _player_turn()
	var actor: BattleUnit = battle.current()
	var targets: Array[BattleUnit] = []
	if mode == "order_target":
		for unit: BattleUnit in battle.units:
			if unit.side != PartyBattle.SIDE_PARTY and unit.is_active():
				targets.append(unit)
	elif mine and mode == "spell":
		targets = _spell_targets
	elif mine and mode.begins_with("ability:"):
		targets = _ability_targets
	elif mine and mode.begins_with("item:"):
		for unit: BattleUnit in battle.units:
			if unit.side == actor.side and battle.map.has_occupant(unit.key) and battle.distance(actor, unit) <= 1:
				targets.append(unit)
	elif mine:
		targets = battle.weapon_targets(actor)
	return targets


## Red for an enemy, green for a friend, white once picked for a spell.
func _ring_color(fighter: BattleUnit) -> Color:
	if mode == "spell" and _spell_picks.has(fighter.key):
		return Color.WHITE
	return Color(0.3, 1.0, 0.4) if fighter.side == battle.current().side else Color(1.0, 0.2, 0.2)


## The letter of a hero's standing order, "A" on auto battle, or "".
func _order_mark(fighter: BattleUnit) -> String:
	var letter: String = UnitOrders.letter(fighter)
	if letter.is_empty() and fighter.controlled_by_ai and fighter.side == PartyBattle.SIDE_PARTY:
		return "A"
	return letter


func _draw_board(font: Font) -> void:
	var actor: BattleUnit = battle.current()
	var targets: Array[BattleUnit] = _ringed()
	var colors: Dictionary = _tile_colors()
	for cell: Vector2i in battle.map.grid.all_cells():
		var center: Vector2 = _center(cell)
		var corners: PackedVector2Array = HexGrid.hex_corners(center, HEX_SIZE - 1.0)
		draw_colored_polygon(corners, colors[cell] as Color)
		var outline: PackedVector2Array = corners.duplicate()
		outline.append(corners[0])
		draw_polyline(outline, Color(0, 0, 0, 0.45), 1.0)
		draw_string(font, center + Vector2(-HEX_SIZE * 0.55, HEX_SIZE * 0.62), battle.map.grid.label_of(cell),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.4))
	for fighter: BattleUnit in battle.units:
		if not battle.map.has_occupant(fighter.key):
			continue
		var center: Vector2 = _center(battle.cell_of(fighter))
		var color: Color = PARTY_COLOR if fighter.side == PartyBattle.SIDE_PARTY else FOE_COLOR
		if fighter == actor and not battle.is_over():
			draw_circle(center, HEX_SIZE * 0.72, Color(1.0, 0.95, 0.4, 0.55))
		draw_circle(center, HEX_SIZE * 0.5, color)
		draw_arc(center, HEX_SIZE * 0.5, 0.0, TAU, 32, Color(0, 0, 0, 0.6), 2.0)
		if targets.has(fighter):
			draw_arc(center, HEX_SIZE * 0.66, 0.0, TAU, 32, _ring_color(fighter), 3.0)
		if fighter.barrier > 0.0:
			draw_arc(center, HEX_SIZE * 0.58, 0.0, TAU, 32, Color(0.4, 0.9, 1.0), 3.0)
		if fighter.is_bound():
			for tilt: float in [-0.25, 0.25]:
				draw_line(center + Vector2(-HEX_SIZE * 0.45, HEX_SIZE * tilt), center + Vector2(HEX_SIZE * 0.45, -HEX_SIZE * tilt), Color(0.9, 0.75, 0.3), 3.0)
		var initials: String = _initials(fighter.display_name())
		draw_string(font, center + Vector2(-HEX_SIZE * 0.42, HEX_SIZE * 0.14), initials, HORIZONTAL_ALIGNMENT_CENTER,
			HEX_SIZE * 0.84, 15, Color.WHITE)
		var bar: Rect2 = Rect2(center + Vector2(-HEX_SIZE * 0.55, HEX_SIZE * 0.36), Vector2(HEX_SIZE * 1.1, 5.0))
		draw_rect(bar, Color(0.25, 0.05, 0.05))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * fighter.hp_ratio(), bar.size.y)), Color(0.3, 0.9, 0.35))
		if fighter.key == _selected_key and fighter.side == PartyBattle.SIDE_PARTY:
			draw_arc(center, HEX_SIZE * 0.85, 0.0, TAU, 32, Color(1, 1, 1, 0.8), 1.5)
		var order_letter: String = _order_mark(fighter)
		if not order_letter.is_empty():
			draw_rect(Rect2(center + Vector2(-HEX_SIZE * 0.62, -HEX_SIZE * 0.66), Vector2(13, 14)), Color(0.1, 0.1, 0.1, 0.85))
			draw_string(font, center + Vector2(-HEX_SIZE * 0.62 + 2.0, -HEX_SIZE * 0.66 + 12.0), order_letter,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.9, 0.3))
		if fighter.stunned:
			draw_string(font, center + Vector2(HEX_SIZE * 0.3, -HEX_SIZE * 0.3), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.YELLOW)
		if not fighter.afflictions.is_empty():
			draw_circle(center + Vector2(-HEX_SIZE * 0.4, -HEX_SIZE * 0.35), 4.0, Color(0.7, 0.2, 0.9))


func _initials(display_name: String) -> String:
	var words: PackedStringArray = display_name.split(" ", false)
	if words.size() >= 2:
		return (words[0].left(1) + words[1].left(1)).to_upper()
	return display_name.left(2)


## The turn order across the top: everyone still in the fight, the one acting now first.
func _draw_turn_order(font: Font) -> void:
	draw_string(font, Vector2(MAP_ORIGIN.x, 22.0), "Turn order (seed %d)" % seed_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.85, 0.85, 0.85))
	var x: float = MAP_ORIGIN.x
	var count: int = battle.order.size()
	var width: float = minf(88.0, (PANEL_LEFT - 2.0 * MAP_ORIGIN.x) / count - 4.0)
	for step: int in range(count):
		var fighter: BattleUnit = battle.order[(battle.turn_index + step) % count]
		if not fighter.is_active():
			continue
		var color: Color = PARTY_COLOR if fighter.side == PartyBattle.SIDE_PARTY else FOE_COLOR
		var chip: Rect2 = Rect2(Vector2(x, 30.0), Vector2(width, 24.0))
		draw_rect(chip, color.darkened(0.25 if step > 0 else 0.0))
		if step == 0 and not battle.is_over():
			draw_rect(chip, Color(1.0, 0.95, 0.4), false, 2.0)
		draw_string(font, chip.position + Vector2(4.0, 17.0), fighter.display_name().trim_prefix("Goblin "),
			HORIZONTAL_ALIGNMENT_LEFT, width - 8.0, 12, Color.WHITE)
		x += width + 4.0
