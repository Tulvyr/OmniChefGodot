class_name ExoticResource
extends RefCounted
## The one resource a character's Exotic uses in battle. There are four kinds (archetypes), and
## every Exotic has exactly one of them, or none if it's paid for in mana:
##
## - stacks: a count that builds up to a cap and is spent all at once (Flow)
## - marks: placed on fighters, for a few turns (Counterforce's "ready" mark is on yourself)
## - states: one mode at a time (Presence's intent)
## - charges: a few uses that refill each round or each battle
##
## What an Exotic does with it is in [BattleAbilities]; the numbers are in
## data/battle/combat_core.json.

const CORE: String = "battle/combat_core"

var exotic_id: String = ""
var archetype: String = ""
## Stacks or charges held.
var count: int = 0
var cap: int = 0
## Charges: "round" or "battle".
var refill: String = ""
## Marked fighter's key -> the holder's turns it still lasts.
var marks: Dictionary = {}
var mark_turns: int = 0
## The states it can be in, and the one it's in ("" for none).
var states: PackedStringArray = PackedStringArray()
var state: String = ""
## The ally a state is centered on, by key; "" for the holder (a Field Marshal's Presence).
var anchor: String = ""


## The resource of an Exotic at the start of a battle, or null if it has none.
static func create(exotic_id_: String) -> ExoticResource:
	var kind: String = str(ClassPathCatalog.entry("exotics", exotic_id_).get("archetype", "none"))
	var store: GameDataStore = GameDataStore.shared()
	var defaults: Dictionary = store.dict_value(CORE, "RESOURCE_DEFAULTS")
	if not defaults.has(kind):
		return null
	var rules: Dictionary = (defaults[kind] as Dictionary).duplicate()
	rules.merge(store.dict_value(CORE, "RESOURCE_BY_EXOTIC").get(exotic_id_, {}) as Dictionary, true)
	var resource: ExoticResource = ExoticResource.new()
	resource.exotic_id = exotic_id_
	resource.archetype = kind
	resource.cap = int(rules.get("cap", 0))
	resource.refill = str(rules.get("refill", ""))
	resource.mark_turns = int(rules.get("turns", 0))
	resource.states = PackedStringArray(rules.get("states", []) as Array)
	if kind == "charges":
		resource.count = resource.cap
	return resource


func name() -> String:
	return ClassPathCatalog.name_of("exotics", exotic_id)


# ----- stacks and charges -----


## Add stacks (up to the cap); returns how many were added.
func gain(amount: int = 1) -> int:
	var before: int = count
	count = clampi(count + amount, 0, cap)
	return count - before


func halve() -> void:
	@warning_ignore("integer_division")
	count = count / 2


## Take every stack; returns how many there were.
func spend_all() -> int:
	var held: int = count
	count = 0
	return held


## Use charges; false (and nothing used) if there aren't enough.
func use(amount: int = 1) -> bool:
	if count < amount:
		return false
	count -= amount
	return true


func on_round_end() -> void:
	if archetype == "charges" and refill == "round":
		count = cap


# ----- marks -----


func mark(key: String) -> void:
	marks[key] = mark_turns


func has_mark(key: String) -> bool:
	return marks.has(key)


## Use up a mark; false if it wasn't there.
func take_mark(key: String) -> bool:
	return marks.erase(key)


## The holder's turn starts: marks run down.
func on_turn_start() -> void:
	for key: Variant in marks.keys():
		marks[key] = int(marks[key]) - 1
		if int(marks[key]) <= 0:
			marks.erase(key)


# ----- states -----


## Change to one of [member states]; "" leaves the current one.
func enter(new_state: String) -> bool:
	if not new_state.is_empty() and not states.has(new_state):
		return false
	state = new_state
	return true


## For the screen: "Flow 3/5", "Presence: rally", "Counterforce: ready" (the mark is on the holder).
func describe(holder_key: String = "") -> String:
	match archetype:
		"marks":
			if marks.has(holder_key):
				return "%s: ready" % name()
			return "%s: %s" % [name(), "%d marked" % marks.size() if not marks.is_empty() else "no marks"]
		"states":
			return "%s: %s" % [name(), state if not state.is_empty() else "off"]
	return "%s %d/%d" % [name(), count, cap]


func to_dict() -> Dictionary:
	return {"exotic": exotic_id, "count": count, "marks": marks.duplicate(), "state": state, "anchor": anchor}


static func from_dict(data: Dictionary) -> ExoticResource:
	var resource: ExoticResource = create(str(data.get("exotic", "")))
	if resource == null:
		return null
	resource.count = clampi(int(data.get("count", resource.count)), 0, resource.cap)
	resource.marks = (data.get("marks", {}) as Dictionary).duplicate()
	resource.enter(str(data.get("state", "")))
	resource.anchor = str(data.get("anchor", ""))
	return resource
