# Checks the RPG data pulled out of the Python code (tools/export_rpg_data.py) into res://data/rpg.
extends GdUnitTestSuite

const RPG: String = "res://data/rpg"
const EXPORTED: Array[String] = [
	"constants", "items", "enemies", "creatures", "class_passives", "gear_perks", "consumables",
	"loot", "progression", "character", "battle", "battle_ai", "regeneration",
]


func _load(file_name: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RPG.path_join(file_name + ".json")))
	assert_bool(parsed is Dictionary).override_failure_message("%s.json is not an object" % file_name).is_true()
	return parsed as Dictionary


func test_every_exported_file_exists_and_is_not_empty() -> void:
	for file_name: String in EXPORTED:
		assert_bool(FileAccess.file_exists(RPG.path_join(file_name + ".json"))).override_failure_message("missing %s.json" % file_name).is_true()
		assert_bool(_load(file_name).is_empty()).override_failure_message("%s.json is empty" % file_name).is_false()


func test_core_constants() -> void:
	var constants: Dictionary = _load("constants")
	assert_int(int(constants["MAX_LEVEL"])).is_equal(100)
	assert_array(constants["PRIMARY_STATS"]).contains_exactly(["Strength", "Agility", "Vitality", "Intellect", "Will"])
	assert_array(constants["SECONDARY_STATS"]).has_size(5)
	assert_array(constants["CLASSES"]).has_size(20)
	assert_array(constants["QUALITIES"]).contains(["Common", "Legendary"])


func test_every_class_has_a_passive_and_stat_weights() -> void:
	var constants: Dictionary = _load("constants")
	var passives: Dictionary = _load("class_passives")["CLASS_PASSIVES"]
	var weights: Dictionary = constants["CLASS_STAT_WEIGHTS"]
	for class_name_: Variant in constants["CLASSES"]:
		assert_bool(passives.has(class_name_)).override_failure_message("no passive for %s" % class_name_).is_true()
		assert_bool(weights.has(class_name_)).override_failure_message("no stat weights for %s" % class_name_).is_true()


func test_every_enemy_type_has_a_template() -> void:
	var enemies: Dictionary = _load("enemies")
	var templates: Dictionary = enemies["ENEMY_TEMPLATES"]
	for enemy_type: Variant in enemies["ENEMY_TYPES"]:
		assert_bool(templates.has(enemy_type)).override_failure_message("no template for %s" % enemy_type).is_true()
		var template: Dictionary = templates[enemy_type]
		assert_int((template["stat_weights"] as Dictionary).size()).is_equal(10)


func test_consumables_and_loot_agree() -> void:
	var consumables: Dictionary = _load("consumables")["CONSUMABLES"]
	assert_bool(consumables.has("healing_potion")).is_true()
	for item_id: Variant in (_load("loot")["CONSUMABLE_WEIGHTS"] as Dictionary).keys():
		assert_bool(consumables.has(item_id)).override_failure_message("loot drops unknown consumable %s" % item_id).is_true()


func test_gear_perks_live_in_rpg_tables() -> void:
	var tables: Dictionary = _load("rpg_tables")
	assert_bool((tables["gear_perks"]["perks"] as Dictionary).is_empty()).is_false()
