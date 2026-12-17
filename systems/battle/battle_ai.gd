class_name BattleAI
extends RefCounted
## Turn choices for computer-controlled fighters in a [PartyBattle], ported from the Python
## battle_ai.py, with movement added for the grid.
##
## First, as in Python: a bound fighter struggles; one carrying potions drinks its best healing
## potion below 35% HP, or cures its own affliction below 80% HP. A hero with combat skills uses
## Second Wind below 40% HP, Steadfast while afflicted below 50%, otherwise its best ready
## striking skill. A Boss sweeps when two or more opponents are in reach. Then each enemy type
## acts its own way:
##
## * Soldier: Shield Bash the healthiest opponent not already dazed, else hit the weakest.
## * Brute: go for the opponent with the most HP, with Crushing Blow when ready.
## * Rogue: go for the lowest share of max HP, Backstab when it is below half, dazed or bound.
## * Skirmisher: harass the opponent with the highest Intellect, with Twin Strike when ready.
## * Tank: guard a badly hurt ally nobody guards; defend itself below 30% HP; else hit the weakest.
## * Caster: Arcane Bolt the weakest while it has the mana.
## * Healer: Mend the most-hurt ally below half HP; else hit the weakest.
## * Controller: Daze the healthiest opponent not already dazed, when ready; else hit the weakest.
##
## Movement (new for the grid): targets the fighter can reach this turn come first ("focus weak
## targets" means the weakest it can actually get to). Melee fighters step next to their target
## by the cheapest route. Bow, crossbow and spell users pick a tile in range that keeps them as
## far from the nearest opponent as AI_RANGED_PREFERRED_DISTANCE. If the target is out of reach,
## they walk toward it and, unable to act on it, attack whoever is in reach or defend.
##
## Since the class redesign, everyone but Minions also minds reactions and announced attacks:
## they'd rather act on someone in reach than walk away from an enemy and be struck for it, and
## they step off tiles that are about to be hit. An enemy challenged by a Presence goes for the
## challenger. Elites and Bosses announce their big attacks where they catch the most opponents.
## Heroes on auto battle use their abilities in a simple way (see [method _use_abilities]).
##
## Choices are the same every time for the same battle state.

const AI: String = "rpg/battle_ai"
const GRID: String = "battle/battle_grid"
## What a plan needs to reach its target: weapon reach, spell range, the next tile, or nothing.
const NEED_WEAPON: String = "weapon"
const NEED_SPELL: String = "spell"
const NEED_SUPPORT: String = "support"
const NEED_NONE: String = "none"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _num(key: String) -> float:
	return _data().float_value(AI, key)


## Choose and carry out the current fighter's turn: move (maybe), then act.
static func take_turn(battle: PartyBattle) -> ActionResult:
	if battle.is_over():
		return ActionResult.failure("The battle is over.")
	var actor: BattleUnit = battle.current()
	if actor.is_bound():
		return battle.struggle()
	var ordered: ActionResult = UnitOrders.take_turn(battle)
	if ordered != null:
		return ordered
	var item: String = _choose_item(actor)
	var visible: Array[BattleUnit] = _visible_opponents(battle, actor)
	var plan: Dictionary = {"kind": "defend", "name": "", "target": null, "need": NEED_NONE}
	if not item.is_empty():
		plan["kind"] = "item"
		plan["name"] = item
	elif not visible.is_empty():
		var prepared: ActionResult = _wind_up(battle, actor)
		if prepared != null:
			return prepared
		plan = _plan(battle, actor, visible)
	var fell: ActionResult = _leave_marked_tile(battle, actor) if str(plan["need"]) == NEED_NONE else _position(battle, actor, plan)
	if fell != null:
		return fell
	if str(plan["kind"]) == "item":
		return battle.use_item(str(plan["name"]))
	plan = _use_abilities(battle, actor, plan)
	if str(plan["kind"]) == "defend":
		return battle.defend()
	var result: ActionResult = _carry_out(battle, plan)
	if result.ok:
		return result
	var in_reach: Array[BattleUnit] = battle.weapon_targets(actor)
	if not in_reach.is_empty():
		return battle.attack(_lowest(battle, in_reach, func(c: BattleUnit) -> float: return float(c.hp())).key)
	return battle.defend()


