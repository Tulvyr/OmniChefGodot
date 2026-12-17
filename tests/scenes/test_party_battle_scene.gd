# The battle screen's Attack button: it always waits for you to click a target, even when only
# one enemy is in reach, and Esc cancels it. Clicking an enemy directly still attacks at once.
extends GdUnitTestSuite

const KIT: GDScript = preload("res://tests/battle/battle_test_kit.gd")
const SCENE: String = "res://scenes/battle/party_battle.tscn"


func after_test() -> void:
	GameDataStore.reset_shared()


## The screen (not added to the tree, so no AI turns run) showing Hero next to a 1-HP Foe.
func _screen(foe_at: String = "F6") -> Node2D:
	var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
	screen.call("_build_ui")
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 5})
	var foe: CharacterState = KIT.hero("Foe", {}, {"hp": 1})
	screen.set("battle", KIT.battle([[hero, "E6"]], [[foe, foe_at]], KIT.rolls(0.99)))
	return screen


## The same fight with a Mage who knows some words, and a Friend beside her.
func _spell_screen(foe_at: String = "F8") -> Node2D:
	var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
	screen.call("_build_ui")
	var mage: CharacterState = KIT.hero("Mage", {"Intellect": 60, "Agility": 50}, {"true_words": ["Koth", "Dral", "Ash", "Shul"], "weapon": {}, "hp": 20})
	screen.set("battle", KIT.battle([[mage, "F6"], [KIT.hero("Friend", {}, {"hp": 10}), "E6"]],
		[[KIT.hero("Foe", {}, {"level": 20}), foe_at], [KIT.hero("Other", {}, {"level": 20}), "G8"]], [], {"ai_foes": false}))
	return screen


func _speak(screen: Node2D, phrase: String) -> Button:
	screen.call("_on_button", "cast")
	var panel: SpellPanel = screen.get("_spell_panel") as SpellPanel
	assert_bool(panel.visible).is_true()
	panel.set_phrase(phrase)
	return panel.find_child("ConfirmSpell", true, false) as Button


func _click(screen: Node2D, label: String) -> void:
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = screen.call("_center", battle.map.grid.cell_of(label)) as Vector2
	screen.call("_unhandled_input", click)


func _press_escape(screen: Node2D) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	screen.call("_unhandled_input", key)


func test_attack_waits_for_a_target_even_with_one_enemy_in_reach() -> void:
	var screen: Node2D = _screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var before: int = battle.events.size()
	screen.call("_on_button", "attack")
	assert_str(str(screen.get("mode"))).is_equal("attack")
	assert_int(battle.events.size()).is_equal(before)
	assert_int(battle.fighter("foe").hp()).is_equal(1)
	_press_escape(screen)
	assert_str(str(screen.get("mode"))).is_equal("")
	screen.call("_on_button", "attack")
	_click(screen, "F6")
	assert_str(battle.outcome).is_equal(PartyBattle.OUTCOME_VICTORY)


func test_attack_mode_ignores_clicks_on_empty_tiles() -> void:
	var screen: Node2D = _screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	screen.call("_on_button", "attack")
	_click(screen, "D6")
	assert_str(battle.map.grid.label_of(battle.cell_of(battle.fighter("hero")))).is_equal("E6")
	assert_str(str(screen.get("mode"))).is_equal("attack")


func test_attack_with_no_enemy_in_reach_stays_out_of_target_mode() -> void:
	var screen: Node2D = _screen("J6")
	screen.call("_on_button", "attack")
	assert_str(str(screen.get("mode"))).is_equal("")


func test_clicking_an_enemy_directly_still_attacks() -> void:
	var screen: Node2D = _screen()
	_click(screen, "F6")
	assert_str((screen.get("battle") as PartyBattle).outcome).is_equal(PartyBattle.OUTCOME_VICTORY)


