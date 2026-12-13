# Every JSON file under res://data must parse, so a broken data file fails the tests.
extends GdUnitTestSuite

const DATA_ROOT: String = "res://data"
const AREAS: Array[String] = ["rpg", "army", "world", "town", "npc", "champions", "encounters"]


func _json_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	for file_name: String in DirAccess.get_files_at(dir_path):
		if file_name.ends_with(".json"):
			found.append(dir_path.path_join(file_name))
	for sub: String in DirAccess.get_directories_at(dir_path):
		found.append_array(_json_files(dir_path.path_join(sub)))
	return found


func test_every_area_folder_exists() -> void:
	for area: String in AREAS:
		assert_bool(DirAccess.dir_exists_absolute(DATA_ROOT.path_join(area))).override_failure_message("missing data/%s" % area).is_true()


func test_data_files_copied() -> void:
	# 48 JSON files copied from Python, plus 13 pulled out of Python code by tools/export_rpg_data.py.
	assert_int(_json_files(DATA_ROOT).size()).is_greater_equal(61)


func test_every_json_file_parses() -> void:
	for path: String in _json_files(DATA_ROOT):
		var json: JSON = JSON.new()
		var err: Error = json.parse(FileAccess.get_file_as_string(path))
		assert_int(err).override_failure_message("%s: line %d: %s" % [path, json.get_error_line(), json.get_error_message()]).is_equal(OK)
		assert_bool(json.data is Dictionary or json.data is Array).override_failure_message("%s is not an object or list" % path).is_true()