## Play AI turns until a fighter the player controls is up (or the battle ends).
static func run_ai_turns(battle: PartyBattle, limit: int = 500) -> Array[ActionResult]:
	var results: Array[ActionResult] = []
	while not battle.is_over() and battle.current().controlled_by_ai and results.size() < limit:
		results.append(take_turn(battle))
	return results


# ----- choosing -----


static func _visible_opponents(battle: PartyBattle, actor: BattleUnit) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for other: BattleUnit in battle.opponents(actor):
		if battle.can_see(actor, other):
			result.append(other)
	return result


## The strongest healing potion below ITEM_HEAL_BELOW, else a cure for one of its own
## afflictions below ITEM_CURE_BELOW, else "".
static func _choose_item(actor: BattleUnit) -> String:
	var stock: Dictionary = actor.consumables()
	if stock.is_empty():
		return ""
	if actor.hp_ratio() < _num("ITEM_HEAL_BELOW"):
		for item: String in _data().string_list(AI, "HEALING_ITEMS_BEST_FIRST"):
			if int(stock.get(item, 0)) > 0:
				return item
	if actor.hp_ratio() < _num("ITEM_CURE_BELOW"):
		var kinds: Array = actor.afflictions.keys()
		kinds.sort()
		var cures: Dictionary = _data().dict_value(AI, "CURE_ITEM_BY_AFFLICTION")
		for kind: Variant in kinds:
			var item: String = str(cures.get(kind, ""))
			if not item.is_empty() and int(stock.get(item, 0)) > 0:
				return item
	return ""


## The member of [param pool] with the lowest [param score], ties broken by turn order.
static func _lowest(battle: PartyBattle, pool: Array[BattleUnit], score: Callable) -> BattleUnit:
	var best: BattleUnit = null
	var best_score: float = 0.0
	for candidate: BattleUnit in pool:
		var value: float = float(score.call(candidate))
		if best == null or value < best_score or (is_equal_approx(value, best_score) and battle.order.find(candidate) < battle.order.find(best)):
			best = candidate
			best_score = value
	return best


static func _where(pool: Array[BattleUnit], keep: Callable) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for candidate: BattleUnit in pool:
		if bool(keep.call(candidate)):
			result.append(candidate)
	return result


static func _is_dazed(fighter: BattleUnit) -> bool:
	return fighter.stunned


static func _plan_of(kind: String, name: String, target: BattleUnit, need: String) -> Dictionary:
	return {"kind": kind, "name": name, "target": target, "need": need}


## Opponents in [param visible] the actor could act on this turn under [param need] (after
## moving); all of [param visible] if none.
##
## A challenger among them is the only one that counts, and if walking away would draw a strike,
## opponents it can act on from where it stands come first.
static func _pool(battle: PartyBattle, actor: BattleUnit, visible: Array[BattleUnit], need: String) -> Array[BattleUnit]:
	var cells: Array[Vector2i] = _candidate_cells(battle)
	var result: Array[BattleUnit] = []
	var challenger: BattleUnit = Presence.felt_by(battle, actor, "challenge")
	if visible.has(challenger) and cells.any(func(cell: Vector2i) -> bool: return _meets(battle, actor, cell, challenger, need)):
		return [challenger]
	if _is_threatened(battle, actor):
		result = _where(visible, func(other: BattleUnit) -> bool: return _meets(battle, actor, battle.cell_of(actor), other, need))
		if not result.is_empty():
			return result
	for other: BattleUnit in visible:
		for cell: Vector2i in cells:
			if _meets(battle, actor, cell, other, need):
				result.append(other)
				break
	return result if not result.is_empty() else visible


static func _attack_weakest(battle: PartyBattle, actor: BattleUnit, visible: Array[BattleUnit]) -> Dictionary:
	var pool: Array[BattleUnit] = _pool(battle, actor, visible, NEED_WEAPON)
	return _plan_of("attack", "", _lowest(battle, pool, func(c: BattleUnit) -> float: return float(c.hp())), NEED_WEAPON)


