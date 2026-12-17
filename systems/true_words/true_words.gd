class_name TrueWords
extends RefCounted
## The 208 True Words (data/rpg/true_word_registry.json) and the text matching that reads them
## out of a spoken phrase. Ported from the Python true_words/base.py.
##
## Words are matched whole, in any case, accents included: "Thran" isn't "Thrān".

const REGISTRY: String = "rpg/true_word_registry"
const RULES: String = "rpg/true_words"
## Letters, digits, underscore and combining accents: what may not touch a True Word.
const WORD_CHARACTER: String = "[\\w\\x{0300}-\\x{036f}]"

## The store the tables below were built from; another store (in tests) rebuilds them.
static var _store: GameDataStore = null
static var _by_id: Dictionary = {}
static var _id_by_text: Dictionary = {}
static var _finder: RegEx = null
static var _patterns: Dictionary = {}


static func _load() -> void:
	if _store == GameDataStore.shared():
		return
	_store = GameDataStore.shared()
	_by_id = {}
	_id_by_text = {}
	_patterns = {}
	for raw: Variant in _store.array_value(REGISTRY, "entries"):
		var entry: Dictionary = raw as Dictionary
		_by_id[str(entry["entry_id"])] = entry
		_id_by_text[str(entry["word"]).to_lower()] = str(entry["entry_id"])
	# Longest first, so a long word is never read as a shorter one it starts with.
	var texts: Array = _id_by_text.keys()
	texts.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length() or (a.length() == b.length() and a < b))
	_finder = pattern("(?<!%s)(?:%s)(?!%s)" % [WORD_CHARACTER, "|".join(PackedStringArray(texts)), WORD_CHARACTER])


## A compiled pattern that ignores case (unless [param exact_case]) and knows accented letters.
static func pattern(source: String, exact_case: bool = false) -> RegEx:
	var full: String = ("(*UCP)" if exact_case else "(*UCP)(?i)") + source
	if not _patterns.has(full):
		_patterns[full] = RegEx.create_from_string(full)
	return _patterns[full] as RegEx


static func has_match(source: String, text: String) -> bool:
	return pattern(source).search(text) != null


## True if [param text] matches one of the named CUES in true_words.json.
static func cue(cue_name: String, text: String) -> bool:
	return has_match(str(GameDataStore.shared().dict_value(RULES, "CUES")[cue_name]), text)


## The name of the first row in a [[name, pattern, ...], ...] table that matches, or "".
static func first_match(table: String, text: String) -> String:
	for row: Variant in GameDataStore.shared().array_value(RULES, table):
		if has_match(str((row as Array)[1]), text):
			return str((row as Array)[0])
	return ""


static func ids() -> PackedStringArray:
	_load()
	return PackedStringArray(_by_id.keys())


## A word's registry entry (word, level, meaning, effect_tags...), or {}.
static func entry(id: String) -> Dictionary:
	_load()
	return _by_id.get(id, {}) as Dictionary


static func word_of(id: String) -> String:
	return str(entry(id).get("word", ""))


static func level_of(id: String) -> int:
	return int(entry(id).get("level", 0))


static func tags_of(id: String) -> Array:
	return entry(id).get("effect_tags", []) as Array


## The id for an id or a word in any case, or "".
static func find_id(id_or_word: String) -> String:
	_load()
	if _by_id.has(id_or_word):
		return id_or_word
	return str(_id_by_text.get(id_or_word.strip_edges().to_lower(), ""))


## The ids of every True Word in [param text], in order, repeats included.
static func in_text(text: String) -> PackedStringArray:
	_load()
	var found: PackedStringArray = PackedStringArray()
	for hit: RegExMatch in _finder.search_all(text):
		found.append(str(_id_by_text[hit.get_string().to_lower()]))
	return found


## True if the word can do this kind of effect, going by its tags and EFFECT_SUPPORT.
static func supports(tags: Array, effect: String) -> bool:
	var needed: Array = GameDataStore.shared().dict_value(RULES, "EFFECT_SUPPORT").get(effect, []) as Array
	return needed.is_empty() or needed.any(func(tag: Variant) -> bool: return tags.has(tag))
