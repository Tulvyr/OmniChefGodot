class_name UnitOrders
extends RefCounted
## Standing orders: a unit given one plays its own turns until the order is cleared. They work
## in both battles ([PartyBattle] with [BattleUnit]s, [ArmyBattle] with [ArmyFighter]s), so an
## auto-resolved battle could use them too.
##
## - Hold: stays where it is; attacks an enemy in reach, otherwise defends.
## - Guard area: guards the tile it stood on when ordered. It attacks enemies that come within
##   GUARD_RADIUS tiles of that spot (moving to reach them, but not leaving the area), and walks
##   back to the spot when no enemy is near.
## - Target: hunts one enemy each turn until that enemy is gone, then the order ends.
## - Kite (ranged units only): steps away from the nearest enemy to keep its distance, then shoots.
##   The rule is move-then-attack, so kiting means stepping back first and shooting second.
##
## Auto-battle is separate: [method set_side_auto] hands a whole side to the normal AI.

const GRID: String = "battle/battle_grid"
const HOLD: String = "hold"
const GUARD: String = "guard"
const TARGET: String = "target"
const KITE: String = "kite"
const KINDS: Array[String] = [HOLD, GUARD, TARGET, KITE]
const NAMES: Dictionary = {HOLD: "Hold", GUARD: "Guard area", TARGET: "Target", KITE: "Kite"}
const LETTERS: Dictionary = {HOLD: "H", GUARD: "G", TARGET: "T", KITE: "K"}


# ----- setting orders -----


## Give [param unit] (a BattleUnit or ArmyFighter in [param battle]) an order. "target" needs
## [param target_key], an enemy still fighting; "kite" needs a ranged unit; "guard" guards the
## unit's tile now. Returns a failure (and changes nothing) if the order doesn't fit.
static func give(battle: RefCounted, unit: RefCounted, kind: String, target_key: String = "") -> ActionResult:
	if battle == null or unit == null or not _active(unit):
		return ActionResult.failure("Only a unit still in the fight can take an order.")
	if not KINDS.has(kind):
		return ActionResult.failure("\"%s\" isn't an order; use %s." % [kind, ", ".join(KINDS)])
	var order: Dictionary = {"kind": kind}
	match kind:
		KITE:
			if _reach(unit) <= 1:
				return ActionResult.failure("%s fights in melee, so it can't kite; only ranged units can." % _name(unit))
		GUARD:
			order["anchor"] = _cell(battle, unit)
			order["radius"] = GameDataStore.shared().int_value(GRID, "GUARD_RADIUS")
		TARGET:
			var target: RefCounted = _fighter(battle, target_key)
			if target == null or not _active(target) or _side(target) == _side(unit):
				return ActionResult.failure("%s isn't an enemy still in the fight." % target_key)
			order["target"] = target_key
	unit.set("order", order)
	return ActionResult.success("%s: %s" % [_name(unit), describe(unit)], {"order": order})


## Clear [param unit]'s order: it's back to manual (or the AI, if its side is on auto).
static func clear(unit: RefCounted) -> void:
	unit.set("order", {})


static func order_of(unit: RefCounted) -> Dictionary:
	return unit.get("order") as Dictionary


static func has_order(unit: RefCounted) -> bool:
	return unit != null and not order_of(unit).is_empty()


## "Hold", "Guard area (radius 3)", "Target: Goblin Brute", "Kite", or "Manual".
static func describe(unit: RefCounted, battle: RefCounted = null) -> String:
	var order: Dictionary = order_of(unit)
	if order.is_empty():
		return "Manual"
	var kind: String = str(order["kind"])
	match kind:
		GUARD:
			return "%s (radius %d)" % [NAMES[kind], int(order.get("radius", 3))]
		TARGET:
			var target: RefCounted = _fighter(battle, str(order["target"])) if battle != null else null
			return "Target: %s" % (_name(target) if target != null else str(order["target"]))
	return str(NAMES.get(kind, kind))