static func _plan(battle: PartyBattle, actor: BattleUnit, visible: Array[BattleUnit]) -> Dictionary:
	var skill_plan: Dictionary = _skill_plan(battle, actor, visible)
	if not skill_plan.is_empty():
		return skill_plan
	if actor.rank() == "Boss" and battle.weapon_targets(actor).size() >= int(_num("BOSS_SWEEP_MIN_TARGETS")) \
			and battle.technique_ready(actor, "sweep"):
		return _plan_of("technique", "sweep", null, NEED_NONE)
	var weapon_pool: Array[BattleUnit] = _pool(battle, actor, visible, NEED_WEAPON)
	match actor.enemy_type():
		"Soldier":
			var fresh: Array[BattleUnit] = _where(weapon_pool, func(c: BattleUnit) -> bool: return not _is_dazed(c))
			if not fresh.is_empty() and battle.technique_ready(actor, "shield_bash"):
				return _plan_of("technique", "shield_bash", _lowest(battle, fresh, func(c: BattleUnit) -> float: return -float(c.hp())), NEED_WEAPON)
		"Brute":
			var target: BattleUnit = _lowest(battle, weapon_pool, func(c: BattleUnit) -> float: return -float(c.hp()))
			if battle.technique_ready(actor, "crushing_blow"):
				return _plan_of("technique", "crushing_blow", target, NEED_WEAPON)
			return _plan_of("attack", "", target, NEED_WEAPON)
		"Rogue":
			var target: BattleUnit = _lowest(battle, weapon_pool, func(c: BattleUnit) -> float: return c.hp_ratio())
			var opening: bool = target.hp_ratio() < _num("ROGUE_BACKSTAB_BELOW") or _is_dazed(target) or target.is_bound()
			if opening and battle.technique_ready(actor, "backstab"):
				return _plan_of("technique", "backstab", target, NEED_WEAPON)
			return _plan_of("attack", "", target, NEED_WEAPON)
		"Skirmisher":
			var target: BattleUnit = _lowest(battle, weapon_pool, func(c: BattleUnit) -> float: return -float(c.stat("Intellect")) * 10000.0 + float(c.hp()))
			if battle.technique_ready(actor, "twin_strike"):
				return _plan_of("technique", "twin_strike", target, NEED_WEAPON)
			return _plan_of("attack", "", target, NEED_WEAPON)
		"Tank":
			var guarded: PackedStringArray = PackedStringArray()
			for other: BattleUnit in battle.units:
				if other.is_active() and not other.guarding.is_empty():
					guarded.append(other.guarding)
			var hurt: Array[BattleUnit] = _where(battle.allies(actor), func(c: BattleUnit) -> bool:
				return c != actor and c.hp_ratio() < _num("TANK_GUARD_BELOW") and not guarded.has(c.key))
			if not hurt.is_empty():
				return _plan_of("guard", "", _lowest(battle, hurt, func(c: BattleUnit) -> float: return c.hp_ratio()), NEED_SUPPORT)
			if actor.hp_ratio() < _num("TANK_DEFEND_BELOW"):
				return _plan_of("defend", "", null, NEED_NONE)
		"Caster":
			if battle.technique_ready(actor, "arcane_bolt"):
				var pool: Array[BattleUnit] = _pool(battle, actor, visible, NEED_SPELL)
				return _plan_of("technique", "arcane_bolt", _lowest(battle, pool, func(c: BattleUnit) -> float: return float(c.hp())), NEED_SPELL)
		"Healer":
			var hurt: Array[BattleUnit] = _where(battle.allies(actor), func(c: BattleUnit) -> bool:
				return c.hp_ratio() < _num("HEALER_MEND_BELOW") or (not c.afflictions.is_empty() and c.hp_ratio() < _num("HEALER_CURE_BELOW")))
			if not hurt.is_empty() and battle.technique_ready(actor, "mend"):
				return _plan_of("technique", "mend", _lowest(battle, hurt, func(c: BattleUnit) -> float: return c.hp_ratio()), NEED_SPELL)
		"Controller":
			var spell_pool: Array[BattleUnit] = _pool(battle, actor, visible, NEED_SPELL)
			var fresh: Array[BattleUnit] = _where(spell_pool, func(c: BattleUnit) -> bool: return not _is_dazed(c))
			if not fresh.is_empty() and battle.technique_ready(actor, "daze"):
				return _plan_of("technique", "daze", _lowest(battle, fresh, func(c: BattleUnit) -> float: return -float(c.hp())), NEED_SPELL)
	return _attack_weakest(battle, actor, visible)


