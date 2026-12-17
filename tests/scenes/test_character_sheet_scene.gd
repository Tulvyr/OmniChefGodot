# The character sheet: what it shows, class path choices, free points, the testing bar, and the
# ways in from the menu and the world map.
extends GdUnitTestSuite

const MENU: String = "res://scenes/battle/battle_menu.tscn"


func after_test() -> void:
	CharacterSheetSession.reset()
	WorldSession.world = null


## The sheet for the test hero. [param testing] adds the testing bar, as in the editor.
func _sheet(testing: bool = true) -> Control:
	CharacterSheetSession.show_test_character()
	var sheet: Control = auto_free((load(CharacterSheetSession.SCENE) as PackedScene).instantiate()) as Control
	sheet.set("testing_tools", testing)
	add_child(sheet)
	return sheet


func _hero(sheet: Control) -> CharacterState:
	return sheet.get("character") as CharacterState


func _press(sheet: Control, button_name: String, under: String = "") -> void:
	var root: Node = sheet if under.is_empty() else sheet.find_child(under, true, false)
	var button: Button = root.find_child(button_name, true, false) as Button
	assert_object(button).override_failure_message("No button %s" % button_name).is_not_null()
	if button != null:
		assert_bool(button.disabled).is_false()
		button.pressed.emit()


func _all_text(root: Node) -> String:
	var lines: PackedStringArray = PackedStringArray()
	for label: Node in root.find_children("*", "Label", true, false):
		lines.append((label as Label).text)
	return "\n".join(lines)


func _tier_text(sheet: Control, tier: String) -> String:
	return _all_text(sheet.find_child("Tier_" + tier, true, false))


func test_it_shows_the_whole_character() -> void:
	var sheet: Control = _sheet()
	var hero: CharacterState = _hero(sheet)
	var text: String = _all_text(sheet)
	assert_str(text).contains("Test Hero, level 1 Adventurer")
	for part: String in ["HP %d / %d" % [hero.hp, hero.max_hp()], "Mana %d / %d" % [hero.mana, hero.max_mana()],
			"XP 0 / %d" % hero.experience_to_next_level(), "Title: Commoner", "Iron Longsword", "Healing Potion ×2",
			"Heavy Swing, rank 1 (Strength)", "Koth, level 1"]:
		assert_str(text).contains(part)
	for stat: String in StatFormulas.all_stats():
		assert_str(text).contains(stat)


func test_every_tier_is_listed_with_its_unlock_level() -> void:
	var sheet: Control = _sheet()
	assert_str(_tier_text(sheet, "origin")).contains("Adventurer")
	for tier: String in ClassPathCatalog.ids("tiers"):
		if tier != "origin":
			assert_str(_tier_text(sheet, tier)).contains("Opens at level %d" % ClassPathCatalog.tier_level(tier))


func test_the_class_path_can_be_chosen_from_level_1_to_the_last_tier() -> void:
	var sheet: Control = _sheet()
	var hero: CharacterState = _hero(sheet)
	for step: Array in [["discipline", "martial"], ["class", "fighter"], ["subclass", "fighter.weapon_savant"], ["exotic", "martial.flow"]]:
		_press(sheet, "AddToUnlock")
		assert_int(hero.level).is_equal(ClassPathCatalog.tier_level(str(step[0])))
		_press(sheet, "Choose", "Tier_" + str(step[0]))
		_press(sheet, "Option_" + str(step[1]).replace(".", "_"))
		_press(sheet, "ConfirmChoice")
		assert_str(str(hero.class_path.tier_status(str(step[0]), hero.level)["id"])).is_equal(str(step[1]))
		assert_object(sheet.find_child("Picker", true, false)).is_null()
	assert_str(_all_text(sheet)).contains("level 30 Fighter")
	assert_str(_tier_text(sheet, "class")).contains("Signature: Technique")
	assert_str(_tier_text(sheet, "exotic")).contains("Resonance")
	for _i: int in 2:
		_press(sheet, "AddToUnlock")
	assert_str(_tier_text(sheet, "path_ultimate")).contains("Weapon Savant Ultimate")
	assert_str(_tier_text(sheet, "class_ultimate")).contains("Hundred Techniques")
	for _i: int in 4:
		_press(sheet, "AddToUnlock")
	assert_int(hero.level).is_equal(90)
	assert_str(_tier_text(sheet, "apotheosis")).contains("Not in the game yet")


