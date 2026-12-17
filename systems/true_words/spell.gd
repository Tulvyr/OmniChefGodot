class_name Spell
extends RefCounted
## A spoken phrase read as a spell: which True Words it holds, what it asks for (effects,
## delivery, scale, duration, targets) and what that costs and does before anyone's stats count.
##
## Ported from the Python true_words (base.py, models.py, casting.py). Rules and patterns are in
## data/rpg/true_words.json. [method read] works out the request and [method calculate] the cost
## and power, so an Exotic can change the request in between (see [SpellModifier]).

const RULES: String = "rpg/true_words"

var phrase: String = ""
## Ids of the True Words, in order.
var words: PackedStringArray = PackedStringArray()

# What the phrase asks for.
var effects: PackedStringArray = PackedStringArray()
var delivery: String = "target"
var scale: String = "small"
var duration: String = "instant"
var complexity: String = "simple"
## "unspecified", "other", "multiple" or "self".
var targeting: String = "unspecified"
var domains: PackedStringArray = PackedStringArray()
## How many targets (or how much area) the power is spread over.
var target_load: float = 1.0
var hostile: bool = false
## The phrase says the target agrees, so nothing is resisted.
var willing: bool = false
## It reaches inside a body (heart, blood...): harder to land, and it only does damage.
var inside_body: bool = false
var healing_requirement: String = ""

# What [method calculate] works out.
var mana_cost: int = 0
## Effect -> power for each target.
var powers: Dictionary = {}
## Effect -> {word id -> that word's share of the power}.
var word_powers: Dictionary = {}
## Why nobody could cast this phrase, whoever they are.
var problems: PackedStringArray = PackedStringArray()


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _rule(table: String, key: String) -> float:
	return float(_data().dict_value(RULES, table)[key])


## Read a phrase. Returns null and fills [param errors] if it isn't a spell: every verse (a line
## or sentence) needs 1 to 3 True Words.
static func read(phrase_: String, errors: Array[String] = []) -> Spell:
	var spell: Spell = Spell.new()
	spell.phrase = phrase_
	var verses: PackedStringArray = _verses(phrase_)
	if verses.is_empty():
		errors.append("Say something first: a spell needs a phrase.")
		return null
	var most: int = _data().int_value(RULES, "MAX_WORDS_PER_VERSE")
	for verse: String in verses:
		var found: PackedStringArray = TrueWords.in_text(verse)
		if found.is_empty():
			errors.append("Every verse needs a True Word: \"%s\" has none." % verse)
			return null
		if found.size() > most:
			errors.append("A verse holds at most %d True Words: \"%s\" has %d." % [most, verse, found.size()])
			return null
		spell.words.append_array(found)
	spell._read_request(verses.size())
	spell.calculate()
	return spell


## Lines, semicolons and sentence ends split a phrase into verses.
static func _verses(text: String) -> PackedStringArray:
	var marked: String = TrueWords.pattern("(?:\\r?\\n+|;+\\s*|(?<=[.!?])\\s+)").sub(text.strip_edges(), "\n", true)
	var result: PackedStringArray = PackedStringArray()
	for part: String in marked.split("\n", false):
		if not part.strip_edges().is_empty():
			result.append(part.strip_edges())
	return result


func _all_tags() -> Array:
	var tags: Array = []
	for id: String in words:
		tags.append_array(TrueWords.tags_of(id))
	return tags


func _read_request(verse_count: int) -> void:
	effects = _read_effects()
	if TrueWords.cue("self_delivery", phrase):
		delivery = "self"
	var asked: String = TrueWords.first_match("DELIVERY_PATTERNS", phrase)
	delivery = asked if not asked.is_empty() else delivery
	asked = TrueWords.first_match("SCALE_PATTERNS", phrase)
	scale = asked if not asked.is_empty() else scale
	if scale == "small" and delivery in ["cone", "wall", "burst", "aura"]:
		scale = "medium"
	if verse_count >= 7 and scale in ["small", "medium"]:
		scale = "huge"
	elif verse_count >= 4 and scale == "small":
		scale = "large"
	elif verse_count >= 2 and scale == "small":
		scale = "medium"
	asked = TrueWords.first_match("DURATION_PATTERNS", phrase)
	duration = asked if not asked.is_empty() else duration
	complexity = _read_complexity(verse_count)
	if TrueWords.cue("targets_other", phrase):
		targeting = "other"
	if TrueWords.cue("targets_many", phrase):
		targeting = "multiple"
	if delivery == "self" or TrueWords.cue("targets_self", phrase):
		targeting = "self"
	for row: Variant in _data().array_value(RULES, "DOMAIN_PATTERNS"):
		if TrueWords.has_match(str((row as Array)[1]), phrase):
			domains.append(str((row as Array)[0]))
	target_load = _read_target_load()
	inside_body = TrueWords.cue("hostile_body", phrase)
	var harmful: Array = _data().array_value(RULES, "HOSTILE_EFFECTS")
	hostile = targeting != "self" and (inside_body or Array(effects).any(func(effect: String) -> bool: return harmful.has(effect)))
	willing = targeting == "self" or TrueWords.cue("willing", phrase)
	if effects.has("healing"):
		healing_requirement = TrueWords.first_match("HEALING_REQUIREMENTS", phrase)