## A hero's combat skill worth using now (see the class notes), or {}.
static func _skill_plan(battle: PartyBattle, actor: BattleUnit, visible: Array[BattleUnit]) -> Dictionary:
	var moves: Dictionary = battle.skill_moves(actor)
	if moves.is_empty():
		return {}
	var names: Array = moves.keys()
	names.sort()
	var ready: Array = names.filter(func(n: Variant) -> bool: return battle.skill_ready(actor, str(n)))
	for skill_name: Variant in ready:
		var move: String = str(moves[skill_name])
		if move == "second_wind" and actor.hp_ratio() < _num("SKILL_SECOND_WIND_BELOW"):
			return _plan_of("skill", str(skill_name), null, NEED_NONE)
		if move == "steadfast" and not actor.afflictions.is_empty() and actor.hp_ratio() < _num("SKILL_STEADFAST_BELOW"):
			return _plan_of("skill", str(skill_name), null, NEED_NONE)
	var priority: PackedStringArray = _data().string_list(AI, "SKILL_STRIKE_PRIORITY")
	var best_name: String = ""
	var best_rank: int = priority.size()
	for skill_name: Variant in ready:
		var index: int = priority.find(str(moves[skill_name]))
		if index >= 0 and index < best_rank:
			best_rank = index
			best_name = str(skill_name)
	if best_name.is_empty():
		return {}
	var pool: Array[BattleUnit] = _pool(battle, actor, visible, NEED_WEAPON)
	return _plan_of("skill", best_name, _lowest(battle, pool, func(c: BattleUnit) -> float: return float(c.hp())), NEED_WEAPON)


# ----- reactions and announced attacks -----


## Whether a fighter minds reactions and marked tiles at all (Minions don't).
static func heeds(actor: BattleUnit) -> bool:
	return not _data().string_list(AI, "HEEDLESS_RANKS").has(actor.rank())


## Walking away from here would get it struck, and it cares.
static func _is_threatened(battle: PartyBattle, actor: BattleUnit) -> bool:
	return heeds(actor) and not battle.opportunity_threats(actor, battle.cell_of(actor)).is_empty()


static func _is_marked(battle: PartyBattle, actor: BattleUnit, cell: Vector2i) -> bool:
	return heeds(actor) and not battle.telegraphs_on(actor, cell).is_empty()


## Step off a tile that is about to be hit, to the nearest safe one. Returns the move's result if
## the mover fell on the way, else null.
static func _leave_marked_tile(battle: PartyBattle, actor: BattleUnit) -> ActionResult:
	if not _is_marked(battle, actor, battle.cell_of(actor)):
		return null
	var costs: Dictionary = battle.reachable_cells()
	var best: Vector2i = HexGrid.NO_CELL
	for cell: Vector2i in costs:
		if not _is_marked(battle, actor, cell) and (best == HexGrid.NO_CELL or [costs[cell], cell.y, cell.x] < [costs[best], best.y, best.x]):
			best = cell
	if best == HexGrid.NO_CELL:
		return null
	var moved: ActionResult = battle.move(best)
	return moved if bool(moved.details.get("turn_over", false)) else null


## Announce a big attack if one is ready and catches enough opponents: the tile to stand on and
## the one to aim at that catch the most, moving as little as possible. Null if it isn't worth it.
static func _wind_up(battle: PartyBattle, actor: BattleUnit) -> ActionResult:
	for ability: String in Telegraph.known_by(actor):
		if not battle.wind_up_ready(actor, ability):
			continue
		var rules: Dictionary = Telegraph.rules(ability)
		var foes: Array[BattleUnit] = _visible_opponents(battle, actor)
		var aims: Dictionary = {}
		for foe: BattleUnit in foes:
			for cell: Vector2i in battle.map.grid.cells_within(battle.cell_of(foe), int(rules["radius"])):
				aims[cell] = foes.filter(func(other: BattleUnit) -> bool: return HexGrid.distance(battle.cell_of(other), cell) <= int(rules["radius"])).size()
		var costs: Dictionary = battle.reachable_cells()
		var stands: Array[Vector2i] = [battle.cell_of(actor)]
		if not _is_threatened(battle, actor):
			stands = _candidate_cells(battle)
		var best: Array = []  # [-caught, cost, stand, aim]
		for stand: Vector2i in stands:
			for aim: Vector2i in aims:
				if HexGrid.distance(stand, aim) > int(rules["range"]) or (int(rules["range"]) > 1 and not HexReach.has_line_of_sight(battle.map, stand, aim)):
					continue
				var score: Array = [-int(aims[aim]), int(costs.get(stand, 0)), stand, aim]
				if best.is_empty() or score < best:
					best = score
		if best.is_empty() or -int(best[0]) < mini(int(_num("WIND_UP_MIN_TARGETS")), foes.size()):
			continue
		if best[2] as Vector2i != battle.cell_of(actor):
			battle.move(best[2] as Vector2i)
		var result: ActionResult = battle.wind_up(ability, best[3] as Vector2i)
		if result.ok:
			return result
	return null