func test_casting_at_an_enemy_waits_for_a_click() -> void:
	var screen: Node2D = _spell_screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var hp: int = battle.fighter("foe").hp()
	var confirm: Button = _speak(screen, "Koth strikes him")
	assert_str(confirm.text).is_equal("Choose a target")
	confirm.pressed.emit()
	assert_str(str(screen.get("mode"))).is_equal("spell")
	_click(screen, "E6")  # a friend isn't a target for a spell that harms
	assert_int(battle.fighter("foe").hp()).is_equal(hp)
	_click(screen, "F8")
	assert_int(battle.fighter("foe").hp()).is_less(hp)
	assert_str(str(screen.get("mode"))).is_equal("")


func test_a_spell_about_yourself_is_cast_at_once() -> void:
	var screen: Node2D = _spell_screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	var confirm: Button = _speak(screen, "Dral heals me")
	assert_str(confirm.text).is_equal("Cast")
	confirm.pressed.emit()
	assert_int(battle.fighter("mage").hp()).is_greater(20)


func test_healing_an_ally_by_click() -> void:
	var screen: Node2D = _spell_screen()
	_speak(screen, "Dral heals him").pressed.emit()
	_click(screen, "E6")
	assert_int((screen.get("battle") as PartyBattle).fighter("friend").hp()).is_greater(10)


func test_a_spell_for_two_goes_off_at_the_second_click_or_on_enter() -> void:
	for use_enter: bool in [false, true]:
		var screen: Node2D = _spell_screen()
		var battle: PartyBattle = screen.get("battle") as PartyBattle
		_speak(screen, "Koth burns the goblin and the orc").pressed.emit()
		_click(screen, "F8")
		assert_str(battle.current().key).is_equal("mage")
		if use_enter:
			var key: InputEventKey = InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = true
			screen.call("_unhandled_input", key)
		else:
			_click(screen, "G8")
		assert_str(str(battle.events.filter(func(e: Dictionary) -> bool: return e["action"] == "cast").size())).is_equal("1")


func test_the_panel_explains_what_is_wrong() -> void:
	var screen: Node2D = _spell_screen("F12")
	var panel: SpellPanel = screen.get("_spell_panel") as SpellPanel
	for case: Array in [["Thir reveals him", "aren't in the game yet"], ["Thran strikes him", "doesn't know Thran"], ["hello", "True Word"]]:
		assert_bool(_speak(screen, str(case[0])).disabled).override_failure_message(str(case)).is_true()
		assert_str((panel.get("_preview") as Label).text).contains(str(case[1]))
	_press_escape(screen)
	assert_bool(panel.visible).is_false()


func test_an_enemy_out_of_reach_can_not_be_chosen() -> void:
	var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
	screen.call("_build_ui")
	var mage: CharacterState = KIT.hero("Mage", {"Intellect": 60, "Agility": 50}, {"true_words": ["Koth"], "weapon": {}})
	screen.set("battle", KIT.battle([[mage, "F1"]], [[KIT.hero("Foe"), "F12"]]))
	assert_bool(_speak(screen, "Koth strikes him").disabled).is_true()
	assert_str(((screen.get("_spell_panel") as SpellPanel).get("_preview") as Label).text).contains("in reach")


func test_the_test_heroes_know_words_with_ready_made_phrases() -> void:
	for spec: Variant in GameDataStore.shared().array_value("battle/test_fight", "PARTY"):
		var words: Array = (spec as Dictionary).get("true_words", []) as Array
		assert_array(words).is_not_empty()
		for word: Variant in words:
			assert_int(SpellPhrases.for_word(TrueWords.find_id(str(word))).size()).override_failure_message(str(word)).is_greater(1)


# ----- abilities -----


## A level 50 Fighter at E6 with a Foe beside her at F6.
func _fighter_screen(exotic: String = "martial.flow") -> Node2D:
	var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
	screen.call("_build_ui")
	var hero: CharacterState = KIT.hero("Hero", {"Agility": 20, "Vitality": 40},
		{"level": 50, "class_id": "fighter", "subclass": "fighter.field_marshal", "exotic": exotic})
	screen.set("battle", KIT.battle([[hero, "E6"], [KIT.hero("Friend"), "C6"]], [[KIT.hero("Foe", {"Vitality": 60}, {"level": 50}), "F6"]],
		KIT.rolls(0.99, 300), {"ai_foes": false}))
	return screen