func test_closing_the_list_chooses_nothing() -> void:
	var sheet: Control = _sheet()
	_press(sheet, "Add5")
	_press(sheet, "Choose", "Tier_discipline")
	assert_bool((sheet.find_child("ConfirmChoice", true, false) as Button).disabled).is_true()
	_press(sheet, "Option_arcane")
	_press(sheet, "CancelChoice")
	assert_str(_hero(sheet).class_path.discipline()).is_empty()


func test_a_tier_waits_for_the_choice_before_it() -> void:
	var path: ClassPath = ClassPath.new()
	assert_str(str(path.tier_status("subclass", 1)["state"])).is_equal("locked")
	assert_str(str(path.tier_status("class", 50)["state"])).is_equal("open")
	for tier: String in ["subclass", "exotic", "path_ultimate", "class_ultimate"]:
		assert_str(str(path.tier_status(tier, 50)["state"])).override_failure_message(tier).is_equal("waiting")


func test_free_points_are_spent_only_when_confirmed() -> void:
	var sheet: Control = _sheet()
	var hero: CharacterState = _hero(sheet)
	var strength: int = int(hero.base_stats["Strength"])
	assert_object(sheet.find_child("PlusStrength", true, false)).is_null()  # no points yet
	_press(sheet, "Add1")
	_press(sheet, "Add1")
	_press(sheet, "PlusStrength")
	_press(sheet, "PlusWill")
	assert_int(hero.free_points).is_equal(2)
	assert_bool((sheet.find_child("PlusStrength", true, false) as Button).disabled).is_true()
	_press(sheet, "UndoPoints")
	_press(sheet, "PlusStrength")
	_press(sheet, "ConfirmPoints")
	assert_int(int(hero.base_stats["Strength"])).is_equal(strength + 1)
	assert_int(hero.free_points).is_equal(1)


func test_without_the_editor_there_is_no_way_to_add_levels() -> void:
	var sheet: Control = _sheet(false)
	assert_object(sheet.find_child("LevelTester", true, false)).is_null()
	for button: Node in sheet.find_children("*", "Button", true, false):
		assert_str((button as Button).text.to_lower()).not_contains("level")
	# The switch is Godot's "editor" feature, which no exported game has.
	assert_bool(LevelTester.available()).is_equal(OS.has_feature("editor"))


func test_levels_stop_at_the_cap() -> void:
	var sheet: Control = _sheet()
	for _i: int in 12:
		_press(sheet, "Add10")
	assert_int(_hero(sheet).level).is_equal(Progression.max_level())
	assert_str(_all_text(sheet)).contains("Level cap reached")


func test_the_world_map_shows_all_your_heroes() -> void:
	assert_bool(WorldSession.start_new(21, "small")).is_true()
	var heroes: Array[CharacterState] = WorldSession.world.player_heroes()
	assert_int(heroes.size()).is_equal(4)  # the party's three and the army's commander
	CharacterSheetSession.show_characters(heroes, "res://scenes/world/world_map.tscn")
	var sheet: Control = auto_free((load(CharacterSheetSession.SCENE) as PackedScene).instantiate()) as Control
	add_child(sheet)
	assert_str(_all_text(sheet)).contains(heroes[0].name)
	sheet.call("show_character", heroes[1])
	assert_str(_all_text(sheet)).contains("%s, level" % heroes[1].name)


func test_the_menu_has_a_way_in() -> void:
	var menu: Control = auto_free((load(MENU) as PackedScene).instantiate()) as Control
	add_child(menu)
	assert_object(menu.find_child("SheetButton", true, false)).is_not_null()