# ----- abilities -----


static func _ready_ability(battle: PartyBattle, id: String) -> bool:
	return battle.abilities(battle.current()).has(id) and BattleAbilities.problem(battle, id).is_empty()


## How a hero on auto battle uses its class abilities once it's in place. Returns the plan, or a
## better one:
## - sets a Presence: Rally while anyone on its side is hurt, else Command
## - Hundred Techniques and the Path Ultimate as soon as they're any use
## - a Finisher with enough Flow: Broken rhythm on an enemy preparing an attack, else Burst
## - Feint before striking, otherwise Brace (both during Hundred Techniques)
static func _use_abilities(battle: PartyBattle, actor: BattleUnit, plan: Dictionary) -> Dictionary:
	if battle.abilities(actor).is_empty():
		return plan
	var target: BattleUnit = plan["target"] as BattleUnit
	var in_reach: bool = target != null and target.side != actor.side and battle.weapon_targets(actor).has(target)
	var hurt: bool = battle.allies(actor).any(func(ally: BattleUnit) -> bool: return ally.hp_ratio() < _num("AI_RALLY_BELOW"))
	var intent: String = "rally" if hurt else "command"
	if actor.resource != null and actor.resource.archetype == "states" and actor.resource.state != intent and _ready_ability(battle, "martial.presence." + intent):
		battle.use_ability("martial.presence." + intent, actor.key)
	if in_reach and _ready_ability(battle, "fighter.ultimate"):
		battle.use_ability("fighter.ultimate")
	if in_reach and _ready_ability(battle, "fighter.feint"):
		battle.use_ability("fighter.feint", target.key)
	if _ready_ability(battle, "fighter.brace"):
		battle.use_ability("fighter.brace")
	var flow: int = actor.resource.count if actor.resource != null and actor.resource.archetype == "stacks" else 0
	if in_reach and battle.telegraph_of(target) != null and flow >= int(_num("AI_INTERRUPT_FLOW")) and _ready_ability(battle, "martial.flow.broken_rhythm"):
		return _plan_of("ability", "martial.flow.broken_rhythm", target, NEED_NONE)
	for id: String in battle.abilities(actor):
		if str(BattleAbilities.rules(id).get("tier", "")) == "path_ultimate" and _ready_ability(battle, id) and _ultimate_helps(battle, actor, id, in_reach):
			return _plan_of("ability", id, target, NEED_NONE)
	if in_reach and flow >= int(_num("AI_FINISHER_FLOW")) and _ready_ability(battle, "martial.flow.burst"):
		return _plan_of("ability", "martial.flow.burst", target, NEED_NONE)
	return plan


static func _ultimate_helps(battle: PartyBattle, actor: BattleUnit, id: String, in_reach: bool) -> bool:
	match str(ClassPathCatalog.entry("path_ultimates", id).get("template", "")):
		"salvation":
			var radius: int = int(BattleAbilities.rules(id)["radius"])
			return battle.allies(actor).any(func(ally: BattleUnit) -> bool:
				return ally.hp_ratio() < _num("AI_SALVATION_BELOW") and battle.distance(actor, ally) <= radius)
		"field":
			return battle.allies(actor).size() >= 2
	return in_reach


# ----- moving -----


