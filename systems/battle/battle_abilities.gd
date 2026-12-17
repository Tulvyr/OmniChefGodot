class_name BattleAbilities
extends RefCounted
## What classes, Exotics and ultimates let a fighter do in a [PartyBattle]. Who has an ability,
## its numbers and its text are in data/battle/abilities.json; this says what each one does.
##
## - Maneuvers (the Fighter's signature) and Presence intents come alongside the action: they
##   don't end the turn. One maneuver a turn, or each of them once during Hundred Techniques.
## - Finishers spend all Flow and are the action.
## - Ultimates are paid for with Surge, once a battle each, and count as an Exotic finisher.
##
## The screen and the AI use [method PartyBattle.use_ability] and the questions here. To add an
## ability: an entry in the data and a branch in [method _perform].

const TABLE: String = "battle/abilities"
const CORE: String = "battle/combat_core"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func rules(id: String) -> Dictionary:
	return _data().dict_value(TABLE, "ABILITIES").get(id, {}) as Dictionary


static func group_of(id: String) -> String:
	return str(rules(id).get("group", ""))


## The catalog entry an ultimate's name and text come from, or the ability's own entry.
static func _text_source(id: String) -> Dictionary:
	var entry: Dictionary = rules(id)
	return ClassPathCatalog.entry(str(entry["tier"]) + "s", id) if entry.has("tier") else entry


static func name_of(id: String) -> String:
	return str(_text_source(id).get("name", id))


## Its rules text with the numbers filled in.
static func describe(id: String) -> String:
	var numbers: Dictionary = {"radius": Presence.radius()}
	for key: Variant in rules(id):
		var value: Variant = rules(id)[key]
		numbers[key] = int(value as float) if value is float and is_equal_approx(value as float, roundf(value as float)) else value
	return str(_text_source(id).get("description", "")).format(numbers)


## Every ability a fighter has, in the data's order.
static func known_by(fighter: BattleUnit) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	if not fighter.is_character():
		return found
	var path: ClassPath = fighter.character().class_path
	var mine: Dictionary = {"class": path.class_id(), "subclass": path.subclass_id(), "exotic": path.exotic_id(),
		"path_ultimate": path.path_ultimate_id(fighter.level()), "class_ultimate": path.class_ultimate_id(fighter.level())}
	for id: String in _data().dict_value(TABLE, "ABILITIES"):
		var entry: Dictionary = rules(id)
		if entry.has("tier"):
			if str(mine[str(entry["tier"])]) == id:
				found.append(id)
			continue
		var needs: Dictionary = entry["needs"] as Dictionary
		if needs.keys().all(func(what: Variant) -> bool: return str(mine[what]) == str(needs[what])):
			found.append(id)
	return found


static func surge_cost(id: String) -> float:
	var tier: String = str(rules(id).get("tier", ""))
	return float(_data().dict_value(CORE, "ULTIMATE_COST")[tier]) if not tier.is_empty() else 0.0


## What it's aimed at: enemy, ally, cell or none. Presence is centered on the fighter itself, but
## a Field Marshal may project it from an ally.
static func target_kind(fighter: BattleUnit, id: String) -> String:
	var kind: String = str(rules(id).get("target", "none"))
	if kind == "self":
		return "ally" if fighter.is_character() and fighter.character().class_path.subclass_id() == "fighter.field_marshal" else "none"
	return kind


static func _used(fighter: BattleUnit, group: String) -> bool:
	return Array(fighter.used_this_turn).any(func(id: String) -> bool: return group_of(id) == group)


