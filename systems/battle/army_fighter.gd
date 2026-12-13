class_name ArmyFighter
extends RefCounted
## One token in an army battle: a regiment ([TroopState]) or a hero (a [BattleUnit] wrapping the
## hero's [CharacterState]), plus what the battle tracks about it. Heroes fight with their own
## stats, weapon and skills; regiments fight with their soldiers.

var key: String = ""
## ArmyBattle.SIDE_A or SIDE_B.
var side: String = ""
var army: ArmyState
var troop: TroopState
var hero: BattleUnit
var initiative: float = 0.0
var tiebreak: float = 0.0
var fled: bool = false
var defending: bool = false
var controlled_by_ai: bool = false
## Ability name -> the first round it can be used again.
var cooldowns: Dictionary = {}
## A regiment's HP and soldiers when the battle began (Rally never heals past it).
var start_hp: int = 0
var start_soldiers: int = 0
## Where it stood when it fled or fell (it's off the map then).
var last_cell: Vector2i = HexGrid.NO_CELL
## A standing order ([UnitOrders]): {} for none, or {"kind": hold, guard, target or kite, ...}.
var order: Dictionary = {}


static func for_troop(key_: String, troop_: TroopState, army_: ArmyState, side_: String, ai: bool) -> ArmyFighter:
	var fighter: ArmyFighter = ArmyFighter.new()
	fighter.key = key_
	fighter.troop = troop_
	fighter.army = army_
	fighter.side = side_
	fighter.controlled_by_ai = ai
	fighter.start_hp = troop_.hp
	fighter.start_soldiers = troop_.soldiers()
	return fighter


static func for_hero(key_: String, character_: CharacterState, army_: ArmyState, side_: String, ai: bool) -> ArmyFighter:
	var fighter: ArmyFighter = ArmyFighter.new()
	fighter.key = key_
	fighter.hero = BattleUnit.create(key_, character_, side_, ai)
	fighter.army = army_
	fighter.side = side_
	fighter.controlled_by_ai = ai
	fighter.start_hp = character_.hp
	fighter.start_soldiers = 1
	return fighter


func is_hero() -> bool:
	return hero != null


func character() -> CharacterState:
	return hero.character() if hero != null else null


func display_name() -> String:
	return hero.display_name() if hero != null else troop.display_name()


## The combat type of a regiment (infantry, ranged, cavalry...), or "hero".
func combat_type() -> String:
	return "hero" if hero != null else troop.combat_type()


func is_commander() -> bool:
	return hero != null and army.commander_id == character().character_id


func soldiers() -> int:
	return 1 if hero != null and hero.is_alive() else (0 if hero != null else troop.soldiers())


func hp() -> int:
	return hero.hp() if hero != null else troop.hp


func max_hp() -> int:
	return hero.max_hp() if hero != null else troop.max_hp()


func hp_ratio() -> float:
	return float(hp()) / max_hp() if max_hp() > 0 else 0.0


func is_alive() -> bool:
	return hp() > 0


func is_active() -> bool:
	return is_alive() and not fled


## Tiles it can move in a turn: a regiment's type speed, or the heroes' UNIT_SPEED.
func speed() -> int:
	if hero != null:
		return GameDataStore.shared().int_value("battle/battle_grid", "UNIT_SPEED")
	return TroopCatalog.speed(troop.troop_id)


## How far it can attack: 1 is melee; more needs line of sight.
func reach() -> int:
	if hero != null:
		return HexReach.range_for(hero.attack_kind())
	return TroopCatalog.reach(troop.troop_id)


func is_ranged() -> bool:
	return reach() > 1
