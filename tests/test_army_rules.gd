# The troop-fleeing settings in data/army/army_rules.json exist and are sensible.
extends GdUnitTestSuite


func _rules() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/army/army_rules.json")) as Dictionary


func test_flee_settings_present_and_in_range() -> void:
	var rules: Dictionary = _rules()
	for key: String in ["flee_loss_threshold", "flee_base_chance", "flee_min_chance"]:
		assert_bool(rules.has(key)).override_failure_message("missing %s" % key).is_true()
		assert_float(float(rules[key])).is_between(0.0, 1.0)
	assert_float(float(rules["flee_min_chance"])).is_less_equal(float(rules["flee_base_chance"]))
	assert_float(float(rules["flee_leadership_half_point"])).is_greater(0.0)
