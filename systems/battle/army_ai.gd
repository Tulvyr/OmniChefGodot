class_name ArmyAI
extends RefCounted
## The computer's side of an army battle (and both sides of an auto-resolved one).
##
## Each token looks at every tile it can reach this turn and every enemy it could hit from
## there, and picks the best: the most damage for the enemy's size, role bonuses (spears on
## horses), a cavalry charge, finishing off a weak regiment, and not standing archers or heroes
## next to many enemies. With nothing in reach it marches toward the nearest enemy. Heroes rally
## a battered regiment nearby when they can, and a badly hurt hero pulls back.

const COMBAT: String = "army/troop_combat"
## A regiment below this share of its starting HP is worth rallying.
const RALLY_BELOW: float = 0.75
## A hero below this share of their HP stays out of the fight.
const HERO_CAUTION_BELOW: float = 0.35


## Play the current token's turn. Returns the action's result.
## A hero badly hurt drinks a potion first (the party AI's rule, battle_ai.json), then a unit
## with a standing order follows it, then the normal plan.
static func take_turn(battle: ArmyBattle) -> ActionResult:
	var actor: ArmyFighter = battle.current()
	if actor == null:
		return ActionResult.failure("The battle is over.")
	if actor.is_hero():
		var item: String = BattleAI._choose_item(actor.hero)
		if not item.is_empty():
			var used: ActionResult = battle.use_item(item)
			if used.ok:
				return used
	var ordered: ActionResult = UnitOrders.take_turn(battle)
	if ordered != null:
		return ordered
	if actor.is_hero():
		var rallied: ActionResult = _try_rally(battle, actor)
		if rallied != null:
			return rallied
		if actor.hp_ratio() < HERO_CAUTION_BELOW:
			_move_to(battle, _safest_cell(battle, actor))
			var still: ActionResult = _try_rally(battle, actor)
			return still if still != null else battle.defend()
	var plan: Dictionary = _best_plan(battle, actor)
	if not plan.is_empty():
		_move_to(battle, plan["cell"] as Vector2i)
		var target: ArmyFighter = plan["target"] as ArmyFighter
		if target.is_active() and battle.reach_problem(actor, target).is_empty():
			return _strike(battle, actor, target)
	else:
		_move_to(battle, _advance_cell(battle, actor))
	var in_reach: Array[ArmyFighter] = battle.targets(actor)
	if not in_reach.is_empty():
		return _strike(battle, actor, _weakest(in_reach))
	if actor.is_hero():
		var after_move: ActionResult = _try_rally(battle, actor)
		if after_move != null:
			return after_move
	return battle.defend() if battle.map.next_to_enemy(battle.cell_of(actor), actor.side) else battle.wait()


## Let the AI play every turn that belongs to it, up to [param limit] turns.
static func run(battle: ArmyBattle, limit: int = 5000) -> void:
	var steps: int = 0
	while not battle.is_over() and battle.current().controlled_by_ai and steps < limit:
		var result: ActionResult = take_turn(battle)
		if not result.ok:
			battle.wait()
		steps += 1


static func _strike(battle: ArmyBattle, actor: ArmyFighter, target: ArmyFighter) -> ActionResult:
	if actor.is_hero():
		var moves: Dictionary = battle.skill_moves(actor)
		for skill_name: Variant in moves:
			var stats: Dictionary = Techniques.skill_move_stats(str(moves[skill_name]), 1)
			if bool(stats["damaging"]) and battle.ability_ready(actor, "skill:" + str(skill_name)):
				var used: ActionResult = battle.use_skill(str(skill_name), target.key)
				if used.ok:
					return used
	return battle.attack(target.key)


static func _try_rally(battle: ArmyBattle, actor: ArmyFighter) -> ActionResult:
	if not battle.ability_ready(actor, "rally"):
		return null
	var best: ArmyFighter = null
	for ally: ArmyFighter in battle.rally_targets(actor):
		if float(ally.hp()) / maxf(1.0, ally.start_hp) < RALLY_BELOW and (best == null or ally.hp_ratio() < best.hp_ratio()):
			best = ally
	return battle.rally(best.key) if best != null else null


static func _move_to(battle: ArmyBattle, cell: Vector2i) -> void:
	if cell != HexGrid.NO_CELL and cell != battle.cell_of(battle.current()):
		battle.move(cell)