## Why the current fighter can't use an ability now, whatever the target, or "".
static func problem(battle: PartyBattle, id: String) -> String:
	var actor: BattleUnit = battle.current()
	if actor == null:
		return "The battle is over."
	if not known_by(actor).has(id):
		return "%s doesn't have that ability." % actor.display_name()
	var entry: Dictionary = rules(id)
	if bool(entry.get("body", false)) and actor.is_bound():
		return "Bound: struggle to break free first."
	match group_of(id):
		"maneuver":
			if actor.used_this_turn.has(id):
				return "Already used this turn."
			if _used(actor, "maneuver") and not actor.has_condition("hundred_techniques"):
				return "You've made your maneuver this turn."
			if str(entry.get("target", "")) == "cell" and actor.has_condition("root"):
				return "Rooted to the spot."
			if id == "fighter.switch_weapon" and _next_weapon(actor) == null:
				return "No other weapon in the bag."
		"presence":
			if _used(actor, "presence"):
				return "You've set your Presence this turn."
		"finisher":
			if actor.resource == null or actor.resource.count < 1:
				return "Needs at least 1 Flow."
		"ultimate":
			if int(actor.uses.get(id, 0)) >= _data().int_value(CORE, "ULTIMATE_USES"):
				return "Already used this battle."
			if actor.surge < surge_cost(id):
				return "Needs %.0f Surge (you have %.0f)." % [surge_cost(id), floorf(actor.surge)]
	var kind: String = target_kind(actor, id)
	if (kind == "enemy" or kind == "ally") and targets(battle, id).is_empty():
		return "Nobody in reach."
	if kind == "cell" and cells(battle, id).is_empty():
		return "No free tile in reach."
	return ""


## Everyone the current fighter can aim an ability at from here.
static func targets(battle: PartyBattle, id: String) -> Array[BattleUnit]:
	var actor: BattleUnit = battle.current()
	var entry: Dictionary = rules(id)
	if target_kind(actor, id) == "ally":
		return battle.allies(actor)
	var pool: Array[BattleUnit] = []
	if target_kind(actor, id) != "enemy":
		return pool
	if entry["range"] is String:
		pool = battle.weapon_targets(actor)
	else:
		for other: BattleUnit in battle.opponents(actor):
			if battle.can_see(actor, other) and battle.distance(actor, other) <= int(entry["range"]):
				pool.append(other)
	var immune: Array = entry.get("immune_ranks", []) as Array
	return pool.filter(func(other: BattleUnit) -> bool: return not immune.has(other.rank()))


## The tiles the current fighter can step to with an ability. Passing enemies is fine; steps
## through fighters or walls aren't.
static func cells(battle: PartyBattle, id: String) -> Array[Vector2i]:
	var actor: BattleUnit = battle.current()
	var result: Array[Vector2i] = []
	if target_kind(actor, id) != "cell":
		return result
	var steps: int = actor.resource.count if rules(id)["range"] is String else int(rules(id)["range"])
	var seen: Dictionary = {battle.cell_of(actor): true}
	var edge: Array[Vector2i] = [battle.cell_of(actor)]
	for _step: int in range(steps):
		var next_edge: Array[Vector2i] = []
		for cell: Vector2i in edge:
			for next: Vector2i in battle.map.grid.neighbors(cell):
				if not seen.has(next) and battle.map.is_passable(next) and not battle.map.is_occupied(next):
					seen[next] = true
					next_edge.append(next)
					result.append(next)
		edge = next_edge
	return result


## Use an ability as the current fighter. See [method PartyBattle.use_ability].
static func use(battle: PartyBattle, id: String, target_key: String, cell: Vector2i) -> ActionResult:
	var why: String = problem(battle, id)
	if not why.is_empty():
		return ActionResult.failure(why)
	var actor: BattleUnit = battle.current()
	var target: BattleUnit = null
	match target_kind(actor, id):
		"enemy", "ally":
			target = battle.fighter(target_key)
			if target == null or not targets(battle, id).has(target):
				return ActionResult.failure("%s can't use %s there." % [actor.display_name(), name_of(id)])
		"cell":
			if not cells(battle, id).has(cell):
				return ActionResult.failure("%s can't step there with %s." % [actor.display_name(), name_of(id)])
	var group: String = group_of(id)
	var power: int = 0
	actor.used_this_turn.append(id)
	if group == "finisher":
		power = actor.resource.spend_all()
		battle.gain_surge_for_finisher(actor)
	elif group == "ultimate":
		actor.surge -= surge_cost(id)
		actor.uses[id] = int(actor.uses.get(id, 0)) + 1
		battle.gain_surge_for_finisher(actor)
	var outcome: Dictionary = _perform(battle, actor, id, target, cell, power)
	if group == "finisher":
		actor.last_category = str(rules(id)["category"])
		battle.this_beat = actor.last_category
	else:
		note(battle, actor, str(rules(id).get("category", "")))
	var event: Dictionary = battle._record(group, actor, target, int(outcome.get("amount", 0)), bool(outcome.get("critical", false)),
		str(outcome["text"]), {"ability": id})
	if group == "finisher" or (group == "ultimate" and bool(rules(id)["ends_turn"])):
		return battle._finish(event)
	battle._clear_fallen()
	battle._check_outcome()
	return ActionResult.success(str(event["text"]), {"event": event})


