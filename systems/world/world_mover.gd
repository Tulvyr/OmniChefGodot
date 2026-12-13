class_name WorldMover
extends RefCounted
## Something that walks the world map: an army ([ArmyState]) or a party of heroes. It has a hex,
## a planned path, and movement points for today. [WorldTravel] has the rules for moving it.

const KIND_ARMY: String = "army"
const KIND_PARTY: String = "party"
const SIDE_PLAYER: String = "player"
const SIDE_HOSTILE: String = "hostile"

var id: String = ""
var kind: String = KIND_ARMY
var side: String = SIDE_PLAYER
var name: String = ""
var cell: Vector2i = Vector2i.ZERO
## The hex it stood on before its last step (a beaten army falls back there).
var previous_cell: Vector2i = Vector2i.ZERO
## Its home: the home town for your army and party, the camp for a warband.
var home_cell: Vector2i = Vector2i.ZERO
## For an army.
var army: ArmyState = null
## For a party.
var heroes: Array[CharacterState] = []
## Hexes still to walk, in order (not including the one it stands on).
var path: Array[Vector2i] = []
var movement_left: int = 0
## Whole days it still has to spend crossing a mountain before it can move again.
var resting_days: int = 0


static func for_army(id_: String, army_: ArmyState, side_: String, at: Vector2i) -> WorldMover:
	var mover: WorldMover = WorldMover.new()
	mover.id = id_
	mover.kind = KIND_ARMY
	mover.side = side_
	mover.name = army_.name
	mover.army = army_
	mover.cell = at
	mover.previous_cell = at
	mover.home_cell = at
	mover.movement_left = mover.max_points()
	return mover


static func for_party(id_: String, name_: String, heroes_: Array[CharacterState], at: Vector2i) -> WorldMover:
	var mover: WorldMover = WorldMover.new()
	mover.id = id_
	mover.kind = KIND_PARTY
	mover.side = SIDE_PLAYER
	mover.name = name_
	mover.heroes = heroes_
	mover.cell = at
	mover.previous_cell = at
	mover.home_cell = at
	mover.movement_left = mover.max_points()
	return mover


func is_army() -> bool:
	return kind == KIND_ARMY


func is_player() -> bool:
	return side == SIDE_PLAYER


## Movement points per day for its kind.
func max_points() -> int:
	return int(GameDataStore.shared().dict_value(WorldTravel.TABLE, "MOVEMENT_POINTS").get(kind, 1))


## An army flies when it has regiments and every one of them can fly (the Python rule: heroes ride
## along). Parties walk.
func flies() -> bool:
	if not is_army() or army.troops.is_empty():
		return false
	var capability: String = GameDataStore.shared().string_value(WorldTravel.TABLE, "FLIGHT_CAPABILITY")
	for troop: TroopState in army.troops:
		if not (TroopCatalog.definition(troop.troop_id).get("capabilities", []) as Array).has(capability):
			return false
	return true


## Still able to fight: some regiment with soldiers standing or some hero standing.
func can_fight() -> bool:
	if not is_army():
		return false
	for troop: TroopState in army.troops:
		if troop.soldiers() > 0:
			return true
	for hero: CharacterState in army.heroes:
		if ArmyState.is_standing(hero):
			return true
	return false


## Short line for the side panel, e.g. "Your Army: 6 regiments, 520 soldiers, 1 hero".
func summary() -> String:
	if not is_army():
		return "%s: %d heroes" % [name, heroes.size()]
	var soldiers: int = 0
	for troop: TroopState in army.troops:
		soldiers += troop.soldiers()
	return "%s: %d regiments, %d soldiers, %d hero%s" % [name, army.troops.size(), soldiers, army.heroes.size(),
		"" if army.heroes.size() == 1 else "es"]
