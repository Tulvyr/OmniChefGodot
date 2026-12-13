class_name ArmyLogistics
extends RefCounted
## Looking after an army between battles: healing, refills and upkeep. These are plain rules
## that take the town's details as a dictionary, so they work before towns are ported:
##
##   town = {"buildings": {"barracks": 4, ...}, "troop_qualities": {"archer": "Rare", ...}}
##
## "buildings" is each building's level; "troop_qualities" is the best quality the town can
## train each troop at (its lineages). A troop the town has no lineage for counts as Common.

const COMBAT: String = "army/troop_combat"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


# ----- healing -----


## Station the army in a town for [param days]: TOWN_HEALING_PERCENT_PER_DAY of each regiment's
## wounded (of its full size) get back up per day, and heroes recover
## HERO_TOWN_HEALING_PERCENT_PER_DAY of their HP per day. Returns {soldiers, hero_hp}.
static func heal_in_town(army: ArmyState, days: float) -> Dictionary:
	var soldiers_back: int = 0
	var hero_hp: int = 0
	if days <= 0.0:
		return {"soldiers": 0, "hero_hp": 0}
	var troop_rate: float = _data().float_value(COMBAT, "TOWN_HEALING_PERCENT_PER_DAY") / 100.0
	for troop: TroopState in army.troops:
		soldiers_back += troop.heal_wounded(ceili(troop.max_soldiers * troop_rate * days))
	var hero_rate: float = _data().float_value(COMBAT, "HERO_TOWN_HEALING_PERCENT_PER_DAY") / 100.0
	for hero: CharacterState in army.heroes:
		if not hero.is_alive():
			continue
		var before: int = hero.hp
		hero.hp = mini(hero.max_hp(), hero.hp + ceili(hero.max_hp() * hero_rate * days))
		hero_hp += hero.hp - before
	return {"soldiers": soldiers_back, "hero_hp": hero_hp}


# ----- refills -----


## Why [param town] can't refill [param troop], or "": it needs the building that trains the
## troop (at the level its tier needs) and must train it at the troop's quality or better.
static func refill_problem(troop: TroopState, town: Dictionary) -> String:
	if troop.dead() <= 0:
		return "%s has no losses to refill." % troop.display_name()
	var buildings: Dictionary = town.get("buildings", {}) as Dictionary
	var needed: Dictionary = TroopCatalog.training_requirement(troop.troop_id)
	for building: Variant in needed:
		if int(buildings.get(building, 0)) < int(needed[building]):
			return "This town can't train %s: it needs a level %d %s." % [TroopCatalog.name_of(troop.troop_id),
				int(needed[building]), str(building).replace("_", " ")]
	var best: String = Qualities.normalize(str((town.get("troop_qualities", {}) as Dictionary).get(troop.troop_id, "Common")))
	if Qualities.index_of(best) < Qualities.index_of(troop.quality):
		return "This town trains %s only up to %s; %s is %s." % [TroopCatalog.name_of(troop.troop_id), best,
			troop.display_name(), troop.quality]
	return ""


## The share of the regiment that is dead (0-1): what a refill pays for.
static func refill_share(troop: TroopState) -> float:
	return float(troop.dead()) / troop.max_soldiers if troop.max_soldiers > 0 else 0.0


## What refilling [param troop] costs: the troop's training cost times the share lost, rounded
## up. {food, wood, ..., copper}.
static func refill_cost(troop: TroopState) -> Dictionary:
	var share: float = refill_share(troop)
	var cost: Dictionary = {}
	var full: Dictionary = TroopCatalog.training_cost(troop.troop_id)
	for key: Variant in full:
		var amount: int = ceili(float(full[key]) * share - 1e-9)
		if amount > 0:
			cost[key] = amount
	return cost


## How long refilling takes: the training time times the share lost, rounded up.
static func refill_minutes(troop: TroopState) -> int:
	return ceili(TroopCatalog.training_minutes(troop.troop_id) * refill_share(troop) - 1e-9)


## Refill [param troop] at [param town]: its dead are replaced. Paying the cost and waiting the
## time are the town's job (step 5); the details say what they are.
static func refill(troop: TroopState, town: Dictionary) -> ActionResult:
	var problem: String = refill_problem(troop, town)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var cost: Dictionary = refill_cost(troop)
	var minutes: int = refill_minutes(troop)
	var joined: int = troop.refill_dead()
	return ActionResult.success("%d recruits join %s." % [joined, troop.display_name()],
		{"soldiers": joined, "cost": cost, "minutes": minutes})


# ----- upkeep -----


## What the army costs per day: every regiment's upkeep (troops.json) plus each generic
## commander's wage. {food, copper, arcane_crystal, ...}.
static func daily_upkeep(army: ArmyState) -> Dictionary:
	var total: Dictionary = {"food": 0, "copper": 0, "arcane_crystal": 0}
	for troop: TroopState in army.troops:
		var upkeep: Dictionary = TroopCatalog.daily_upkeep(troop.troop_id)
		for key: Variant in upkeep:
			total[key] = int(total.get(key, 0)) + int(upkeep[key])
	for hero: CharacterState in army.heroes:
		if army.kind_of(hero.character_id) == ArmyState.KIND_GENERIC:
			total["copper"] = int(total["copper"]) + _data().int_value(COMBAT, "GENERIC_COMMANDER_UPKEEP_COPPER_PER_DAY")
	return total
