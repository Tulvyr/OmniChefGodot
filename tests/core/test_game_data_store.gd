# The data loader: loads every file, and reports bad files and missing keys clearly.
extends GdUnitTestSuite

const SCRATCH: String = "user://test_game_data_store"


func before_test() -> void:
	_clear_scratch()
	DirAccess.make_dir_recursive_absolute(SCRATCH.path_join("army"))


func after_test() -> void:
	_clear_scratch()
	GameDataStore.reset_shared()


func _clear_scratch() -> void:
	if not DirAccess.dir_exists_absolute(SCRATCH):
		return
	for sub: String in DirAccess.get_directories_at(SCRATCH):
		for file_name: String in DirAccess.get_files_at(SCRATCH.path_join(sub)):
			DirAccess.remove_absolute(SCRATCH.path_join(sub).path_join(file_name))
		DirAccess.remove_absolute(SCRATCH.path_join(sub))
	for file_name: String in DirAccess.get_files_at(SCRATCH):
		DirAccess.remove_absolute(SCRATCH.path_join(file_name))
	DirAccess.remove_absolute(SCRATCH)


func _write(rel_path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(SCRATCH.path_join(rel_path), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_real_data_loads_without_errors() -> void:
	var store: GameDataStore = GameDataStore.load_from("res://data")
	assert_bool(store.is_ok()).override_failure_message("\n".join(store.errors)).is_true()
	assert_bool(store.has_table("army/troops")).is_true()
	assert_bool(store.has_table("rpg/constants")).is_true()
	assert_int(store.table_names().size()).is_greater_equal(61)


func test_typed_getters_convert_json_numbers() -> void:
	var store: GameDataStore = GameDataStore.load_from("res://data")
	assert_int(store.int_value("rpg/constants", "MAX_LEVEL")).is_equal(100)
	assert_float(store.float_value("army/army_rules", "flee_base_chance")).is_equal(0.5)
	assert_str(store.string_value("army/army_rules", "home_location_id")).is_equal("player_town")
	assert_array(store.string_list("rpg/constants", "PRIMARY_STATS")).contains(["Strength"])


func test_broken_file_is_reported_with_its_name_and_line() -> void:
	_write("army/good.json", "{\"a\": 1}")
	_write("army/broken.json", "{\n\"a\": 1,,\n}")
	var store: GameDataStore = GameDataStore.load_from(SCRATCH)
	assert_bool(store.is_ok()).is_false()
	assert_int(store.errors.size()).is_equal(1)
	assert_str(store.errors[0]).contains("broken.json").contains("line")
	assert_bool(store.has_table("army/good")).is_true()


func test_missing_folder_is_reported() -> void:
	var store: GameDataStore = GameDataStore.load_from("res://no_such_folder")
	assert_bool(store.is_ok()).is_false()
	assert_str(store.errors[0]).contains("no_such_folder")


func test_missing_key_names_file_and_key() -> void:
	_write("army/rules.json", "{\"a\": 1}")
	var store: GameDataStore = GameDataStore.load_from(SCRATCH)
	assert_object(store.value("army/rules", "nope")).is_null()
	assert_str(store.errors[-1]).contains("army/rules").contains("nope")


func test_shared_store_can_be_swapped_for_tests() -> void:
	_write("army/rules.json", "{\"flee_base_chance\": 0.9}")
	GameDataStore.set_shared(GameDataStore.load_from(SCRATCH))
	assert_float(GameDataStore.shared().float_value("army/rules", "flee_base_chance")).is_equal(0.9)
	GameDataStore.reset_shared()
	assert_bool(GameDataStore.shared().has_table("rpg/constants")).is_true()