## The best {cell, target} this turn, or {} if no enemy can be reached.
static func _best_plan(battle: ArmyBattle, actor: ArmyFighter) -> Dictionary:
	var here: Vector2i = battle.cell_of(actor)
	var options: Dictionary = battle.reachable_cells()
	options[here] = 0
	var foes: Array[ArmyFighter] = battle.opponents(actor)
	var charge_types: Array = GameDataStore.shared().array_value(COMBAT, "CHARGE_TYPES")
	var charge_min: int = GameDataStore.shared().int_value(COMBAT, "CHARGE_MIN_TILES")
	var best: Dictionary = {}
	var best_score: float = -INF
	for cell: Variant in options:
		var spot: Vector2i = cell as Vector2i
		var cost: int = int(options[cell])
		var danger: int = 0
		for foe: ArmyFighter in foes:
			if HexGrid.distance(spot, battle.cell_of(foe)) == 1:
				danger += 1
		for foe: ArmyFighter in foes:
			if not battle.reach_problem(actor, foe, spot).is_empty():
				continue
			var score: float = _value(actor, foe)
			if not actor.is_hero() and charge_types.has(actor.combat_type()) and battle.moved_this_turn() + cost >= charge_min:
				score *= 1.3
			if actor.is_ranged() or actor.is_hero():
				score -= danger * 25.0
			else:
				score -= maxi(0, danger - 1) * 10.0
			score -= cost * 0.5
			if score > best_score:
				best_score = score
				best = {"cell": spot, "target": foe}
	return best


## How much hitting [param foe] is worth: the share of it [param actor] would destroy, with the
## role bonus, plus a little for finishing off what's already hurt.
static func _value(actor: ArmyFighter, foe: ArmyFighter) -> float:
	var power: float
	if actor.is_hero():
		var span: Vector2i = actor.hero.weapon_range("physical")
		power = (span.x + span.y) / 2.0
		if not foe.is_hero():
			power *= GameDataStore.shared().float_value(COMBAT, "HERO_VS_TROOP_MULTIPLIER")
	else:
		power = actor.troop.soldiers() * float(actor.troop.stats()["damage_per_soldier"])
		if foe.is_hero():
			power *= GameDataStore.shared().float_value(COMBAT, "TROOP_VS_HERO_PERCENT") / 100.0
		else:
			power *= 1.0 + TroopCatalog.bonus_against(actor.troop.troop_id, foe.combat_type()) / 100.0
	if not foe.is_hero():
		power *= 1.0 - float(foe.troop.stats()["armour_percent"]) / 100.0
	var share: float = minf(1.0, power / maxf(1.0, foe.hp()))
	return share * 100.0 + (1.0 - foe.hp_ratio()) * 20.0 + (15.0 if foe.is_commander() else 0.0)


## With no one in reach: the reachable tile closest to the nearest enemy (ranged regiments and
## heroes stop short of walking into melee).
static func _advance_cell(battle: ArmyBattle, actor: ArmyFighter) -> Vector2i:
	var foes: Array[ArmyFighter] = battle.opponents(actor)
	if foes.is_empty():
		return HexGrid.NO_CELL
	var here: Vector2i = battle.cell_of(actor)
	var best: Vector2i = here
	var best_gap: int = _nearest_gap(battle, here, foes)
	var options: Dictionary = battle.reachable_cells()
	for cell: Variant in options:
		var gap: int = _nearest_gap(battle, cell as Vector2i, foes)
		if (actor.is_ranged() or actor.is_hero()) and gap <= 1:
			continue
		if gap < best_gap:
			best_gap = gap
			best = cell as Vector2i
	return best


static func _safest_cell(battle: ArmyBattle, actor: ArmyFighter) -> Vector2i:
	var foes: Array[ArmyFighter] = battle.opponents(actor)
	var best: Vector2i = battle.cell_of(actor)
	var best_gap: int = _nearest_gap(battle, best, foes)
	var options: Dictionary = battle.reachable_cells()
	for cell: Variant in options:
		var gap: int = _nearest_gap(battle, cell as Vector2i, foes)
		if gap > best_gap:
			best_gap = gap
			best = cell as Vector2i
	return best


static func _nearest_gap(battle: ArmyBattle, cell: Vector2i, foes: Array[ArmyFighter]) -> int:
	var gap: int = 1 << 20
	for foe: ArmyFighter in foes:
		gap = mini(gap, HexGrid.distance(cell, battle.cell_of(foe)))
	return gap


static func _weakest(pool: Array[ArmyFighter]) -> ArmyFighter:
	var best: ArmyFighter = pool[0]
	for each: ArmyFighter in pool:
		if each.hp_ratio() < best.hp_ratio():
			best = each
	return best
