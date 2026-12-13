class_name ArmyState
extends RefCounted
## An army: its regiments ([TroopState]) and heroes ([CharacterState]), one of whom commands.
##
## Every regiment and every hero takes 1 of the army's SLOTS (15). An army can march when it has
## a commander and at least MIN_TROOPS (2) regiments. Heroes are the player, Champions,
## Adventurers and generic commanders trained at a military building; several can share an army.
## The army's Leadership is the highest Leadership among its heroes still standing.
##
## When the commander falls, the next hero in the army (in the order they joined) takes command.
## With no hero left the army is leaderless: Leadership 0, and it may only march home until it
## gets a new commander (step 5 enforces the marching).

const COMBAT: String = "army/troop_combat"
const KIND_PLAYER: String = "player"
const KIND_CHAMPION: String = "champion"
const KIND_ADVENTURER: String = "adventurer"
const KIND_GENERIC: String = "generic"
const KINDS: Array[String] = [KIND_PLAYER, KIND_CHAMPION, KIND_ADVENTURER, KIND_GENERIC]

var army_id: String = ""
var name: String = "Army"
var home_location_id: String = "player_town"
var troops: Array[TroopState] = []
var heroes: Array[CharacterState] = []
## character_id -> kind (player, champion, adventurer, generic).
var hero_kinds: Dictionary = {}
## character_id -> the building a generic commander was trained at.
var hero_buildings: Dictionary = {}
var commander_id: String = ""
## No hero left to command: Leadership 0 and it may only march home.
var leaderless: bool = false


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func create(army_id_: String, name_: String, home: String = "") -> ArmyState:
	var army: ArmyState = ArmyState.new()
	army.army_id = army_id_
	army.name = name_
	army.home_location_id = home if not home.is_empty() else _data().string_value("army/army_rules", "home_location_id")
	return army


static func slot_count() -> int:
	return _data().int_value(COMBAT, "SLOTS")


func slots_used() -> int:
	return troops.size() + heroes.size()


func free_slots() -> int:
	return slot_count() - slots_used()


func add_troop(troop: TroopState) -> ActionResult:
	if troop == null:
		return ActionResult.failure("That isn't a troop.")
	if troops.has(troop):
		return ActionResult.failure("%s is already in %s." % [troop.display_name(), name])
	if free_slots() < 1:
		return ActionResult.failure("%s is full (%d slots)." % [name, slot_count()])
	troops.append(troop)
	return ActionResult.success("%s joins %s." % [troop.display_name(), name])


func remove_troop(troop: TroopState) -> ActionResult:
	if not troops.has(troop):
		return ActionResult.failure("That troop isn't in %s." % name)
	troops.erase(troop)
	return ActionResult.success("%s leaves %s." % [troop.display_name(), name])


## Add a hero of [param kind]. A generic commander names the [param building] that trained them.
## The first hero to join becomes the commander if there's none.
func add_hero(hero: CharacterState, kind: String, building: String = "") -> ActionResult:
	if hero == null or hero.character_id.is_empty():
		return ActionResult.failure("A hero needs a character id to join an army.")
	if not KINDS.has(kind):
		return ActionResult.failure("\"%s\" isn't a kind of hero; use %s." % [kind, ", ".join(KINDS)])
	if has_hero(hero.character_id):
		return ActionResult.failure("%s is already in %s." % [hero.name, name])
	if kind == KIND_GENERIC and not ArmyCommanders.buildings().has(building):
		return ActionResult.failure("A generic commander must come from a military building: %s." % ", ".join(ArmyCommanders.buildings()))
	if free_slots() < 1:
		return ActionResult.failure("%s is full (%d slots)." % [name, slot_count()])
	heroes.append(hero)
	hero_kinds[hero.character_id] = kind
	if kind == KIND_GENERIC:
		hero_buildings[hero.character_id] = building
	if commander_id.is_empty():
		commander_id = hero.character_id
		leaderless = false
	return ActionResult.success("%s joins %s." % [hero.name, name])


func remove_hero(character_id: String) -> ActionResult:
	var hero: CharacterState = hero_by_id(character_id)
	if hero == null:
		return ActionResult.failure("%s isn't in %s." % [character_id, name])
	heroes.erase(hero)
	hero_kinds.erase(character_id)
	hero_buildings.erase(character_id)
	if commander_id == character_id:
		succeed_commander()
	return ActionResult.success("%s leaves %s." % [hero.name, name])


func has_hero(character_id: String) -> bool:
	return hero_by_id(character_id) != null


func hero_by_id(character_id: String) -> CharacterState:
	for hero: CharacterState in heroes:
		if hero.character_id == character_id:
			return hero
	return null


func kind_of(character_id: String) -> String:
	return str(hero_kinds.get(character_id, ""))


