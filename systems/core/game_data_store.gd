class_name GameDataStore
extends RefCounted
## All game data from the JSON files under one folder (normally res://data), loaded once.
##
## Files are addressed as "area/name", so data/army/troops.json is "army/troops".
## Loading never stops halfway: every problem is collected in [member errors], naming the file,
## so one run shows every broken file at once.
##
## Rules code reads data through [method shared], which loads res://data the first time it's
## asked. Tests can build their own store from another folder, or replace the shared one with
## [method set_shared] and put it back with [method reset_shared].

const DEFAULT_ROOT: String = "res://data"

static var _shared: GameDataStore = null

## Every problem found while loading, one readable line each. Empty means all files loaded.
var errors: PackedStringArray = PackedStringArray()

var _root: String = ""
var _tables: Dictionary = {}  # "area/name" -> Dictionary or Array


## The store every rule uses. Loads res://data the first time.
static func shared() -> GameDataStore:
	if _shared == null:
		_shared = GameDataStore.load_from(DEFAULT_ROOT)
		for message: String in _shared.errors:
			push_error(message)
	return _shared


## Make [param store] the one [method shared] returns (for tests).
static func set_shared(store: GameDataStore) -> void:
	_shared = store


## Forget the shared store, so the next [method shared] loads res://data again.
static func reset_shared() -> void:
	_shared = null


## Load every .json file under [param root], one folder of areas deep or deeper.
static func load_from(root: String) -> GameDataStore:
	var store: GameDataStore = GameDataStore.new()
	store._root = root
	if not DirAccess.dir_exists_absolute(root):
		store.errors.append("Data folder %s does not exist." % root)
		return store
	store._load_folder(root, "")
	return store


func _load_folder(path: String, prefix: String) -> void:
	for file_name: String in DirAccess.get_files_at(path):
		if file_name.get_extension() != "json":
			continue
		var key: String = prefix + file_name.get_basename()
		_load_file(path.path_join(file_name), key)
	for sub: String in DirAccess.get_directories_at(path):
		_load_folder(path.path_join(sub), prefix + sub + "/")


func _load_file(path: String, key: String) -> void:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty() and FileAccess.get_open_error() != OK:
		errors.append("%s: could not be read (error %d)." % [path, FileAccess.get_open_error()])
		return
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		errors.append("%s: line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return
	if not (json.data is Dictionary or json.data is Array):
		errors.append("%s: must hold a JSON object or list." % path)
		return
	_tables[key] = json.data


## True if every file loaded.
func is_ok() -> bool:
	return errors.is_empty()


## The "area/name" keys of every loaded file, sorted.
func table_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray(_tables.keys())
	names.sort()
	return names


func has_table(table: String) -> bool:
	return _tables.has(table)


## A whole file as a Dictionary. Missing or wrong-shaped files report an error and return {}.
func table(table_name: String) -> Dictionary:
	if not _tables.has(table_name):
		_fail("data file %s.json is missing" % table_name)
		return {}
	var data: Variant = _tables[table_name]
	if not data is Dictionary:
		_fail("data file %s.json holds a list, not an object" % table_name)
		return {}
	return data as Dictionary


## One top-level entry of a file, such as value("rpg/constants", "MAX_LEVEL").
## Reports an error naming the file and key if it's missing.
func value(table_name: String, key: String) -> Variant:
	var data: Dictionary = table(table_name)
	if not data.has(key):
		if has_table(table_name):
			_fail("%s.json has no \"%s\"" % [table_name, key])
		return null
	return data[key]


## Like [method value], but for numbers that must be whole. JSON stores every number as a
## float, so this converts it back.
func int_value(table_name: String, key: String) -> int:
	var raw: Variant = value(table_name, key)
	if not (raw is float or raw is int):
		_fail_type(table_name, key, "a number", raw)
		return 0
	return int(raw)


func float_value(table_name: String, key: String) -> float:
	var raw: Variant = value(table_name, key)
	if not (raw is float or raw is int):
		_fail_type(table_name, key, "a number", raw)
		return 0.0
	return float(raw)


func string_value(table_name: String, key: String) -> String:
	var raw: Variant = value(table_name, key)
	if not raw is String:
		_fail_type(table_name, key, "text", raw)
		return ""
	return raw as String


func dict_value(table_name: String, key: String) -> Dictionary:
	var raw: Variant = value(table_name, key)
	if not raw is Dictionary:
		_fail_type(table_name, key, "an object", raw)
		return {}
	return raw as Dictionary


func array_value(table_name: String, key: String) -> Array:
	var raw: Variant = value(table_name, key)
	if not raw is Array:
		_fail_type(table_name, key, "a list", raw)
		return []
	return raw as Array


## A list of text, such as the stat names.
func string_list(table_name: String, key: String) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	for item: Variant in array_value(table_name, key):
		result.append(str(item))
	return result


func _fail_type(table_name: String, key: String, wanted: String, got: Variant) -> void:
	if got != null:
		_fail("%s.json \"%s\" should be %s, not %s" % [table_name, key, wanted, type_string(typeof(got))])


func _fail(message: String) -> void:
	errors.append(message)
	push_error("Game data: " + message)