## Where the current fighter could end its movement: where it stands, plus every reachable tile.
static func _candidate_cells(battle: PartyBattle) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [battle.cell_of(battle.current())]
	for cell: Variant in battle.reachable_cells():
		cells.append(cell as Vector2i)
	return cells


## Could [param actor], standing on [param cell], act on [param target] under [param need]?
static func _meets(battle: PartyBattle, actor: BattleUnit, cell: Vector2i, target: BattleUnit, need: String) -> bool:
	if target == null or need == NEED_NONE:
		return true
	var to: Vector2i = battle.cell_of(target)
	if target == actor:
		return true
	var gap: int = HexGrid.distance(cell, to)
	match need:
		NEED_SUPPORT:
			return gap <= _data().int_value(GRID, "SUPPORT_RANGE")
		NEED_SPELL:
			return gap <= _data().int_value(GRID, "SPELL_RANGE") and (gap <= 1 or HexReach.has_line_of_sight(battle.map, cell, to))
		_:
			if actor.attack_kind() == HexReach.MELEE:
				return gap <= HexReach.range_for(HexReach.MELEE)
			return gap <= HexReach.range_for(HexReach.RANGED) and HexReach.has_line_of_sight(battle.map, cell, to)


## Nearest opponent's distance from [param cell].
static func _nearest_opponent(battle: PartyBattle, actor: BattleUnit, cell: Vector2i) -> int:
	var nearest: int = 1000
	for other: BattleUnit in battle.opponents(actor):
		nearest = mini(nearest, HexGrid.distance(cell, battle.cell_of(other)))
	return nearest


## True for fighters that act from a distance: bows and crossbows, and spell plans.
static func _keeps_distance(actor: BattleUnit, plan: Dictionary) -> bool:
	return str(plan["need"]) == NEED_SPELL or (str(plan["need"]) == NEED_WEAPON and actor.attack_kind() == HexReach.RANGED)


## Move to the best tile for [param plan] (or toward its target if it can't be reached). Returns
## the move's result if an opportunity attack felled the mover, so its turn is over; else null.
static func _position(battle: PartyBattle, actor: BattleUnit, plan: Dictionary) -> ActionResult:
	var target: BattleUnit = plan["target"] as BattleUnit
	var need: String = str(plan["need"])
	if target == null or need == NEED_NONE:
		return null
	var here: Vector2i = battle.cell_of(actor)
	var costs: Dictionary = battle.reachable_cells()
	var cells: Array[Vector2i] = _candidate_cells(battle)
	var prefer: int = _data().int_value(GRID, "AI_RANGED_PREFERRED_DISTANCE")
	var keep_away: bool = _keeps_distance(actor, plan)
	var threatened: bool = _is_threatened(battle, actor)
	var best: Vector2i = HexGrid.NO_CELL
	var best_score: Array = []
	for cell: Vector2i in cells:
		var cost: int = int(costs.get(cell, 0))
		# Off marked tiles first, then able to act, then not drawing a strike by walking away.
		var score: Array = [int(_is_marked(battle, actor, cell))]
		if _meets(battle, actor, cell, target, need):
			var safety: int = mini(_nearest_opponent(battle, actor, cell), prefer) if keep_away else 0
			score.append_array([0, int(threatened and cell != here), -safety, cost, cell.y, cell.x])
		else:
			score.append_array([1, int(threatened and cell != here), HexGrid.distance(cell, battle.cell_of(target)), cost, cell.y, cell.x])
		if best == HexGrid.NO_CELL or score < best_score:
			best = cell
			best_score = score
	if best != here and best != HexGrid.NO_CELL:
		var moved: ActionResult = battle.move(best)
		if bool(moved.details.get("turn_over", false)):
			return moved
	return null


static func _carry_out(battle: PartyBattle, plan: Dictionary) -> ActionResult:
	var target: BattleUnit = plan["target"] as BattleUnit
	var target_key: String = target.key if target != null else ""
	match str(plan["kind"]):
		"attack":
			return battle.attack(target_key)
		"technique":
			return battle.use_technique(str(plan["name"]), target_key)
		"skill":
			return battle.use_skill(str(plan["name"]), target_key)
		"guard":
			return battle.guard(target_key)
		"ability":
			return battle.use_ability(str(plan["name"]), target_key)
	return battle.defend()