func _ability(screen: Node2D, id: String) -> Button:
	screen.call("_on_button", "abilities")
	return (screen.get("_ability_panel") as AbilityPanel).find_child("Use_" + id.replace(".", "_"), true, false) as Button


func test_the_abilities_panel_lists_what_the_fighter_has_and_why_not() -> void:
	var screen: Node2D = _fighter_screen()
	screen.call("_refresh")
	assert_bool(((screen.get("_buttons") as Dictionary)["abilities"] as Button).disabled).is_false()
	assert_bool(_ability(screen, "fighter.feint").disabled).is_false()
	assert_bool(_ability(screen, "martial.flow.burst").disabled).is_true()
	assert_bool(_ability(screen, "fighter.field_marshal.ultimate").disabled).is_true()
	assert_object(_ability(screen, "martial.presence.rally")).is_null()


func test_abilities_act_at_once_or_wait_for_a_target_or_a_tile() -> void:
	var screen: Node2D = _fighter_screen()
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	_ability(screen, "fighter.feint").pressed.emit()
	assert_str(str(screen.get("mode"))).is_equal("ability:fighter.feint")
	_click(screen, "C6")
	assert_bool(battle.fighter("foe").has_condition("feinted")).is_false()
	_click(screen, "F6")
	assert_bool(battle.fighter("foe").has_condition("feinted")).is_true()
	assert_str(str(screen.get("mode"))).is_equal("")
	assert_str(battle.current().key).is_equal("hero")
	screen = _fighter_screen()
	battle = screen.get("battle") as PartyBattle
	_ability(screen, "fighter.reposition").pressed.emit()
	_click(screen, "D6")
	assert_str(battle.map.grid.label_of(battle.cell_of(battle.fighter("hero")))).is_equal("D6")
	screen = _fighter_screen()
	battle = screen.get("battle") as PartyBattle
	_ability(screen, "fighter.brace").pressed.emit()
	assert_bool(battle.fighter("hero").has_condition("braced")).is_true()


func test_a_field_marshal_picks_who_carries_the_presence() -> void:
	var screen: Node2D = _fighter_screen("martial.presence")
	var battle: PartyBattle = screen.get("battle") as PartyBattle
	_ability(screen, "martial.presence.rally").pressed.emit()
	_click(screen, "C6")
	assert_str(battle.fighter("hero").resource.anchor).is_equal("friend")


func test_the_cast_panel_offers_shapes_only_with_spellshape() -> void:
	for exotic: String in ["", "arcane.spellshape"]:
		var screen: Node2D = auto_free((load(SCENE) as PackedScene).instantiate()) as Node2D
		screen.call("_build_ui")
		var mage: CharacterState = KIT.hero("Mage", {"Intellect": 60, "Agility": 50}, {"level": 30, "class_id": "wizard", "exotic": exotic, "true_words": ["Koth"], "weapon": {}})
		var battle: PartyBattle = KIT.battle([[mage, "C5"]], [[KIT.hero("Near", {}, {"level": 30}), "D5"], [KIT.hero("Far", {}, {"level": 30}), "E5"]], KIT.rolls(0.99, 100), {"ai_foes": false})
		screen.set("battle", battle)
		var confirm: Button = _speak(screen, "Koth strikes him")
		var shapes: OptionButton = (screen.get("_spell_panel") as SpellPanel).find_child("Shape", true, false) as OptionButton
		assert_bool(shapes.visible).is_equal(not exotic.is_empty())
		if exotic.is_empty():
			continue
		for index: int in shapes.item_count:
			if str(shapes.get_item_metadata(index)) == "line":
				shapes.select(index)
		confirm.pressed.emit()
		_click(screen, "D5")
		assert_int(battle.fighter("far").hp()).is_less(battle.fighter("far").max_hp())
