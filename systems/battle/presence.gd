class_name Presence
extends RefCounted
## The Martial Exotic Presence: an intent (rally, intimidate, challenge or command) that works on
## everyone within PRESENCE_RADIUS tiles of its center. The center is the fighter itself, or an
## ally it chose if it is a Field Marshal ([member ExoticResource.anchor]).
##
## [PartyBattle] asks [method felt_by] wherever an intent matters.

const TABLE: String = "battle/abilities"
const HOSTILE: Array[String] = ["intimidate", "challenge"]


static func radius() -> int:
	return GameDataStore.shared().int_value(TABLE, "PRESENCE_RADIUS")


static func rule(intent: String, key: String) -> float:
	return float((GameDataStore.shared().dict_value(TABLE, "ABILITIES")["martial.presence." + intent] as Dictionary)[key])


## Who the zone of [param holder] is centered on.
static func center_of(battle: PartyBattle, holder: BattleUnit) -> BattleUnit:
	var anchor: BattleUnit = battle.fighter(holder.resource.anchor)
	return anchor if anchor != null and anchor.is_active() else holder


## A fighter projecting [param intent] onto [param unit], or null. Intimidate and challenge come
## from opponents, rally and command from its own side. Several don't add up.
static func felt_by(battle: PartyBattle, unit: BattleUnit, intent: String) -> BattleUnit:
	if not battle.map.has_occupant(unit.key):
		return null
	for holder: BattleUnit in battle.units:
		if holder.resource == null or holder.resource.state != intent or not holder.is_active() or holder.stunned:
			continue
		if HOSTILE.has(intent) != (holder.side != unit.side):
			continue
		if battle.distance(center_of(battle, holder), unit) <= radius():
			return holder
	return null


## The tiles a fighter's presence covers now (none if it has no intent).
static func tiles(battle: PartyBattle, holder: BattleUnit) -> Array[Vector2i]:
	if holder.resource == null or holder.resource.state.is_empty() or not holder.is_active():
		return []
	return battle.map.grid.cells_within(battle.cell_of(center_of(battle, holder)), radius())