## The effects the phrase names, in spoken order. With none named, the words' own nature decides.
func _read_effects() -> PackedStringArray:
	var hits: Array = []  # [position, cue number, effect]
	var cues: Array = _data().array_value(RULES, "EFFECT_CUES")
	for i: int in range(cues.size()):
		for hit: RegExMatch in TrueWords.pattern(str((cues[i] as Array)[1])).search_all(phrase):
			hits.append([hit.get_start(), i, str((cues[i] as Array)[0])])
	hits.sort()
	var named: PackedStringArray = PackedStringArray()
	for hit: Variant in hits:
		if not named.has(str((hit as Array)[2])):
			named.append(str((hit as Array)[2]))
	if not named.is_empty():
		return named
	var tags: Array = _all_tags()
	if tags.has("damage") and tags.has("elemental"):
		return PackedStringArray(["damage"])
	for effect: String in _data().string_list(RULES, "EFFECT_PRIORITY"):
		if tags.has(effect):
			return PackedStringArray([effect])
	return PackedStringArray(["utility"])


func _read_complexity(verse_count: int) -> String:
	var score: int = verse_count - 1 + effects.size() - 1
	for row: Variant in _data().array_value(RULES, "COMPLEXITY_MARKERS"):
		if TrueWords.has_match(str((row as Array)[1]), phrase):
			score += int((row as Array)[2])
	if score <= 0:
		return "simple"
	if score == 1:
		return "moderate"
	return "complex" if score <= 3 else "intricate"


func _read_target_load() -> float:
	var names: int = _named_targets()
	if names >= 2:
		return float(mini(16, names))
	# "the goblin and the orc", "a wolf, a bear and a boar"
	var cues: Dictionary = _data().dict_value(RULES, "CUES")
	var listed: int = 0
	for hit: RegExMatch in TrueWords.pattern(str(cues["article_list"])).search_all(phrase):
		listed = maxi(listed, TrueWords.pattern(str(cues["article"])).search_all(hit.get_string()).size())
	if listed >= 2:
		return float(mini(16, listed))
	var lower: String = phrase.to_lower()
	if TrueWords.cue("load_many", phrase):
		if lower.contains("kingdom") or lower.contains("nation"):
			return 64.0
		if lower.contains("city"):
			return 48.0
		if lower.contains("army"):
			return 32.0
		return 12.0 if lower.contains("crowd") or lower.contains("group") else 8.0
	if targeting == "multiple":
		return 4.0
	match scale:
		"colossal":
			return 16.0
		"huge":
			return 8.0
		"large":
			return 4.0
		"medium":
			return 2.0 if TrueWords.cue("load_area", phrase) else 1.0
	return 1.0


## How many different targets are named: runs of capitalised words ("Orc Chieftain" is one).
## A True Word ends a run, and one capitalised word opening a sentence right before a True Word
## ("Searing Koth...") is an adjective, not a name.
func _named_targets() -> int:
	var starters: PackedStringArray = _data().string_list(RULES, "NAME_SENTENCE_STARTERS")
	var groups: Dictionary = {}
	var run: PackedStringArray = PackedStringArray()
	var sentence_start: bool = true
	var run_opened_sentence: bool = false
	for hit: RegExMatch in TrueWords.pattern("[^\\W\\d_][\\w'-]*|[.!?;]", true).search_all(phrase + "."):
		var token: String = hit.get_string()
		var ends: bool = token in [".", "!", "?", ";"]
		var true_word: bool = words.has(TrueWords.find_id(token))
		var is_name: bool = not ends and not true_word and not starters.has(token) \
			and TrueWords.pattern("^[A-Z][a-z]{2,}$", true).search(token) != null
		if is_name:
			if run.is_empty():
				run_opened_sentence = sentence_start
			run.append(token)
		else:
			if not run.is_empty() and not (run_opened_sentence and true_word and run.size() == 1):
				groups[" ".join(run)] = true
			run.clear()
		sentence_start = ends
	return groups.size()