static func letter(unit: RefCounted) -> String:
	var order: Dictionary = order_of(unit)
	return "" if order.is_empty() else str(LETTERS.get(str(order["kind"]), "?"))


## Hand every unit on [param side] to the AI (or take them back). Their orders are kept, and an
## order still decides the turn before the AI does.
static func set_side_auto(battle: RefCounted, side: String, on: bool) -> void:
	for unit: Variant in battle.get("units") as Array:
		if str((unit as RefCounted).get("side")) == side:
			(unit as RefCounted).set("controlled_by_ai", on)


static func side_auto(battle: RefCounted, side: String) -> bool:
	for unit: Variant in battle.get("units") as Array:
		if str((unit as RefCounted).get("side")) == side and not bool((unit as RefCounted).get("controlled_by_ai")):
			return false
	return true


# ----- playing a turn -----


## Play the current unit's turn by its order. Returns null if it has no order, or if a Target
## order just ended because the target is gone (the order is cleared; you or the AI decide).
static func take_turn(battle: RefCounted) -> ActionResult:
	var actor: RefCounted = battle.call("current") as RefCounted
	if actor == null or not has_order(actor):
		return null
	if actor is BattleUnit and (actor as BattleUnit).is_bound():
		return (battle as PartyBattle).struggle()
	# A hero on an order still drinks a potion when badly hurt, as the AI does.
	var pack_owner: BattleUnit = actor as BattleUnit if actor is BattleUnit else (actor as ArmyFighter).hero
	if pack_owner != null:
		var item: String = BattleAI._choose_item(pack_owner)
		if not item.is_empty():
			var used: ActionResult = battle.call("use_item", item) as ActionResult
			if used.ok:
				return used
	var order: Dictionary = order_of(actor)
	match str(order["kind"]):
		HOLD:
			var in_reach: Array = _targets_from(battle, actor, _cell(battle, actor))
			return _attack(battle, _weakest(in_reach)) if not in_reach.is_empty() else _defend(battle)
		GUARD:
			return _guard(battle, actor, order)
		TARGET:
			var target: RefCounted = _fighter(battle, str(order["target"]))
			if target == null or not _active(target):
				clear(actor)
				return null
			return _hunt(battle, actor, target)
		KITE:
			return _kite(battle, actor)
	return null


static func _guard(battle: RefCounted, actor: RefCounted, order: Dictionary) -> ActionResult:
	var fell: ActionResult = null
	var anchor: Vector2i = order["anchor"] as Vector2i
	var radius: int = int(order.get("radius", 3))
	var near: Array = []
	for foe: Variant in _foes(battle, actor):
		if HexGrid.distance(_cell(battle, foe as RefCounted), anchor) <= radius:
			near.append(foe)
	if not near.is_empty():
		var best_cell: Vector2i = HexGrid.NO_CELL
		var best_target: RefCounted = null
		var best_cost: int = 1 << 20
		var options: Dictionary = _options(battle, actor)
		for cell: Variant in options:
			if HexGrid.distance(cell as Vector2i, anchor) > radius:
				continue
			var hits: Array = []
			for foe: Variant in near:
				if _can_hit_from(battle, actor, foe as RefCounted, cell as Vector2i):
					hits.append(foe)
			if not hits.is_empty() and int(options[cell]) < best_cost:
				best_cost = int(options[cell])
				best_cell = cell as Vector2i
				best_target = _weakest(hits)
		if best_target != null:
			fell = _move(battle, best_cell)
			if fell != null:
				return fell
			return _attack(battle, best_target)
	if _cell(battle, actor) != anchor:
		fell = _move(battle, _closest_option(battle, actor, anchor))
		if fell != null:
			return fell
	var in_reach: Array = _targets_from(battle, actor, _cell(battle, actor))
	return _attack(battle, _weakest(in_reach)) if not in_reach.is_empty() else _defend(battle)


