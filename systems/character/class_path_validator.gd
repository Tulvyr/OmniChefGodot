class_name ClassPathValidator
extends RefCounted
## Checks the class path data (data/rpg/class_path/) and reports every problem at once:
## - errors: broken data, such as a subclass of an unknown class. These fail the tests.
## - warnings: pairs worth a look, where a subclass and an Exotic share a mechanic tag but have
##   no Resonance.
## - unfinished: entries still marked as placeholders.

const STATUSES: Array[String] = ["approved", "provisional", "proposed"]
const MIN_TAGS: int = 2
const MAX_TAGS: int = 4

var errors: PackedStringArray = PackedStringArray()
var warnings: PackedStringArray = PackedStringArray()
var unfinished: PackedStringArray = PackedStringArray()

var _files: Dictionary = {}


## Check the files in [param store]. A missing or unreadable file is an error here too.
static func check_store(store: GameDataStore) -> ClassPathValidator:
	var files: Dictionary = {}
	for section: String in ClassPathCatalog.LISTS:
		if store.has_table(ClassPathCatalog.FOLDER + section):
			files[section] = store.table(ClassPathCatalog.FOLDER + section)
	return check(files)


## Check files given as section -> the file's contents (see ClassPathCatalog.LISTS).
static func check(files: Dictionary) -> ClassPathValidator:
	var validator: ClassPathValidator = ClassPathValidator.new()
	validator._files = files
	if not validator._check_shape():
		return validator
	validator._check_tiers()
	validator._check_parents("classes", "discipline", "disciplines")
	validator._check_stat_weights()
	validator._check_parents("subclasses", "class", "classes")
	validator._check_parents("exotics", "discipline", "disciplines")
	validator._check_one_each("signatures", "class", "classes")
	validator._check_one_each("class_ultimates", "class", "classes")
	validator._check_one_each("path_ultimates", "subclass", "subclasses")
	validator._check_templates()
	validator._check_tags("subclasses")
	validator._check_tags("exotics")
	validator._check_exotics()
	validator._check_overlap()
	return validator


func is_ok() -> bool:
	return errors.is_empty()


func _list(section: String) -> Dictionary:
	return (_files[section] as Dictionary)[ClassPathCatalog.LISTS[section]] as Dictionary


func _error(section: String, id: String, problem: String) -> void:
	errors.append("%s.json, \"%s\": %s" % [section, id, problem])


## Every file is there, holds its list, and each entry has a name and a known status.
func _check_shape() -> bool:
	for section: String in ClassPathCatalog.LISTS:
		var key: String = ClassPathCatalog.LISTS[section]
		if not _files.get(section) is Dictionary or not (_files[section] as Dictionary).get(key) is Dictionary:
			errors.append("%s.json is missing or has no \"%s\" list." % [section, key])
			continue
		var list: Dictionary = _list(section)
		for id: String in list:
			if not list[id] is Dictionary:
				_error(section, id, "must be an object.")
				continue
			var item: Dictionary = list[id]
			if str(item.get("name", "")).is_empty():
				_error(section, id, "has no name.")
			if not STATUSES.has(str(item.get("status", ""))):
				_error(section, id, "status \"%s\" isn't one of %s." % [item.get("status", ""), ", ".join(STATUSES)])
			if bool(item.get("placeholder", false)):
				unfinished.append(id)
			elif section not in ["tiers", "disciplines"] and str(item.get("description", "")).is_empty():
				_error(section, id, "has no description and isn't marked as a placeholder.")
	return errors.is_empty()


func _check_tiers() -> void:
	var badges: Dictionary = {}
	for id: String in _list("tiers"):
		var badge: String = str((_list("tiers")[id] as Dictionary).get("badge", ""))
		if Qualities.index_of(badge) < 0:
			_error("tiers", id, "badge \"%s\" isn't a quality." % badge)
		elif badges.has(badge):
			_error("tiers", id, "badge \"%s\" is already used by \"%s\"." % [badge, badges[badge]])
		badges[badge] = id


## Every entry points at a parent that exists, and an id like "scout.marksman" starts with it.
func _check_parents(section: String, field: String, parent_section: String) -> void:
	var list: Dictionary = _list(section)
	for id: String in list:
		var parent: String = str((list[id] as Dictionary).get(field, ""))
		if not _list(parent_section).has(parent):
			_error(section, id, "%s \"%s\" doesn't exist." % [field, parent])
		elif id.contains(".") and not id.begins_with(parent + "."):
			_error(section, id, "its id should start with \"%s.\"." % parent)


## Every class weights every stat, or its gear could never roll the missing one.
func _check_stat_weights() -> void:
	for id: String in _list("classes"):
		var weights: Dictionary = (_list("classes")[id] as Dictionary).get("stat_weights", {}) as Dictionary
		for stat: String in StatFormulas.all_stats():
			if not weights.has(stat):
				_error("classes", id, "has no stat weight for %s." % stat)