## Work out the mana cost, the power of each effect and the problems from the request above.
## Call it again after changing the request.
func calculate() -> void:
	var base_mana: float = 0.0
	for id: String in words:
		base_mana += _data().float_value(RULES, "WORD_MANA_UNIT") * TrueWords.level_of(id) ** 2
	var spread: float = minf(_data().float_value(RULES, "MAX_TARGET_MANA"), sqrt(target_load))
	mana_cost = maxi(1, ceili(base_mana * _rule("SCALE_MANA", scale) * _rule("DURATION_MANA", duration)
		* _rule("COMPLEXITY_MANA", complexity) * _rule("DELIVERY_MANA", delivery) * spread))
	# Each word splits its power over the effects it supports, and that is spread over the targets.
	var efficiency: float = _rule("DELIVERY_EFFECT", delivery) * _rule("DURATION_EFFECT", duration) / target_load
	powers = {}
	word_powers = {}
	for effect: String in effects:
		powers[effect] = 0.0
		word_powers[effect] = {}
	for id: String in words:
		var supported: Array = Array(effects).filter(func(effect: String) -> bool: return TrueWords.supports(TrueWords.tags_of(id), effect))
		for effect: String in supported:
			var share: float = _data().float_value(RULES, "BASE_EFFECT_UNIT") * TrueWords.level_of(id) ** 2 / supported.size() * efficiency
			powers[effect] = float(powers[effect]) + share
			var by_word: Dictionary = word_powers[effect]
			by_word[id] = float(by_word.get(id, 0.0)) + share
	problems = _find_problems()


func _find_problems() -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for effect: String in effects:
		if float(powers[effect]) <= 0.0:
			found.append("None of these True Words can do %s." % effect)
	var missing: PackedStringArray = missing_domains()
	if not missing.is_empty():
		found.append("These True Words have no power over: %s." % ", ".join(missing))
	if duration == "permanent" and not _any_word(func(entry: Dictionary) -> bool: return (entry.get("duration_permissions", []) as Array).has("permanent")):
		found.append("None of these True Words can make a spell permanent.")
	if effects.has("healing"):
		var healing_problem: String = _healing_problem()
		if not healing_problem.is_empty():
			found.append(healing_problem)
	if _remote_tier_asked() > _remote_tier_allowed():
		found.append("These True Words can't reach that far.")
	return found


func _any_word(test: Callable) -> bool:
	return Array(words).any(func(id: String) -> bool: return bool(test.call(TrueWords.entry(id))))


## Domains the phrase asks for (time, fate, memory...) that none of its words command.
func missing_domains() -> PackedStringArray:
	var owned: Array = []
	for id: String in words:
		owned.append_array(TrueWords.entry(id).get("semantic_domains", []) as Array)
		owned.append_array(TrueWords.tags_of(id).filter(func(tag: Variant) -> bool: return tag in ["time", "fate", "space", "life", "naming"]))
	var authority: Dictionary = _data().dict_value(RULES, "DOMAIN_AUTHORITY")
	var missing: PackedStringArray = PackedStringArray()
	for domain: String in domains:
		if not (authority.get(domain, [domain]) as Array).any(func(needed: Variant) -> bool: return owned.has(needed)):
			missing.append(domain)
	return missing


func _healing_problem() -> String:
	if TrueWords.cue("curse", phrase) and not _any_word(func(entry: Dictionary) -> bool: return (entry["effect_tags"] as Array).has("release")):
		return "Lifting a curse needs a True Word of release."
	var best: int = 0
	for id: String in word_powers["healing"] as Dictionary:
		best = maxi(best, int(TrueWords.entry(id).get("healing_capability_tier", 0)))
	for row: Variant in _data().array_value(RULES, "HEALING_REQUIREMENTS"):
		if str((row as Array)[0]) == healing_requirement and best < int((row as Array)[2]):
			return "Healing that (%s) needs a stronger True Word." % healing_requirement.replace("_", " ")
	return ""


func _remote_tier_asked() -> int:
	if delivery != "remote":
		return 0
	if TrueWords.cue("remote_world", phrase):
		return 3
	return 2 if TrueWords.cue("remote_far", phrase) else 1


func _remote_tier_allowed() -> int:
	var best: int = 0
	for id: String in words:
		best = maxi(best, int(TrueWords.entry(id).get("remote_range_tier", 0)))
	if best == 0 and _any_word(func(entry: Dictionary) -> bool: return (entry.get("semantic_domains", []) as Array).has("space")):
		return 1
	return best