static func _hunt(battle: RefCounted, actor: RefCounted, target: RefCounted) -> ActionResult:
	var fell: ActionResult = null
	var options: Dictionary = _options(battle, actor)
	var best_cell: Vector2i = HexGrid.NO_CELL
	var best_score: float = -INF
	for cell: Variant in options:
		if not _can_hit_from(battle, actor, target, cell as Vector2i):
			continue
		# Ranged units hit from as far as they can; everyone prefers fewer enemies next to them.
		var score: float = -float(int(options[cell])) * 0.1 - _adjacent_foes(battle, actor, cell as Vector2i) * 2.0
		if _reach(actor) > 1:
			score += HexGrid.distance(cell as Vector2i, _cell(battle, target))
		if score > best_score:
			best_score = score
			best_cell = cell as Vector2i
	if best_cell != HexGrid.NO_CELL:
		fell = _move(battle, best_cell)
		if fell != null:
			return fell
		return _attack(battle, target)
	fell = _move(battle, _closest_option(battle, actor, _cell(battle, target)))
	if fell != null:
		return fell
	return _defend(battle) if _adjacent_foes(battle, actor, _cell(battle, actor)) > 0 else _wait(battle)


static func _kite(battle: RefCounted, actor: RefCounted) -> ActionResult:
	var fell: ActionResult = null
	var foes: Array = _foes(battle, actor)
	if foes.is_empty():
		return _wait(battle)
	var options: Dictionary = _options(battle, actor)
	var best_cell: Vector2i = HexGrid.NO_CELL
	var best_score: float = -INF
	for cell: Variant in options:
		var spot: Vector2i = cell as Vector2i
		if _targets_from(battle, actor, spot).is_empty():
			continue
		var score: float = _nearest_gap(battle, foes, spot) * 10.0 - float(int(options[cell]))
		if score > best_score:
			best_score = score
			best_cell = spot
	if best_cell != HexGrid.NO_CELL:
		fell = _move(battle, best_cell)
		if fell != null:
			return fell
		var hits: Array = _targets_from(battle, actor, _cell(battle, actor))
		var nearest: RefCounted = hits[0] as RefCounted
		for foe: Variant in hits:
			if HexGrid.distance(_cell(battle, foe as RefCounted), _cell(battle, actor)) < HexGrid.distance(_cell(battle, nearest), _cell(battle, actor)):
				nearest = foe as RefCounted
		return _attack(battle, nearest)
	# Nothing in reach from anywhere: keep away if they're close, close in if they're far.
	var here: Vector2i = _cell(battle, actor)
	var target_cell: Vector2i = here
	var gap: int = _nearest_gap(battle, foes, here)
	for cell: Variant in options:
		var new_gap: int = _nearest_gap(battle, foes, cell as Vector2i)
		if gap < _reach(actor) and new_gap > gap:
			gap = new_gap
			target_cell = cell as Vector2i
		elif gap > _reach(actor) and new_gap >= 2 and new_gap < gap:
			gap = new_gap
			target_cell = cell as Vector2i
	fell = _move(battle, target_cell)
	if fell != null:
		return fell
	return _wait(battle)


# ----- what the two battles have in common -----


static func _army(battle: RefCounted) -> bool:
	return battle is ArmyBattle


static func _active(unit: RefCounted) -> bool:
	return bool(unit.call("is_active"))


static func _name(unit: RefCounted) -> String:
	return str(unit.call("display_name"))


static func _side(unit: RefCounted) -> String:
	return str(unit.get("side"))


static func _key(unit: RefCounted) -> String:
	return str(unit.get("key"))


static func _fighter(battle: RefCounted, key: String) -> RefCounted:
	return battle.call("fighter", key) as RefCounted


static func _map(battle: RefCounted) -> HexMap:
	return battle.get("map") as HexMap