## Do it. Returns {text, amount, critical}.
static func _perform(battle: PartyBattle, actor: BattleUnit, id: String, target: BattleUnit, cell: Vector2i, power: int) -> Dictionary:
	var entry: Dictionary = rules(id)
	var who: String = actor.display_name()
	var percent: float = float(entry.get("percent", 0.0))
	match id:
		"fighter.feint":
			target.add_condition("feinted", 1, 0.0, "end", actor.key)
			_waste_reaction(target)
			return {"text": "%s feints and %s falls for it: the next blow can't be avoided" % [who, target.display_name()]}
		"fighter.shove":
			return {"text": "%s shoves %s%s" % [who, target.display_name(), battle._push(target, battle.cell_of(actor), int(entry["tiles"]), actor)]}
		"fighter.brace":
			actor.add_condition("braced", 1, percent, "start")
			return {"text": "%s braces (%.0f%% less damage until their next turn)" % [who, percent]}
		"fighter.reposition":
			battle.step_to(actor, cell)
			return {"text": "%s slips to %s" % [who, battle.map.grid.label_of(cell)]}
		"fighter.switch_weapon":
			var next: ItemState = _next_weapon(actor)
			actor.character().equip(next.name)
			return {"text": "%s readies %s" % [who, next.name]}
		"martial.flow.burst":
			return _as_outcome(battle._strike(actor, target, {"multiplier": 1.0 + percent / 100.0 * power, "is_skill": true,
				"verb": "spends %d Flow in a burst" % power}))
		"martial.flow.counter_guard":
			actor.defending = true
			actor.add_condition("counter_guard", 1, percent * power, "start")
			return {"text": "%s spends %d Flow on a counter-guard: defending, and striking back at %.0f%%" % [who, power, percent * power]}
		"martial.flow.pursuit":
			return _pursue(battle, actor, cell, power)
		"martial.flow.broken_rhythm":
			_waste_reaction(target)
			var chance: float = minf(100.0, percent * power) * (float(entry["boss_factor"]) if target.rank() == "Boss" else 1.0)
			var tried: String = "%s spends %d Flow to break %s's rhythm" % [who, power, target.display_name()]
			if battle.rng.next_float() * 100.0 < chance:
				target.stunned = true
				return {"text": tried + ": they will lose their next turn (%.0f%% chance)" % chance, "amount": 1}
			return {"text": tried + ", but they recover (%.0f%% chance)" % chance}
		"fighter.weapon_savant.ultimate":
			return _masterstroke(battle, actor, target, id)
		"fighter.field_marshal.ultimate":
			for ally: BattleUnit in battle.allies(actor):
				# Calling it ends this turn at once, so that turn doesn't count.
				var turns: int = int(entry["turns"]) + (1 if ally == actor else 0)
				ally.add_condition("swift", turns, float(entry["speed"]))
				ally.add_condition("sure_footed", turns)
				ally.add_condition("inspired", turns, percent)
				ally.reactions_used = 0
			return {"text": "%s calls the %s: for %d turns their side moves farther, walks past enemies freely and deals %.0f%% more damage" % [
				who, name_of(id), int(entry["turns"]), percent]}
		"fighter.bulwark.ultimate":
			var healed: int = 0
			var names: PackedStringArray = PackedStringArray()
			for ally: BattleUnit in battle.allies(actor):
				if battle.distance(actor, ally) <= int(entry["radius"]):
					healed += ally.heal(ceili(ally.max_hp() * percent / 100.0))
					ally.add_condition("undying", int(entry["turns"]), 0.0, "start")
					names.append(ally.display_name())
			return {"text": "%s holds the %s: %s recover %d HP and can't fall" % [who, name_of(id), ", ".join(names), healed], "amount": healed}
		"fighter.magebreaker.ultimate":
			return _break_magic(battle, actor, target, id)
		"fighter.ultimate":
			actor.add_condition("hundred_techniques", int(entry["turns"]))
			return {"text": "%s unleashes %s: every maneuver once a turn, for %d turns" % [who, name_of(id), int(entry["turns"])]}
	# What's left is Presence.
	actor.resource.enter(str(entry["state"]))
	actor.resource.anchor = target.key if target != null and target != actor else ""
	return {"text": "%s projects %s%s" % [who, name_of(id), " through " + target.display_name() if target != null and target != actor else ""]}


