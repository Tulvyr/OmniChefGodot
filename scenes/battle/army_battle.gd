extends Node2D
## The playable step 4 army battle: your commander and 6 regiments against a goblin warband on
## the 26×26 grid. Open it from the battle menu (F5).
##
## This screen only shows the battle and passes your clicks on; every rule lives in
## systems/battle (ArmyBattle, ArmyAI, TestArmyFight) and systems/army. How to play is in
## docs/EDITOR_GUIDE.md.
##
## - On your turn, blue tiles are where the glowing token can move: click one to walk there.
## - Enemies you can hit have a red ring: click one to attack it straight away, or press Attack
##   and then click one.
## - Heroes also have Rally (a green ring marks regiments it can lift), their combat Skill, and
##   Item: a potion from their pack on themselves or a hero on the next tile (not on regiments).
## - Defend, End turn and Retreat act at once. Esc cancels a choice.
## - Click one of your tokens to select it; Orders gives it a standing order (Hold, Guard area,
##   Target, Kite) so it plays its own turns until you set it back to Manual. Auto battle (or the
##   A key) hands your whole army to the AI and back, at any time.

const MAP_ORIGIN: Vector2 = Vector2(12.0, 64.0)
const HEX_SIZE: float = 16.0
const PANEL_LEFT: float = 790.0
const AI_DELAY: float = 0.35
const MENU_SCENE: String = "res://scenes/battle/battle_menu.tscn"
const WORLD_SCENE: String = "res://scenes/world/world_map.tscn"
const TERRAIN_COLORS: Dictionary = {
	"open": Color(0.32, 0.44, 0.30),
	"rough": Color(0.52, 0.40, 0.22),
	"blocking": Color(0.14, 0.14, 0.16),
}
const PLAYER_SIDE: String = ArmyBattle.SIDE_A
const PLAYER_COLOR: Color = Color(0.28, 0.55, 0.95)
const FOE_COLOR: Color = Color(0.85, 0.30, 0.25)
const TYPE_LETTERS: Dictionary = {"infantry": "I", "ranged": "A", "cavalry": "C", "flyer": "F", "sappers": "S",
	"siege": "S", "beast": "B", "hero": "H"}

var battle: ArmyBattle
var seed_value: int = 1
## "" (move, or click an enemy to attack), or a choice waiting for a click: "attack", "rally" or
## "skill:<name>".
var mode: String = ""
var _busy: bool = false
## Your token whose details are shown and which Orders applies to.
var _selected_key: String = ""
var _shown_turn: String = ""

var _turn_label: Label
var _info_label: Label
var _hint_label: Label
var _log: RichTextLabel
var _buttons: Dictionary = {}
var _skill_menu: PopupMenu
var _orders_menu: PopupMenu
var _item_menu: PopupMenu
var _end_panel: PanelContainer
var _restart_button: Button
var _end_title: Label
var _end_text: Label


func _ready() -> void:
	_build_ui()
	if not WorldSession.battle.is_empty():
		_start_from_world()
		return
	_start(int(Time.get_unix_time_from_system()) % 100000)


## The world map sent this battle (you chose Fight): its armies, on the same field auto-resolve
## would have used.
func _start_from_world() -> void:
	var world: WorldState = WorldSession.world
	var player: WorldMover = world.mover(str(WorldSession.battle["player"])) if world != null else null
	var enemy: WorldMover = world.mover(str(WorldSession.battle["enemy"])) if world != null else null
	if player == null or enemy == null:
		WorldSession.battle = {}
		_start(int(Time.get_unix_time_from_system()) % 100000)
		return
	seed_value = int(WorldSession.battle["seed"])
	var errors: Array[String] = []
	battle = TestArmyFight.start(player.army, enemy.army, GameRng.from_seed(seed_value), {}, errors)
	_log.clear()
	_end_panel.visible = false
	mode = ""
	_selected_key = ""
	if battle == null:
		_hint_label.text = "The battle couldn't be built: " + " ".join(errors)
		return
	_restart_button.text = "Back to the world map"
	battle.event_logged.connect(_on_event)
	for event: Dictionary in battle.events:
		_on_event(event)
	_refresh()


func _from_world() -> bool:
	return not WorldSession.battle.is_empty()


# ----- setting up -----