func commander() -> CharacterState:
	return hero_by_id(commander_id)


func set_commander(character_id: String) -> ActionResult:
	var hero: CharacterState = hero_by_id(character_id)
	if hero == null:
		return ActionResult.failure("Only a hero in %s can command it." % name)
	if not is_standing(hero):
		return ActionResult.failure("%s can't command while down." % hero.name)
	commander_id = character_id
	leaderless = false
	return ActionResult.success("%s now commands %s." % [hero.name, name])


## Why the army can't march, or "": it needs a commander and at least MIN_TROOPS regiments, and
## no more than SLOTS slots used.
func assembly_problem() -> String:
	if commander() == null:
		return "%s needs a commander." % name
	var needed: int = _data().int_value(COMBAT, "MIN_TROOPS")
	if troops.size() < needed:
		return "%s needs at least %d troops (it has %d)." % [name, needed, troops.size()]
	if slots_used() > slot_count():
		return "%s uses %d slots; the most is %d." % [name, slots_used(), slot_count()]
	return ""


static func is_standing(hero: CharacterState) -> bool:
	return hero.is_alive() and hero.hp > 0


## The highest Leadership among the heroes still standing; 0 if there's none.
func leadership() -> int:
	var best: int = 0
	for hero: CharacterState in heroes:
		if is_standing(hero):
			best = maxi(best, hero.total_stat("Leadership"))
	return best


## The commander is down or gone: the next standing hero (in joining order) takes command.
## Returns the new commander's id, or "" if the army is now leaderless.
func succeed_commander() -> String:
	var current: CharacterState = commander()
	if current != null and is_standing(current):
		return commander_id
	commander_id = ""
	for hero: CharacterState in heroes:
		if is_standing(hero):
			commander_id = hero.character_id
			break
	leaderless = commander_id.is_empty()
	return commander_id


## Extra damage in percent for [param troop]: every standing hero's army buff (by kind) plus a
## standing generic commander's building bonus when it covers the troop.
func damage_bonus(troop: TroopState) -> float:
	var buffs: Dictionary = _data().dict_value(COMBAT, "HERO_ARMY_DAMAGE_PERCENT")
	var total: float = 0.0
	for hero: CharacterState in heroes:
		if not is_standing(hero):
			continue
		var kind: String = kind_of(hero.character_id)
		total += float(buffs.get(kind, 0))
		if kind == KIND_GENERIC:
			total += ArmyCommanders.bonus_for(str(hero_buildings.get(hero.character_id, "")), troop.troop_id)
	return total


## After a battle: regiments with no one standing and heroes who fell leave the army (their
## command passes on first). Returns the names removed.
func remove_fallen() -> PackedStringArray:
	var removed: PackedStringArray = PackedStringArray()
	succeed_commander()
	for troop: TroopState in troops.duplicate():
		if troop.is_destroyed():
			troops.erase(troop)
			removed.append(troop.display_name())
	for hero: CharacterState in heroes.duplicate():
		if not is_standing(hero):
			heroes.erase(hero)
			hero_kinds.erase(hero.character_id)
			hero_buildings.erase(hero.character_id)
			removed.append(hero.name)
	if heroes.is_empty():
		commander_id = ""
		leaderless = true
	return removed


## A leaderless army may only march home until it gets a new commander.
func can_only_march_home() -> bool:
	return leaderless


func to_dict() -> Dictionary:
	var troop_list: Array = []
	for troop: TroopState in troops:
		troop_list.append(troop.to_dict())
	var hero_list: Array = []
	for hero: CharacterState in heroes:
		hero_list.append(hero.to_dict())
	return {
		"army_id": army_id, "name": name, "home_location_id": home_location_id, "troops": troop_list,
		"heroes": hero_list, "hero_kinds": hero_kinds.duplicate(), "hero_buildings": hero_buildings.duplicate(),
		"commander_id": commander_id, "leaderless": leaderless,
	}


static func from_dict(data: Dictionary, errors: Array[String] = []) -> ArmyState:
	var army: ArmyState = create(str(data.get("army_id", "")), str(data.get("name", "Army")), str(data.get("home_location_id", "")))
	for entry: Variant in data.get("troops", []) as Array:
		var troop: TroopState = TroopState.from_dict(entry as Dictionary, errors)
		if troop == null:
			return null
		army.troops.append(troop)
	for entry: Variant in data.get("heroes", []) as Array:
		army.heroes.append(CharacterState.from_dict(entry as Dictionary))
	army.hero_kinds = (data.get("hero_kinds", {}) as Dictionary).duplicate()
	army.hero_buildings = (data.get("hero_buildings", {}) as Dictionary).duplicate()
	army.commander_id = str(data.get("commander_id", ""))
	army.leaderless = bool(data.get("leaderless", false))
	return army