## Every parent has exactly one entry in [param section].
func _check_one_each(section: String, field: String, parent_section: String) -> void:
	_check_parents(section, field, parent_section)
	var count: Dictionary = {}
	for id: String in _list(section):
		var parent: String = str((_list(section)[id] as Dictionary).get(field, ""))
		count[parent] = int(count.get(parent, 0)) + 1
	for parent: String in _list(parent_section):
		if int(count.get(parent, 0)) != 1:
			_error(parent_section, parent, "needs exactly one entry in %s.json, has %d." % [section, int(count.get(parent, 0))])


func _check_templates() -> void:
	var templates: Dictionary = (_files["path_ultimates"] as Dictionary).get("TEMPLATES", {}) as Dictionary
	for id: String in _list("path_ultimates"):
		var item: Dictionary = _list("path_ultimates")[id]
		var template: String = str(item.get("template", ""))
		if template.is_empty() and bool(item.get("placeholder", false)):
			continue
		if not templates.has(template):
			_error("path_ultimates", id, "template \"%s\" isn't one of %s." % [template, ", ".join(templates.keys())])


func _check_tags(section: String) -> void:
	var known: Array = (_files["subclasses"] as Dictionary).get("MECHANIC_TAGS", []) as Array
	for id: String in _list(section):
		var tags: Array = _tags(section, id)
		if tags.size() < MIN_TAGS or tags.size() > MAX_TAGS:
			_error(section, id, "needs %d to %d tags, has %d." % [MIN_TAGS, MAX_TAGS, tags.size()])
		for tag: Variant in tags:
			if not known.has(tag):
				_error(section, id, "tag \"%s\" isn't in MECHANIC_TAGS (subclasses.json)." % tag)


func _tags(section: String, id: String) -> Array:
	return (_list(section)[id] as Dictionary).get("tags", []) as Array


func _discipline_of_subclass(id: String) -> String:
	var parent: Dictionary = _list("classes").get(str((_list("subclasses")[id] as Dictionary).get("class", "")), {}) as Dictionary
	return str(parent.get("discipline", ""))


func _resonance_subclasses(exotic_id: String) -> Array[String]:
	var found: Array[String] = []
	for line: Variant in (_list("exotics")[exotic_id] as Dictionary).get("resonance", []):
		found.append(str((line as Dictionary).get("subclass", "")))
	return found


## Known archetypes, and Resonance only with real subclasses of the Exotic's own discipline.
func _check_exotics() -> void:
	var archetypes: Array = (_files["exotics"] as Dictionary).get("ARCHETYPES", []) as Array
	for id: String in _list("exotics"):
		var item: Dictionary = _list("exotics")[id]
		if not archetypes.has(item.get("archetype", "")):
			_error("exotics", id, "archetype \"%s\" isn't one of %s." % [item.get("archetype", ""), ", ".join(archetypes)])
		for line: Variant in item.get("resonance", []):
			var subclass: String = str((line as Dictionary).get("subclass", ""))
			if not _list("subclasses").has(subclass):
				_error("exotics", id, "Resonance names unknown subclass \"%s\"." % subclass)
			elif _discipline_of_subclass(subclass) != str(item.get("discipline", "")):
				_error("exotics", id, "Resonance names \"%s\", which is %s, not %s." % [subclass, _discipline_of_subclass(subclass), item.get("discipline", "")])
			if str((line as Dictionary).get("effect", "")).is_empty():
				_error("exotics", id, "Resonance with \"%s\" has no effect text." % subclass)
			if not STATUSES.has(str((line as Dictionary).get("status", ""))):
				_error("exotics", id, "Resonance with \"%s\" has no known status." % subclass)


## The ownership rule (plan, section 3) for every subclass and Exotic a character can combine.
## The same primary (first) tag is an error; any other shared tag without a Resonance a warning.
func _check_overlap() -> void:
	for exotic: String in _list("exotics"):
		var exotic_tags: Array = _tags("exotics", exotic)
		var paired: Array[String] = _resonance_subclasses(exotic)
		for subclass: String in _list("subclasses"):
			if _discipline_of_subclass(subclass) != str((_list("exotics")[exotic] as Dictionary).get("discipline", "")):
				continue
			var subclass_tags: Array = _tags("subclasses", subclass)
			if exotic_tags.is_empty() or subclass_tags.is_empty():
				continue
			if exotic_tags[0] == subclass_tags[0]:
				_error("exotics", exotic, "has the same primary tag \"%s\" as subclass \"%s\"; one of them must give it up." % [exotic_tags[0], subclass])
				continue
			var shared: Array = exotic_tags.filter(func(tag: Variant) -> bool: return subclass_tags.has(tag))
			if not shared.is_empty() and not paired.has(subclass):
				warnings.append("%s and %s share \"%s\" but have no Resonance; review this pair." % [exotic, subclass, ", ".join(shared)])