func _start(new_seed: int) -> void:
	seed_value = new_seed
	var errors: Array[String] = []
	battle = TestArmyFight.build(seed_value, {}, errors)
	_log.clear()
	_end_panel.visible = false
	mode = ""
	_selected_key = ""
	if battle == null:
		_hint_label.text = "The test battle couldn't be built: " + " ".join(errors)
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
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	_turn_label = _label(column, 17)
	_info_label = _label(column, 13)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.custom_minimum_size = Vector2(0, 86)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	column.add_child(grid)
	for spec: Array in [["attack", "Attack"], ["skill", "Skill"], ["rally", "Rally"], ["item", "Item"], ["defend", "Defend"],
			["end", "End turn"], ["retreat", "Retreat"], ["orders", "Orders..."], ["auto", "Auto battle: off"]]:
		var button: Button = Button.new()
		button.text = str(spec[1])
		button.custom_minimum_size = Vector2(150, 32)
		button.pressed.connect(_on_button.bind(str(spec[0])))
		grid.add_child(button)
		_buttons[str(spec[0])] = button
	_hint_label = _label(column, 13)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.custom_minimum_size = Vector2(0, 40)
	_hint_label.modulate = Color(1.0, 0.92, 0.6)
	var log_title: Label = _label(column, 13)
	log_title.text = "Battle log"
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 12)
	column.add_child(_log)
	var menu_button: Button = Button.new()
	menu_button.text = "Map" if _from_world() else "Menu"
	menu_button.position = Vector2(1196.0, 14.0)
	menu_button.custom_minimum_size = Vector2(66, 26)
	menu_button.pressed.connect(_to_menu)
	layer.add_child(menu_button)
	_skill_menu = PopupMenu.new()
	_skill_menu.id_pressed.connect(_on_skill_chosen)
	layer.add_child(_skill_menu)
	_item_menu = PopupMenu.new()
	_item_menu.id_pressed.connect(_on_item_chosen)
	layer.add_child(_item_menu)
	_orders_menu = PopupMenu.new()
	_orders_menu.id_pressed.connect(_on_order_chosen)
	layer.add_child(_orders_menu)
	_end_panel = PanelContainer.new()
	_end_panel.position = Vector2(170.0, 170.0)
	_end_panel.custom_minimum_size = Vector2(460.0, 300.0)
	_end_panel.visible = false
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.96)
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
	_end_text = _label(end_column, 13)
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_text.custom_minimum_size = Vector2(440, 150)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	end_column.add_child(row)
	_restart_button = Button.new()
	_restart_button.text = "Restart (new battle)"
	_restart_button.custom_minimum_size = Vector2(0, 40)
	_restart_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_restart_button.pressed.connect(_on_restart)
	row.add_child(_restart_button)
	var back: Button = Button.new()
	back.text = "Menu"
	back.custom_minimum_size = Vector2(120, 40)
	back.pressed.connect(_to_menu)
	row.add_child(back)