static func _cell(battle: RefCounted, unit: RefCounted) -> Vector2i:
	return _map(battle).cell_of(_key(unit))


## How far the unit attacks: 1 is melee.
static func _reach(unit: RefCounted) -> int:
	if unit is ArmyFighter:
		return (unit as ArmyFighter).reach()
	return HexReach.range_for((unit as BattleUnit).attack_kind())


static func _foes(battle: RefCounted, actor: RefCounted) -> Array:
	var result: Array = []
	for unit: Variant in battle.call("opponents", actor) as Array:
		if not (unit is BattleUnit) or (battle as PartyBattle).can_see(actor as BattleUnit, unit as BattleUnit):
			result.append(unit)
	return result


static func _can_hit_from(battle: RefCounted, actor: RefCounted, foe: RefCounted, cell: Vector2i) -> bool:
	var to: Vector2i = _cell(battle, foe)
	var gap: int = HexGrid.distance(cell, to)
	if gap > _reach(actor):
		return false
	return gap <= 1 or HexReach.has_line_of_sight(_map(battle), cell, to)


static func _targets_from(battle: RefCounted, actor: RefCounted, cell: Vector2i) -> Array:
	var result: Array = []
	for foe: Variant in _foes(battle, actor):
		if _can_hit_from(battle, actor, foe as RefCounted, cell):
			result.append(foe)
	return result


## Tiles the unit can stand on this turn (its own included) with their cost.
static func _options(battle: RefCounted, actor: RefCounted) -> Dictionary:
	var options: Dictionary = (battle.call("reachable_cells") as Dictionary).duplicate()
	options[_cell(battle, actor)] = 0
	return options


static func _closest_option(battle: RefCounted, actor: RefCounted, goal: Vector2i) -> Vector2i:
	var options: Dictionary = _options(battle, actor)
	var best: Vector2i = _cell(battle, actor)
	for cell: Variant in options:
		var spot: Vector2i = cell as Vector2i
		if HexGrid.distance(spot, goal) < HexGrid.distance(best, goal) or (HexGrid.distance(spot, goal) == HexGrid.distance(best, goal)
				and int(options[cell]) < int(options[best])):
			best = spot
	return best


static func _nearest_gap(battle: RefCounted, foes: Array, cell: Vector2i) -> int:
	var gap: int = 1 << 20
	for foe: Variant in foes:
		gap = mini(gap, HexGrid.distance(cell, _cell(battle, foe as RefCounted)))
	return gap


static func _adjacent_foes(battle: RefCounted, actor: RefCounted, cell: Vector2i) -> int:
	var count: int = 0
	for foe: Variant in _foes(battle, actor):
		if HexGrid.distance(cell, _cell(battle, foe as RefCounted)) == 1:
			count += 1
	return count


static func _weakest(pool: Array) -> RefCounted:
	if pool.is_empty():
		return null
	var best: RefCounted = pool[0] as RefCounted
	for unit: Variant in pool:
		if float((unit as RefCounted).call("hp_ratio")) < float(best.call("hp_ratio")):
			best = unit as RefCounted
	return best


## Walk there. Returns the move's result if an opportunity attack felled the unit, so its turn is
## over; else null.
static func _move(battle: RefCounted, cell: Vector2i) -> ActionResult:
	var actor: RefCounted = battle.call("current") as RefCounted
	if cell != HexGrid.NO_CELL and cell != _cell(battle, actor):
		var moved: ActionResult = battle.call("move", cell) as ActionResult
		if bool(moved.details.get("turn_over", false)):
			return moved
	return null


static func _attack(battle: RefCounted, target: RefCounted) -> ActionResult:
	var result: ActionResult = battle.call("attack", _key(target)) as ActionResult
	return result if result.ok else _defend(battle)


static func _defend(battle: RefCounted) -> ActionResult:
	return battle.call("defend") as ActionResult


static func _wait(battle: RefCounted) -> ActionResult:
	return battle.call("wait") as ActionResult