static func _pursue(battle: PartyBattle, actor: BattleUnit, cell: Vector2i, flow: int) -> Dictionary:
	battle.step_to(actor, cell)
	var text: String = "%s spends %d Flow to rush to %s" % [actor.display_name(), flow, battle.map.grid.label_of(cell)]
	var weakest: BattleUnit = null
	for other: BattleUnit in battle.weapon_targets(actor):
		if weakest == null or other.hp() < weakest.hp():
			weakest = other
	if weakest == null:
		actor.defending = true
		return {"text": text + " and defends"}
	var strike: Dictionary = battle._strike(actor, weakest, {"is_skill": true})
	strike["text"] = "%s: %s" % [text, strike["text"]]
	return _as_outcome(strike)


## Three unavoidable strikes, each harder than the last.
static func _masterstroke(battle: PartyBattle, actor: BattleUnit, target: BattleUnit, id: String) -> Dictionary:
	var parts: PackedStringArray = PackedStringArray()
	var total: int = 0
	var critical: bool = false
	for multiplier: Variant in rules(id)["hits"]:
		if not target.is_active() or not actor.is_active():
			break
		var strike: Dictionary = battle._strike(actor, target, {"multiplier": float(multiplier), "is_skill": true, "dodgeable": false,
			"blockable": false, "area": true})
		parts.append(str(strike["text"]))
		total += int(strike["dealt"])
		critical = critical or bool(strike["critical"])
	return {"text": "%s! %s" % [name_of(id), "; then ".join(parts)], "amount": total, "critical": critical}


## End the target's magic and silence it, then strike.
static func _break_magic(battle: PartyBattle, actor: BattleUnit, target: BattleUnit, id: String) -> Dictionary:
	var entry: Dictionary = rules(id)
	var broke_something: bool = battle.end_magic(target)
	target.add_condition("silenced", int(entry["turns"]))
	var drained: int = mini(target.mana(), ceili(target.max_mana() * float(entry["percent"]) / 100.0))
	target.spend_mana(drained)
	var strike: Dictionary = battle._strike(actor, target, {"multiplier": float(entry["multiplier"]), "is_skill": true, "dodgeable": false,
		"blockable": false, "area": true})
	strike["text"] = "%s! %s%s; %s is silenced for %d turns and loses %d mana" % [name_of(id), strike["text"],
		"; their magic ends" if broke_something else "", target.display_name(), int(entry["turns"]), drained]
	return _as_outcome(strike)


static func _as_outcome(strike: Dictionary) -> Dictionary:
	return {"text": strike["text"], "amount": strike["dealt"], "critical": strike["critical"]}


static func _waste_reaction(target: BattleUnit) -> void:
	target.reactions_used = maxi(target.reactions_used, _data().int_value(CORE, "REACTIONS_PER_ROUND"))


## The next weapon in the bag this fighter could ready, or null. The one in hand goes to the back
## of the bag, so switching again and again goes through them all.
static func _next_weapon(fighter: BattleUnit) -> ItemState:
	for item: ItemState in fighter.character().inventory:
		if item.slot in ["onehand", "twohand"] and item.damage_max > 0 and fighter.character().requirement_problem(item).is_empty():
			return item
	return null


# ----- Flow: what the last action was -----