func _label(parent: Control, font_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _on_restart() -> void:
	if _from_world():
		_back_to_world()
		return
	_start(randi() % 100000)


## Settle the battle on the world map and go back there.
func _back_to_world() -> void:
	var outcome: String = battle.outcome if battle != null and battle.is_over() else ArmyBattle.OUTCOME_RETREATED
	battle = null
	WorldSession.finish_battle(outcome)
	get_tree().change_scene_to_file(WORLD_SCENE)


func _to_menu() -> void:
	if _from_world():
		# Leaving a world battle half-way is retreating, which you can do on your own turn.
		if battle != null and not battle.is_over():
			var left: ActionResult = battle.retreat() if battle.current().side == ArmyBattle.SIDE_A else ActionResult.failure("")
			if not left.ok:
				_hint_label.text = "To leave this battle, retreat on one of your turns."
				return
		_back_to_world()
		return
	battle = null
	get_tree().change_scene_to_file(MENU_SCENE)


# ----- whose turn -----


func _player_turn() -> bool:
	return battle != null and not battle.is_over() and not _plays_itself(battle.current()) and not _busy


## The AI plays it (an enemy, or yours on auto battle), or it has a standing order.
func _plays_itself(fighter: ArmyFighter) -> bool:
	return fighter.controlled_by_ai or UnitOrders.has_order(fighter)


## Let the goblins (and your units on orders or auto battle) act, one at a time with a short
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
			acted = ArmyAI.take_turn(battle)
		else:
			acted = UnitOrders.take_turn(battle)
			if acted == null:
				_hint_label.text = "%s's target is gone, so its order ended." % battle.current().display_name()
				break
		if not acted.ok and not battle.is_over():
			battle.wait()
	_busy = false
	_refresh()


func _after_action(result: ActionResult) -> void:
	if not result.ok:
		_hint_label.text = result.message
		queue_redraw()
		return
	mode = ""
	_refresh()
	_run_ai()


func _refresh() -> void:
	queue_redraw()
	if battle == null:
		return
	if battle.is_over():
		_show_end()
		_turn_label.text = "Round %d: the battle is over" % battle.round_number
		_info_label.text = ""
		_hint_label.text = ("Back to the world map settles the battle there." if _from_world()
			else "Restart starts a new battle; Menu goes back to the fight list.")
		for button: Variant in _buttons.values():
			(button as Button).disabled = true
		return
	var actor: ArmyFighter = battle.current()
	var whose: String = "Your move: " if actor.side == PLAYER_SIDE else "Enemy turn: "
	_turn_label.text = "Round %d  |  %s%s" % [battle.round_number, whose, actor.display_name()]
	_info_label.text = _describe(actor)
	var mine: bool = _player_turn()
	for button: Variant in _buttons.values():
		(button as Button).disabled = not mine
	(_buttons["orders"] as Button).disabled = false
	(_buttons["auto"] as Button).disabled = false
	(_buttons["auto"] as Button).text = "Auto battle: %s (A)" % ("ON" if UnitOrders.side_auto(battle, PLAYER_SIDE) else "off")
	var turn_id: String = "%d:%d" % [battle.round_number, battle.turn_index]
	if mine and turn_id != _shown_turn:
		_selected_key = actor.key
		_shown_turn = turn_id
	var picked: ArmyFighter = battle.fighter(_selected_key)
	if mine and picked != null and picked != actor and picked.is_active():
		_info_label.text = _describe(picked)
	if mine:
		(_buttons["skill"] as Button).disabled = battle.skill_moves(actor).is_empty()
		(_buttons["rally"] as Button).disabled = not actor.is_hero()
		(_buttons["item"] as Button).disabled = not actor.is_hero() or actor.hero.consumables().is_empty()
		if mode.is_empty():
			_hint_label.text = "Click a blue tile to move (%d movement left), or a red-ringed enemy to attack." % battle.turn.movement_left
	elif mode != "order_target":
		_hint_label.text = "The goblins are moving..." if actor.side != PLAYER_SIDE else "%s acts on its own (%s)." % [
			actor.display_name(), "auto battle" if actor.controlled_by_ai else UnitOrders.describe(actor, battle)]


func _describe(fighter: ArmyFighter) -> String:
	var lines: PackedStringArray = PackedStringArray()
	var army: ArmyState = fighter.army
	if fighter.is_hero():
		var role: String = "commander" if fighter.is_commander() else army.kind_of(fighter.character().character_id)
		lines.append("%s (level %d %s, %s)  HP %d/%d" % [fighter.display_name(), fighter.hero.level(),
			fighter.hero.class_label(), role, fighter.hp(), fighter.max_hp()])
		var notes: PackedStringArray = PackedStringArray(["Leadership %d" % fighter.hero.stat("Leadership")])
		notes.append("Rally " + ("ready" if battle.ability_ready(fighter, "rally") else "ready in round %d" % int(fighter.cooldowns["rally"])))
		for skill_name: Variant in battle.skill_moves(fighter):
			notes.append("%s %s" % [skill_name, "ready" if battle.ability_ready(fighter, "skill:" + str(skill_name)) else "cooling down"])
		lines.append(", ".join(notes))
	else:
		var troop: TroopState = fighter.troop
		var stats: Dictionary = troop.stats()
		lines.append("%s (%s %s, %s)  %d/%d soldiers" % [fighter.display_name(), TroopCatalog.tier(troop.troop_id),
			TroopCatalog.type_name(troop.combat_type()).to_lower(), TroopCatalog.name_of(troop.troop_id),
			troop.soldiers(), troop.max_soldiers])
		lines.append("Speed %d, reach %d, armour %d%%, %.1f damage per soldier%s" % [fighter.speed(), fighter.reach(),
			int(stats["armour_percent"]), float(stats["damage_per_soldier"]), ", holding ground" if fighter.defending else ""])
	if fighter.side == PLAYER_SIDE:
		lines.append("Orders: %s" % UnitOrders.describe(fighter, battle))
	lines.append("%s: Leadership %d%s, strength %d%%" % [army.name, army.leadership(),
		" (leaderless)" if army.leaderless else "", roundi(battle.strength(fighter.side) * 100.0)])
	return "\n".join(lines)


func _show_end() -> void:
	var outcome: Dictionary = battle.result()
	var titles: Dictionary = {"victory": "Victory!", "defeat": "Defeat", "retreated": "You retreated", "stalemate": "Stalemate"}
	_end_title.text = str(titles.get(outcome["outcome"], str(outcome["outcome"])))
	var lines: PackedStringArray = PackedStringArray(["The battle lasted %d rounds." % battle.round_number])
	for side: String in [ArmyBattle.SIDE_A, ArmyBattle.SIDE_B]:
		var losses: Dictionary = (outcome["losses"] as Dictionary)[side] as Dictionary
		var total: int = 0
		for troop_name: Variant in losses:
			total += int(losses[troop_name])
		var fled: Array = (outcome["fled"] as Dictionary)[side] as Array
		var line: String = "%s lost %d soldiers" % [battle.army_of(side).name, total]
		if not fled.is_empty():
			line += "; fled: " + ", ".join(PackedStringArray(fled))
		lines.append(line + ".")
	for key: Variant in outcome["experience"] as Dictionary:
		lines.append("%s gains %d XP." % [battle.fighter(str(key)).display_name(), int((outcome["experience"] as Dictionary)[key])])
	var removed: PackedStringArray = (outcome["removed"] as Dictionary)[ArmyBattle.SIDE_A] as PackedStringArray
	if not removed.is_empty():
		lines.append("Gone from your army: %s." % ", ".join(removed))
	if bool((outcome["leaderless"] as Dictionary)[ArmyBattle.SIDE_A]):
		lines.append("Your army has no commander left and can only march home.")
	_end_text.text = "\n".join(lines)
	_end_panel.visible = true


func _on_event(event: Dictionary) -> void:
	var action: String = str(event["action"])
	var text: String = str(event["text"])
	if action == "turn" or action == "move":
		return
	var actor: ArmyFighter = battle.fighter(str(event["actor"])) if battle != null else null
	var color: String = "#e8e8e8"
	if actor != null:
		color = "#9cc2ff" if actor.side == ArmyBattle.SIDE_A else "#ff9c8f"
	if action in ["end", "experience", "round"]:
		color = "#ffe08a" if action != "round" else "#8a8a8a"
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
	var actor: ArmyFighter = battle.current()
	match which:
		"attack":
			if battle.targets(actor).is_empty():
				mode = ""
				_hint_label.text = "No enemy is in reach: move first, or pick another action."
			else:
				mode = "attack"
				_hint_label.text = "Attack: click a red-ringed enemy (Esc to cancel)."
		"rally":
			if battle.rally_targets(actor).is_empty():
				_hint_label.text = "No hurt regiment of yours within %d tiles to rally." % int(GameDataStore.shared().dict_value("army/troop_combat", "RALLY").get("range", 3))
			elif not battle.ability_ready(actor, "rally"):
				_hint_label.text = "Rally is ready again in round %d." % int(actor.cooldowns["rally"])
			else:
				mode = "rally"
				_hint_label.text = "Rally: click a green-ringed regiment (Esc to cancel)."
		"skill":
			_skill_menu.clear()
			var moves: Dictionary = battle.skill_moves(actor)
			var index: int = 0
			for skill_name: Variant in moves:
				var ready: bool = battle.ability_ready(actor, "skill:" + str(skill_name))
				_skill_menu.add_item("%s (%s)%s" % [skill_name, str(moves[skill_name]).replace("_", " "), "" if ready else " - not ready"], index)
				_skill_menu.set_item_metadata(index, str(skill_name))
				_skill_menu.set_item_disabled(index, not ready)
				index += 1
			_skill_menu.popup(Rect2i(Vector2i(int(PANEL_LEFT), 150), Vector2i(10, 10)))
		"item":
			_item_menu.clear()
			var stock: Dictionary = actor.hero.consumables() if actor.is_hero() else {}
			var index: int = 0
			for consumable_id: Variant in stock:
				_item_menu.add_item("%s ×%d" % [Consumables.name_of(str(consumable_id)), int(stock[consumable_id])], index)
				_item_menu.set_item_metadata(index, str(consumable_id))
				index += 1
			_item_menu.popup(Rect2i(Vector2i(int(PANEL_LEFT), 150), Vector2i(10, 10)))
		"defend":
			_after_action(battle.defend())
		"end":
			_after_action(battle.wait())
		"retreat":
			_after_action(battle.retreat())
	queue_redraw()


## Hand your whole army to the AI, or take it back.
func _toggle_auto() -> void:
	if battle == null or battle.is_over():
		return
	UnitOrders.set_side_auto(battle, PLAYER_SIDE, not UnitOrders.side_auto(battle, PLAYER_SIDE))
	mode = ""
	_refresh()
	_run_ai()


func _selected() -> ArmyFighter:
	var picked: ArmyFighter = battle.fighter(_selected_key) if battle != null else null
	if picked == null or not picked.is_active() or picked.side != PLAYER_SIDE:
		return null
	return picked


func _open_orders() -> void:
	if battle == null or battle.is_over():
		return
	var picked: ArmyFighter = _selected()
	if picked == null:
		_hint_label.text = "Click one of your tokens first, then Orders."
		return
	_orders_menu.clear()
	_orders_menu.add_item("Manual (no order)", 0)
	_orders_menu.add_item("Hold: stay put, attack what's in reach, else defend", 1)
	_orders_menu.add_item("Guard area: attack enemies within %d tiles, then return" % GameDataStore.shared().int_value("battle/battle_grid", "GUARD_RADIUS"), 2)
	_orders_menu.add_item("Target: hunt one enemy (click it next)", 3)
	_orders_menu.add_item("Kite: step back from enemies, then shoot", 4)
	_orders_menu.set_item_disabled(4, picked.reach() <= 1)
	_orders_menu.popup(Rect2i(Vector2i(int(PANEL_LEFT), 230), Vector2i(10, 10)))


func _on_order_chosen(id: int) -> void:
	var picked: ArmyFighter = _selected()
	if picked == null:
		return
	if id == 0:
		UnitOrders.clear(picked)
		_hint_label.text = "%s is back under your control." % picked.display_name()
	elif id == 3:
		mode = "order_target"
		_hint_label.text = "Target: click the enemy %s should hunt (Esc to cancel)." % picked.display_name()
		queue_redraw()
		return
	else:
		var given: ActionResult = UnitOrders.give(battle, picked, [UnitOrders.HOLD, UnitOrders.GUARD, UnitOrders.TARGET, UnitOrders.KITE][id - 1])
		_hint_label.text = given.message
	_refresh()
	_run_ai()


## Heroes of yours an item can reach: the hero acting and any hero on the next tile.
func _item_targets(actor: ArmyFighter) -> Array[ArmyFighter]:
	var result: Array[ArmyFighter] = []
	for each: ArmyFighter in battle.allies(actor):
		if each.is_hero() and each.is_active() and battle.distance(actor, each) <= 1:
			result.append(each)
	if not result.has(actor):
		result.append(actor)
	return result


func _on_item_chosen(id: int) -> void:
	if not _player_turn():
		return
	var consumable_id: String = str(_item_menu.get_item_metadata(_item_menu.get_item_index(id)))
	if _item_targets(battle.current()).size() == 1:
		_after_action(battle.use_item(consumable_id))
		return
	mode = "item:" + consumable_id
	_hint_label.text = "%s: click yourself or a green-ringed hero next to you (Esc to cancel)." % Consumables.name_of(consumable_id)
	queue_redraw()


func _on_skill_chosen(id: int) -> void:
	if not _player_turn():
		return
	var skill_name: String = str(_skill_menu.get_item_metadata(_skill_menu.get_item_index(id)))
	var move: String = str(battle.skill_moves(battle.current()).get(skill_name, ""))
	if move == "second_wind" or move == "steadfast":
		_after_action(battle.use_skill(skill_name))
		return
	mode = "skill:" + skill_name
	_hint_label.text = "%s: click a red-ringed enemy (Esc to cancel)." % skill_name
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE and not mode.is_empty():
			mode = ""
			_refresh()
		elif key.pressed and not key.echo and key.keycode == KEY_A:
			_toggle_auto()
		return
	if not (event is InputEventMouseButton):
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or battle == null or battle.is_over():
		return
	var cell: Vector2i = _cell_at(click.position)
	if cell == HexGrid.NO_CELL:
		return
	var actor: ArmyFighter = battle.current()
	var who: ArmyFighter = battle.fighter(battle.map.occupant_at(cell)) if battle.map.is_occupied(cell) else null
	if mode == "order_target":
		if who != null and who.side != PLAYER_SIDE and _selected() != null:
			var given: ActionResult = UnitOrders.give(battle, _selected(), UnitOrders.TARGET, who.key)
			mode = ""
			_hint_label.text = given.message
			_refresh()
			_run_ai()
		else:
			_hint_label.text = "Click an enemy to hunt, or press Esc to cancel."
		return
	if not _player_turn():
		# Not your move: you can still look at tokens and pick one of yours for Orders.
		if who != null:
			if who.side == PLAYER_SIDE:
				_selected_key = who.key
			_info_label.text = _describe(who)
		return
	if mode.begins_with("item:"):
		if who != null and who.side == actor.side:
			_after_action(battle.use_item(mode.trim_prefix("item:"), who.key))
		else:
			_hint_label.text = "Click yourself or a green-ringed hero, or press Esc to cancel."
		return
	if mode == "rally":
		if who != null and who.side == actor.side:
			_after_action(battle.rally(who.key))
		else:
			_hint_label.text = "Click a green-ringed regiment, or press Esc to cancel."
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
		if who.side == PLAYER_SIDE:
			_selected_key = who.key
		_info_label.text = _describe(who)
		queue_redraw()
		return
	if battle.reachable_cells().has(cell):
		var moved: ActionResult = battle.move(cell)
		if not moved.ok:
			_hint_label.text = moved.message
		_refresh()
	else:
		_hint_label.text = "%s: %s ground; you can't move there now." % [battle.map.grid.label_of(cell), battle.map.terrain_at(cell)]


# ----- drawing -----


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
	var font: Font = ThemeDB.fallback_font
	var mine: bool = _player_turn()
	var actor: ArmyFighter = battle.current()
	var reach: Dictionary = battle.reachable_cells() if mine else {}
	var targets: Array[ArmyFighter] = []
	var rallied: Array[ArmyFighter] = []
	if mode == "order_target":
		targets = battle.opponents(actor) if actor.side == PLAYER_SIDE else battle.opponents(battle.units[0])
	elif mine and mode == "rally":
		rallied = battle.rally_targets(actor)
	elif mine and mode.begins_with("item:"):
		rallied = _item_targets(actor)
	elif mine:
		targets = battle.targets(actor)
	for cell: Vector2i in battle.map.grid.all_cells():
		var center: Vector2 = _center(cell)
		var corners: PackedVector2Array = HexGrid.hex_corners(center, HEX_SIZE - 0.5)
		var fill: Color = TERRAIN_COLORS.get(battle.map.terrain_at(cell), Color.GRAY) as Color
		if reach.has(cell):
			fill = fill.lerp(Color(0.35, 0.55, 1.0), 0.5)
		draw_colored_polygon(corners, fill)
		var outline: PackedVector2Array = corners.duplicate()
		outline.append(corners[0])
		draw_polyline(outline, Color(0, 0, 0, 0.35), 1.0)
	for fighter: ArmyFighter in battle.units:
		if fighter.fled and fighter.last_cell != HexGrid.NO_CELL and not battle.map.is_occupied(fighter.last_cell):
			var spot: Vector2 = _center(fighter.last_cell)
			draw_arc(spot, HEX_SIZE * 0.6, 0.0, TAU, 20, Color(0.85, 0.85, 0.85, 0.7), 1.5)
			draw_string(font, spot + Vector2(-HEX_SIZE * 0.6, HEX_SIZE * 0.25), "fled", HORIZONTAL_ALIGNMENT_CENTER,
				HEX_SIZE * 1.2, 9, Color(0.9, 0.9, 0.9, 0.85))
	for fighter: ArmyFighter in battle.units:
		if not battle.map.has_occupant(fighter.key):
			continue
		var center: Vector2 = _center(battle.cell_of(fighter))
		var color: Color = PLAYER_COLOR if fighter.side == ArmyBattle.SIDE_A else FOE_COLOR
		if fighter == actor and not battle.is_over():
			draw_circle(center, HEX_SIZE * 0.95, Color(1.0, 0.95, 0.4, 0.6))
		if fighter.is_hero():
			var diamond: PackedVector2Array = PackedVector2Array([center + Vector2(0, -HEX_SIZE * 0.8),
				center + Vector2(HEX_SIZE * 0.8, 0), center + Vector2(0, HEX_SIZE * 0.8), center + Vector2(-HEX_SIZE * 0.8, 0)])
			draw_colored_polygon(diamond, color.lightened(0.15))
			diamond.append(diamond[0])
			draw_polyline(diamond, Color(1.0, 0.85, 0.3) if fighter.is_commander() else Color(0, 0, 0, 0.7), 2.0)
		else:
			draw_circle(center, HEX_SIZE * 0.72, color)
			draw_arc(center, HEX_SIZE * 0.72, 0.0, TAU, 24, Color(0, 0, 0, 0.6), 1.5)
		if targets.has(fighter):
			draw_arc(center, HEX_SIZE * 0.92, 0.0, TAU, 24, Color(1.0, 0.2, 0.2), 2.5)
		if rallied.has(fighter):
			draw_arc(center, HEX_SIZE * 0.92, 0.0, TAU, 24, Color(0.3, 1.0, 0.4), 2.5)
		var label: String = str(TYPE_LETTERS.get(fighter.combat_type(), "?"))
		if not fighter.is_hero():
			label = str(fighter.soldiers())
		draw_string(font, center + Vector2(-HEX_SIZE, HEX_SIZE * 0.22), label, HORIZONTAL_ALIGNMENT_CENTER,
			HEX_SIZE * 2.0, 11 if fighter.is_hero() or fighter.soldiers() < 100 else 9, Color.WHITE)
		if not fighter.is_hero():
			draw_string(font, center + Vector2(-HEX_SIZE, -HEX_SIZE * 0.82), str(TYPE_LETTERS.get(fighter.combat_type(), "?")),
				HORIZONTAL_ALIGNMENT_CENTER, HEX_SIZE * 2.0, 8, Color(1, 1, 1, 0.75))
		var bar: Rect2 = Rect2(center + Vector2(-HEX_SIZE * 0.7, HEX_SIZE * 0.62), Vector2(HEX_SIZE * 1.4, 3.0))
		draw_rect(bar, Color(0.25, 0.05, 0.05))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * fighter.hp_ratio(), bar.size.y)), Color(0.3, 0.9, 0.35))
		if fighter.defending:
			draw_arc(center, HEX_SIZE * 0.5, PI * 1.1, PI * 1.9, 8, Color(0.8, 0.9, 1.0), 2.0)
		if fighter.key == _selected_key and fighter.side == PLAYER_SIDE:
			draw_arc(center, HEX_SIZE * 1.0, 0.0, TAU, 24, Color(1, 1, 1, 0.8), 1.0)
		var order_letter: String = UnitOrders.letter(fighter)
		if fighter.controlled_by_ai and fighter.side == PLAYER_SIDE and order_letter.is_empty():
			order_letter = "A"
		if not order_letter.is_empty():
			draw_rect(Rect2(center + Vector2(HEX_SIZE * 0.35, -HEX_SIZE * 0.95), Vector2(10, 11)), Color(0.1, 0.1, 0.1, 0.85))
			draw_string(font, center + Vector2(HEX_SIZE * 0.35 + 1.0, -HEX_SIZE * 0.95 + 9.0), order_letter,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.9, 0.3))
	_draw_turn_order(font)


