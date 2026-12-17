class_name ClassPath
extends RefCounted
## One character's choices up the class path: origin, discipline, class, subclass, Exotic and the
## later tiers. Only the ids are stored; names and rules text come from [ClassPathCatalog].
##
## The discipline follows from the class, so it's only stored while there's no class yet (levels
## 5 to 9). The two ultimates follow from the subclass and the class, so they're never stored.

## Tier -> the catalog section its choices come from.
const SECTIONS: Dictionary = {
	"discipline": "disciplines", "class": "classes", "subclass": "subclasses", "exotic": "exotics",
}
const DEFAULT_ORIGIN: String = "adventurer"

## Tier -> chosen id.
var _choices: Dictionary = {"origin": DEFAULT_ORIGIN}


func chosen(tier: String) -> String:
	return str(_choices.get(tier, ""))


func class_id() -> String:
	return chosen("class")


func subclass_id() -> String:
	return chosen("subclass")


func exotic_id() -> String:
	return chosen("exotic")


## From the class, or the one picked before there was a class. "" until then.
func discipline() -> String:
	return ClassPathCatalog.discipline_of_class(class_id()) if not class_id().is_empty() else chosen("discipline")


## The class's name, or the origin's before there's a class.
func label() -> String:
	if not class_id().is_empty():
		return ClassPathCatalog.name_of("classes", class_id())
	return chosen("origin").capitalize()


func signature_id() -> String:
	return ClassPathCatalog.signature_of(class_id())


## The subclass's ultimate, or "" before its tier opens at [param level].
func path_ultimate_id(level: int) -> String:
	return ClassPathCatalog.path_ultimate_of(subclass_id()) if level >= ClassPathCatalog.tier_level("path_ultimate") else ""


## The class's ultimate, or "" before its tier opens at [param level].
func class_ultimate_id(level: int) -> String:
	return ClassPathCatalog.class_ultimate_of(class_id()) if level >= ClassPathCatalog.tier_level("class_ultimate") else ""


## The tiers that still need a choice at [param level], lowest first.
func open_choices(level: int) -> PackedStringArray:
	var open: PackedStringArray = PackedStringArray()
	for tier: String in SECTIONS:
		var done: bool = not (discipline() if tier == "discipline" else chosen(tier)).is_empty()
		if not done and level >= ClassPathCatalog.tier_level(tier):
			open.append(tier)
	return open


## Where a tier stands at [param level], for the character sheet:
## - "done": settled; [code]id[/code] says what it is, from catalog section [code]section[/code]
## - "open": a choice can be made now
## - "waiting": unlocked, but an earlier choice is missing
## - "locked": opens at a higher level
## - "unbuilt": unlocked, but not in the game yet
func tier_status(tier: String, level: int) -> Dictionary:
	var data: Dictionary = ClassPathCatalog.entry("tiers", tier)
	var id: String = ""
	var section: String = str(SECTIONS.get(tier, ""))
	match tier:
		"origin":
			id = chosen("origin")
		"discipline":
			id = discipline()
		"path_ultimate":
			section = "path_ultimates"
			id = path_ultimate_id(level)
		"class_ultimate":
			section = "class_ultimates"
			id = class_ultimate_id(level)
		_:
			id = chosen(tier)
	var state: String = "open"
	if not id.is_empty():
		state = "done"
	elif level < ClassPathCatalog.tier_level(tier):
		state = "locked"
	elif not bool(data.get("built", false)):
		state = "unbuilt"
	elif not bool(data.get("choice", false)) or options(tier).is_empty():
		state = "waiting"
	return {"state": state, "section": section, "id": id}


## The ids that can be picked for a tier, given what's chosen so far.
func options(tier: String) -> PackedStringArray:
	match tier:
		"discipline":
			return ClassPathCatalog.ids("disciplines")
		"class":
			return ClassPathCatalog.ids("classes") if discipline().is_empty() else ClassPathCatalog.ids_where("classes", "discipline", discipline())
		"subclass":
			return ClassPathCatalog.ids_where("subclasses", "class", class_id()) if not class_id().is_empty() else PackedStringArray()
		"exotic":
			return ClassPathCatalog.ids_where("exotics", "discipline", discipline()) if not discipline().is_empty() else PackedStringArray()
	return PackedStringArray()


## Make a tier's choice by id or name. One choice per tier, and not below the tier's level.
func choose(tier: String, choice: String, level: int) -> ActionResult:
	var data: Dictionary = ClassPathCatalog.entry("tiers", tier)
	if data.is_empty():
		return ActionResult.failure("\"%s\" isn't a class path tier." % tier)
	var tier_name: String = ClassPathCatalog.tier_label(tier)
	if not bool(data.get("choice", false)):
		return ActionResult.failure("%s isn't a choice; it follows from your path." % tier_name)
	if not bool(data.get("built", false)):
		return ActionResult.failure("%s isn't in the game yet." % tier_name)
	if level < ClassPathCatalog.tier_level(tier):
		return ActionResult.failure("%s opens at level %d." % [tier_name, ClassPathCatalog.tier_level(tier)])
	var current: String = discipline() if tier == "discipline" else chosen(tier)
	var section: String = SECTIONS[tier]
	if not current.is_empty():
		return ActionResult.failure("%s is already chosen: %s." % [tier_name, ClassPathCatalog.name_of(section, current)])
	var id: String = ClassPathCatalog.find_id(section, choice)
	if id.is_empty():
		return ActionResult.failure("There's no %s called \"%s\"." % [tier_name, choice])
	if not options(tier).has(id):
		return ActionResult.failure("%s doesn't fit your path so far." % ClassPathCatalog.name_of(section, id))
	_choices[tier] = id
	if tier == "class":
		_choices.erase("discipline")
	return ActionResult.success("%s: %s." % [tier_name, ClassPathCatalog.name_of(section, id)], {"tier": tier, "id": id})


## Set the class at any level, replacing an old one. Choices that don't fit the new class go.
func grant_class(class_name_: String) -> ActionResult:
	var id: String = ClassPathCatalog.find_id("classes", class_name_)
	if id.is_empty():
		return ActionResult.failure("\"%s\" isn't a class." % class_name_)
	_choices["class"] = id
	_choices.erase("discipline")
	_drop_misfits()
	return ActionResult.success("Class is now %s." % ClassPathCatalog.name_of("classes", id), {"id": id})


func _drop_misfits() -> void:
	for tier: String in ["subclass", "exotic"]:
		if _choices.has(tier) and not options(tier).has(chosen(tier)):
			_choices.erase(tier)


func to_dict() -> Dictionary:
	return _choices.duplicate()


## Rebuild from [method to_dict]. Ids that no longer exist, or don't fit together, are dropped.
static func from_dict(data: Dictionary) -> ClassPath:
	var path: ClassPath = ClassPath.new()
	for tier: String in SECTIONS:
		var id: String = str(data.get(tier, ""))
		if not ClassPathCatalog.entry(SECTIONS[tier], id).is_empty():
			path._choices[tier] = id
	if not path.class_id().is_empty():
		path._choices.erase("discipline")
	path._drop_misfits()
	return path