## The category of a plain battle action ("attack", "defend"...). For a Weapon Savant each weapon
## type is its own category.
static func category_of(fighter: BattleUnit, action: String) -> String:
	var category: String = str(_data().dict_value(TABLE, "FLOW_CATEGORIES").get(action, ""))
	if category == "attack" and fighter.is_character() and fighter.character().class_path.subclass_id() == "fighter.weapon_savant" \
			and fighter.weapon() != null:
		return "attack:" + fighter.weapon().weapon_type
	return category


static func _has_flow(fighter: BattleUnit) -> bool:
	return fighter.resource != null and fighter.resource.exotic_id == "martial.flow"


## A fighter did something of this category ("" doesn't count). Flow grows by 1 if it differs
## from the last, or drops by half if it's the same; and if an ally acted just before in another
## category, it grows by 1 for both. A defending action readies Counterforce.
static func note(battle: PartyBattle, actor: BattleUnit, category: String) -> void:
	if category.is_empty():
		return
	if _has_flow(actor):
		if category == actor.last_category:
			actor.resource.halve()
		else:
			actor.resource.gain()
	actor.last_category = category
	battle.this_beat = category
	if category == "defend" and _has_counterforce(actor):
		actor.resource.mark(actor.key)
	var partner: BattleUnit = battle.fighter(str(battle.last_beat.get("key", "")))
	if partner != null and partner != actor and partner.side == actor.side and partner.is_active() and str(battle.last_beat["category"]) != category:
		for each: BattleUnit in [actor, partner]:
			if _has_flow(each):
				each.resource.gain()
	battle.last_beat = {}


## A stun or a heavy hit breaks Flow.
static func break_flow(battle: PartyBattle, fighter: BattleUnit) -> void:
	if _has_flow(fighter) and fighter.resource.spend_all() > 0:
		battle._record("flow_broken", fighter, null, 0, false, "%s's Flow is broken" % fighter.display_name())


# ----- Counterforce -----


static func _has_counterforce(fighter: BattleUnit) -> bool:
	return fighter.resource != null and fighter.resource.exotic_id == "martial.counterforce"


static func counterforce(key: String) -> float:
	return float(_data().dict_value(TABLE, "COUNTERFORCE")[key])


static func _is_ready(battle: PartyBattle, fighter: BattleUnit) -> bool:
	return _has_counterforce(fighter) and fighter.resource.has_mark(fighter.key) and battle.can_react(fighter)


## Who turns a blow against [param defender] aside: itself, or an ally next to it. They need to be
## ready and to have their reaction. Null if nobody.
static func countering(battle: PartyBattle, defender: BattleUnit) -> BattleUnit:
	if _is_ready(battle, defender):
		return defender
	for ally: BattleUnit in battle.allies(defender):
		if ally != defender and _is_ready(battle, ally) and battle.distance(ally, defender) <= 1:
			return ally
	return null


## The redirect, after the blow landed: force goes back, the attacker is exposed, and a heavy blow
## throws them. [param force] is the blow before it was turned aside.
static func redirect(battle: PartyBattle, counter: BattleUnit, attacker: BattleUnit, force: float, dtype: String, heavy: bool) -> String:
	counter.resource.take_mark(counter.key)
	counter.reactions_used += 1
	battle.gain_surge_for_finisher(counter)
	var text: String = "; %s redirects it" % counter.display_name()
	if not attacker.is_active() or battle.distance(counter, attacker) > 1:
		return text
	var returned: int = int(battle._apply_damage(attacker, force * counterforce("returned"), dtype, counter)[0])
	text += ", returning %d to %s" % [returned, attacker.display_name()]
	if not attacker.is_alive():
		return text + "; %s falls" % attacker.display_name()
	if attacker.exposed_until < battle.round_number + 1 or attacker.exposed_percent < counterforce("exposed"):
		attacker.exposed_percent = counterforce("exposed")
		attacker.exposed_until = battle.round_number + 1
	if heavy and attacker.rank() != "Boss":
		text += battle._push(attacker, battle.cell_of(counter), int(counterforce("throw")), counter)
	return text