## The turn order across the top: everyone still in the fight, the one acting now first.
func _draw_turn_order(font: Font) -> void:
	draw_string(font, Vector2(MAP_ORIGIN.x, 20.0), "Turn order (seed %d): each army's regiments act right after its first hero.  I infantry, A archers, C cavalry, H hero" % seed_value,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.85, 0.85))
	var x: float = MAP_ORIGIN.x
	var upcoming: Array[ArmyFighter] = battle.upcoming()
	for step: int in range(upcoming.size()):
		var fighter: ArmyFighter = upcoming[step]
		if x > PANEL_LEFT - 70.0:
			break
		var color: Color = PLAYER_COLOR if fighter.side == ArmyBattle.SIDE_A else FOE_COLOR
		var chip: Rect2 = Rect2(Vector2(x, 28.0), Vector2(68.0, 22.0))
		draw_rect(chip, color.darkened(0.25 if step > 0 else 0.0))
		if step == 0 and not battle.is_over():
			draw_rect(chip, Color(1.0, 0.95, 0.4), false, 2.0)
		draw_string(font, chip.position + Vector2(3.0, 15.0), fighter.display_name().trim_prefix("Goblin "),
			HORIZONTAL_ALIGNMENT_LEFT, 64.0, 11, Color.WHITE)
		x += 71.0
