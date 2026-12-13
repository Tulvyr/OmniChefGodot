class_name ArmyBattle
extends RefCounted
## A turn-based battle between two armies on the 26×26 army grid.
##
## Every regiment and every hero is one token on one hex. They act one at a time. Heroes go in
## initiative order (0.6 × Sense + 0.4 × Agility). Regiments have no stats of their own, so an
## army's regiments all act right after its first hero to act (its highest-initiative hero still
## standing), ordered among themselves by their type's number in troop_combat.json (cavalry
## first). An army with no hero left has its regiments act at the end of the round. Ties are
## settled by a seeded roll. The order is worked out each round, and again when a hero falls.
## On its turn a token may [method move] up to its speed, then takes one action: [method attack],
## [method rally] or [method use_skill] (heroes), [method defend] or [method wait]. Any action
## ends the turn. [method retreat] pulls the whole army out.
##
## A regiment hits with all its standing soldiers, so a battered regiment hits weaker; damage
## takes HP and kills a share of the soldiers. A regiment that loses half its soldiers to one
## attack may flee ([FleeCheck], using its army's Leadership). A regiment hit in melee hits back
## at RETALIATION_PERCENT. Heroes cut down several soldiers per hit (HERO_VS_TROOP_MULTIPLIER) and
## only part of a regiment can reach a hero (TROOP_VS_HERO_PERCENT). When a commander falls, the
## next hero takes command; with none left the army is leaderless.
##
## Outcomes are from side A's point of view. The same seed and choices give the same battle, so
## an auto-resolved battle (the AI on both sides) is the very same fight with no one watching.

const COMBAT: String = "army/troop_combat"
const BATTLE: String = "rpg/battle"
const SIDE_A: String = "attackers"
const SIDE_B: String = "defenders"
const OUTCOME_ONGOING: String = "ongoing"
const OUTCOME_VICTORY: String = "victory"
const OUTCOME_DEFEAT: String = "defeat"
const OUTCOME_RETREATED: String = "retreated"
const OUTCOME_STALEMATE: String = "stalemate"

## Sent for every log entry.
signal event_logged(event: Dictionary)
## A regiment ran from the field.
signal troop_fled(key: String)
## A hero fell; [param new_commander] is who took command ("" if no one could).
signal hero_fell(key: String, new_commander: String)

var map: HexMap
var rng: GameRng
var armies: Dictionary = {}
var units: Array[ArmyFighter] = []
var order: Array[ArmyFighter] = []
var round_number: int = 1
var turn_index: int = 0
## Keys of the tokens that have had their turn this round.
var _acted: Dictionary = {}
## A hero fell this turn, so the order is worked out again when the turn ends.
var _reorder: bool = false
var turn: HexTurn
var outcome: String = OUTCOME_ONGOING
var events: Array[Dictionary] = []
var award_experience: bool = true
## Filled when the battle ends; see [method result].
var results: Dictionary = {}


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _num(key: String) -> float:
	return _data().float_value(COMBAT, key)


## Start a battle. [param cells_a] and [param cells_b] give each army's tiles: its heroes first,
## then its regiments, in order. Options: "ai_a" and "ai_b" (the AI plays that side; side B
## defaults to the AI), "award_experience" (default true). Returns null and fills [param errors]
## if the setup is wrong.
static func create(map_: HexMap, army_a: ArmyState, cells_a: Array, army_b: ArmyState, cells_b: Array, rng_: GameRng,
		options: Dictionary = {}, errors: Array[String] = []) -> ArmyBattle:
	if army_a == null or army_b == null or army_a == army_b:
		errors.append("A battle needs two different armies.")
		return null
	var battle: ArmyBattle = ArmyBattle.new()
	battle.map = map_
	battle.rng = rng_
	battle.award_experience = bool(options.get("award_experience", true))
	battle.armies = {SIDE_A: army_a, SIDE_B: army_b}
	var used: Dictionary = {}
	for side: String in [SIDE_A, SIDE_B]:
		var army: ArmyState = battle.armies[side] as ArmyState
		var cells: Array = cells_a if side == SIDE_A else cells_b
		var ai: bool = bool(options.get("ai_a", false)) if side == SIDE_A else bool(options.get("ai_b", true))
		if army.heroes.size() + army.troops.size() == 0:
			errors.append("%s has no one to fight." % army.name)
			return null
		if cells.size() != army.heroes.size() + army.troops.size():
			errors.append("%s needs %d tiles (heroes, then troops); %d given." % [army.name,
				army.heroes.size() + army.troops.size(), cells.size()])
			return null
		var index: int = 0
		for hero: CharacterState in army.heroes:
			var hero_key: String = _unique(used, hero.character_id if not hero.character_id.is_empty() else hero.name.to_lower())
			if not battle._place(ArmyFighter.for_hero(hero_key, hero, army, side, ai), cells[index] as Vector2i, errors):
				return null
			index += 1
		for troop: TroopState in army.troops:
			var troop_key: String = _unique(used, troop.troop_id)
			if not battle._place(ArmyFighter.for_troop(troop_key, troop, army, side, ai), cells[index] as Vector2i, errors):
				return null
			index += 1
	for each: ArmyFighter in battle.units:
		each.initiative = BattleRules.initiative(each.hero) if each.is_hero() else TroopCatalog.initiative(each.troop.troop_id)
		each.tiebreak = rng_.next_float()
	battle.order = battle.build_order()
	battle._record("battle", null, null, 0, "%s (Leadership %d) against %s (Leadership %d)" % [army_a.name,
		battle.leadership(SIDE_A), army_b.name, battle.leadership(SIDE_B)])
	battle._check_outcome()
	if not battle.is_over():
		battle._begin_turn()
	return battle


static func _unique(used: Dictionary, base: String) -> String:
	used[base] = int(used.get(base, 0)) + 1
	return base if int(used[base]) == 1 else "%s_%d" % [base, int(used[base])]


func _place(fighter: ArmyFighter, cell: Vector2i, errors: Array[String]) -> bool:
	if not fighter.is_alive():
		errors.append("%s is down and can't fight." % fighter.display_name())
		return false
	var placed: ActionResult = map.place(fighter.key, fighter.side, cell)
	if not placed.ok:
		errors.append(placed.message)
		return false
	units.append(fighter)
	return true


# ----- questions -----


func is_over() -> bool:
	return outcome != OUTCOME_ONGOING


func current() -> ArmyFighter:
	return null if is_over() else order[turn_index]


func fighter(key: String) -> ArmyFighter:
	for each: ArmyFighter in units:
		if each.key == key:
			return each
	return null


func army_of(side: String) -> ArmyState:
	return armies[side] as ArmyState


static func other_side(side: String) -> String:
	return SIDE_B if side == SIDE_A else SIDE_A


func opponents(of: ArmyFighter) -> Array[ArmyFighter]:
	var result: Array[ArmyFighter] = []
	for each: ArmyFighter in units:
		if each.side != of.side and each.is_active():
			result.append(each)
	return result


## Active tokens on [param of]'s side, itself included.
func allies(of: ArmyFighter) -> Array[ArmyFighter]:
	var result: Array[ArmyFighter] = []
	for each: ArmyFighter in units:
		if each.side == of.side and each.is_active():
			result.append(each)
	return result


func cell_of(of: ArmyFighter) -> Vector2i:
	return map.cell_of(of.key)


func distance(a: ArmyFighter, b: ArmyFighter) -> int:
	return HexGrid.distance(cell_of(a), cell_of(b))


## The side's Leadership: its army's highest standing hero; 0 when leaderless.
func leadership(side: String) -> int:
	return army_of(side).leadership()


## Why [param actor] standing on [param from] (default: where it is) can't hit [param target],
## or "". Melee reaches the next tile; ranged reaches its reach with line of sight.
func reach_problem(actor: ArmyFighter, target: ArmyFighter, from: Vector2i = HexGrid.NO_CELL) -> String:
	var origin: Vector2i = cell_of(actor) if from == HexGrid.NO_CELL else from
	var gap: int = HexGrid.distance(origin, cell_of(target))
	var reach: int = actor.reach()
	if gap > reach:
		if reach <= 1:
			return "%s is too far for %s: melee only reaches the next tile." % [target.display_name(), actor.display_name()]
		return "%s is %d tiles away; %s reaches %d." % [target.display_name(), gap, actor.display_name(), reach]
	if gap > 1 and not HexReach.has_line_of_sight(map, origin, cell_of(target)):
		return "%s can't see %s: something blocks the way." % [actor.display_name(), target.display_name()]
	return ""


## Opponents [param actor] can hit from where it stands.
func targets(actor: ArmyFighter) -> Array[ArmyFighter]:
	var result: Array[ArmyFighter] = []
	for other: ArmyFighter in opponents(actor):
		if reach_problem(actor, other).is_empty():
			result.append(other)
	return result


func reachable_cells() -> Dictionary:
	return {} if is_over() or turn == null else turn.reachable(map)


## Tiles the current token has already walked this turn (in movement points).
func moved_this_turn() -> int:
	return 0 if turn == null else turn.speed - turn.movement_left


func ability_ready(of: ArmyFighter, ability: String) -> bool:
	return int(of.cooldowns.get(ability, 0)) <= round_number


## Friendly regiments [param actor] (a hero) can rally from where it stands: within RALLY range
## and below the strength they started the battle with.
func rally_targets(actor: ArmyFighter) -> Array[ArmyFighter]:
	var result: Array[ArmyFighter] = []
	if not actor.is_hero():
		return result
	var reach: int = int(_data().dict_value(COMBAT, "RALLY").get("range", 3))
	for ally: ArmyFighter in allies(actor):
		if not ally.is_hero() and ally.hp() < ally.start_hp and distance(actor, ally) <= reach:
			result.append(ally)
	return result


## Combat skills of a hero: skill name -> move.
func skill_moves(of: ArmyFighter) -> Dictionary:
	var moves: Dictionary = {}
	if of.is_hero():
		for skill: SkillState in of.hero.skills():
			var move: String = Techniques.skill_move(skill)
			if not move.is_empty():
				moves[skill.name] = move
	return moves


## How strong a side still is: its tokens' HP as a share of what they started with (0-1).
func strength(side: String) -> float:
	var now: float = 0.0
	var start: float = 0.0
	for each: ArmyFighter in units:
		if each.side != side:
			continue
		start += each.start_hp
		if each.is_active():
			now += each.hp()
	return now / start if start > 0.0 else 0.0


# ----- actions (all act as the current token) -----


func _actor_problem() -> String:
	return "The battle is over (%s)." % outcome if is_over() else ""


func move(cell: Vector2i) -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: ArmyFighter = current()
	var from: String = map.grid.label_of(cell_of(actor))
	var moved: ActionResult = turn.move_to(map, cell)
	if not moved.ok:
		return moved
	var event: Dictionary = _record("move", actor, null, 0, "%s moves from %s to %s" % [actor.display_name(), from,
		map.grid.label_of(cell)], moved.details)
	return ActionResult.success(str(event["text"]), {"event": event})


func attack(target_key: String) -> ActionResult:
	var problem: String = _actor_problem()
	var actor: ArmyFighter = current()
	var defender: ArmyFighter = null
	if problem.is_empty():
		defender = _opponent_problem_target(actor, target_key)
		problem = _target_problem(actor, defender, target_key)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var hit: Dictionary = _hero_strike(actor, defender) if actor.is_hero() else _troop_strike(actor, defender)
	return _finish(_record("attack", actor, defender, int(hit["amount"]), str(hit["text"]), hit))


## A hero lifts a friendly regiment within RALLY range: it gets back HEAL_PERCENT of its full HP
## (never more than it had when the battle began). Then Rally waits COOLDOWN rounds.
func rally(target_key: String) -> ActionResult:
	var problem: String = _actor_problem()
	var actor: ArmyFighter = current()
	var ally: ArmyFighter = fighter(target_key) if problem.is_empty() else null
	var spec: Dictionary = _data().dict_value(COMBAT, "RALLY")
	if problem.is_empty():
		if not actor.is_hero():
			problem = "Only heroes can rally troops."
		elif not ability_ready(actor, "rally"):
			problem = "%s can't rally again until round %d." % [actor.display_name(), int(actor.cooldowns["rally"])]
		elif ally == null or ally.side != actor.side or not ally.is_active() or ally.is_hero():
			problem = "%s isn't a friendly regiment on the field." % target_key
		elif distance(actor, ally) > int(spec.get("range", 3)):
			problem = "%s is too far to rally; it reaches %d tiles." % [ally.display_name(), int(spec.get("range", 3))]
		elif ally.hp() >= ally.start_hp:
			problem = "%s is as strong as when the battle began." % ally.display_name()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var before: int = ally.soldiers()
	var gained: int = ally.troop.restore(ceili(ally.max_hp() * float(spec.get("heal_percent", 15)) / 100.0), ally.start_hp)
	actor.cooldowns["rally"] = round_number + int(spec.get("cooldown", 3))
	var text: String = "%s rallies %s: %d soldiers get back up (%d now)" % [actor.display_name(), ally.display_name(),
		ally.soldiers() - before, ally.soldiers()]
	return _finish(_record("rally", actor, ally, gained, text))


## A hero uses a combat skill: striking moves hit an opponent in reach (Flurry hits twice);
## Second Wind heals the hero; Steadfast braces like Defend.
func use_skill(skill_name: String, target_key: String = "") -> ActionResult:
	var problem: String = _actor_problem()
	var actor: ArmyFighter = current()
	var skill: SkillState = null
	if problem.is_empty():
		if not actor.is_hero():
			problem = "Only heroes have skills."
		else:
			for each: SkillState in actor.hero.skills():
				if each.name.to_lower() == skill_name.strip_edges().to_lower() and not Techniques.skill_move(each).is_empty():
					skill = each
			if skill == null:
				problem = "%s has no combat skill \"%s\"." % [actor.display_name(), skill_name]
	var ability: String = "skill:" + skill.name if skill != null else ""
	if problem.is_empty() and not ability_ready(actor, ability):
		problem = "%s isn't ready until round %d." % [skill.name, int(actor.cooldowns[ability])]
	var move_name: String = Techniques.skill_move(skill) if skill != null else ""
	var stats: Dictionary = Techniques.skill_move_stats(move_name, maxi(1, skill.rank)) if skill != null else {}
	var defender: ArmyFighter = null
	if problem.is_empty() and bool(stats["damaging"]):
		defender = _opponent_problem_target(actor, target_key)
		problem = _target_problem(actor, defender, target_key)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	actor.cooldowns[ability] = round_number + maxi(1, int(stats["cooldown"]) - int(actor.hero.combat_bonus("skill_cooldown")))
	var amount: int = 0
	var text: String = ""
	if bool(stats["damaging"]):
		var texts: PackedStringArray = PackedStringArray()
		var hits: int = int(stats.get("hits", 1)) if move_name == "flurry" else 1
		for _i: int in range(hits):
			if not defender.is_active():
				break
			var hit: Dictionary = _hero_strike(actor, defender, float(stats.get("multiplier", 1.0)),
				{"is_skill": true, "damage_stat": skill.damage_stat, "crit_bonus": float(stats.get("crit_bonus", 0.0)),
				"verb": "uses " + skill.name})
			texts.append(str(hit["text"]))
			amount += int(hit["amount"])
		text = "; then ".join(texts)
	elif move_name == "second_wind":
		amount = actor.hero.heal(ceili(actor.max_hp() * float(stats.get("heal", 0.0)) / 100.0))
		text = "%s uses %s and recovers %d HP" % [actor.display_name(), skill.name, amount]
	else:
		actor.defending = true
		text = "%s uses %s and braces" % [actor.display_name(), skill.name]
	return _finish(_record("skill", actor, defender, amount, text, {"skill": skill.name, "move": move_name}))


## A hero uses a potion or other consumable from their pack on themselves (no [param target_key])
## or on an allied hero on the next tile. Items work on heroes only: a potion can't bring a
## regiment's soldiers back (Rally does that). Ends the turn.
func use_item(consumable_id: String, target_key: String = "") -> ActionResult:
	var problem: String = _actor_problem()
	var actor: ArmyFighter = current()
	var chosen: ArmyFighter = null
	if problem.is_empty():
		chosen = actor if target_key.is_empty() else fighter(target_key)
		if not actor.is_hero():
			problem = "%s is a regiment; only heroes carry items." % actor.display_name()
		elif not Consumables.exists(consumable_id):
			problem = "There's no consumable called \"%s\"." % consumable_id
		elif int(actor.hero.consumables().get(consumable_id, 0)) < 1:
			problem = "%s has no %s." % [actor.display_name(), Consumables.name_of(consumable_id)]
		elif chosen == null or chosen.side != actor.side or not chosen.is_active():
			problem = "%s isn't an ally in the fight." % target_key
		elif not chosen.is_hero():
			problem = "Items only work on heroes; %s is a regiment (Rally brings soldiers back)." % chosen.display_name()
		elif distance(actor, chosen) > _data().int_value("battle/battle_grid", "SUPPORT_RANGE"):
			problem = "%s is too far: items reach only the next tile." % chosen.display_name()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	actor.character().remove_consumable(consumable_id)
	var effect: ActionResult = Consumables.apply(consumable_id, chosen.hero.unit)
	var healed: int = int(effect.details["healed"])
	var restored: int = int(effect.details["mana_restored"])
	var bonus: float = actor.hero.combat_bonus("consumable_bonus")
	if bonus != 0.0 and healed > 0:
		healed += chosen.hero.heal(ceili(healed * bonus / 100.0))
	if bonus != 0.0 and restored > 0:
		restored += chosen.hero.restore_mana(ceili(restored * bonus / 100.0))
	var cured: PackedStringArray = PackedStringArray()
	for kind: String in effect.details["cures"] as PackedStringArray:
		if chosen.hero.afflictions.has(kind):
			chosen.hero.afflictions.erase(kind)
			cured.append(kind)
	var parts: PackedStringArray = PackedStringArray()
	if healed > 0:
		parts.append("restores %d HP" % healed)
	if restored > 0:
		parts.append("restores %d mana" % restored)
	if not cured.is_empty():
		parts.append("cures " + ", ".join(cured))
	var who: String = "" if chosen == actor else " on " + chosen.display_name()
	var text: String = "%s uses a %s%s: %s" % [actor.display_name(), Consumables.name_of(consumable_id), who,
		", ".join(parts) if not parts.is_empty() else "no effect"]
	return _finish(_record("use_item", actor, chosen, healed, text, {"item": consumable_id, "mana": restored, "cured": cured}))


func defend() -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: ArmyFighter = current()
	actor.defending = true
	return _finish(_record("defend", actor, null, 0, "%s holds its ground (takes less damage until its next turn)" % actor.display_name()))


func wait() -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: ArmyFighter = current()
	var text: String = "%s waits" % actor.display_name()
	if moved_this_turn() > 0:
		text = "%s advances to %s" % [actor.display_name(), map.grid.label_of(cell_of(actor))]
	return _finish(_record("wait", actor, null, 0, text))


## The current token's whole army leaves the field. Every regiment still fighting loses
## retreat_casualty_percent (warfare.json) of its soldiers on the way out.
func retreat() -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: ArmyFighter = current()
	var percent: float = _data().float_value("army/warfare", "retreat_casualty_percent")
	var lost: int = 0
	for each: ArmyFighter in allies(actor):
		if each.is_hero():
			continue
		var before: int = each.soldiers()
		each.troop.take_damage(ceili(before * percent / 100.0) * each.troop.hp_per_soldier())
		lost += before - each.soldiers()
	var army: ArmyState = actor.army
	var text: String = "%s retreats from the field, losing %d soldiers on the way" % [army.name, lost]
	var event: Dictionary = _record("retreat", actor, null, lost, text)
	outcome = OUTCOME_RETREATED if actor.side == SIDE_A else OUTCOME_VICTORY
	_finish_battle()
	return ActionResult.success(text, {"event": event})


# ----- hits -----


func _opponent_problem_target(actor: ArmyFighter, target_key: String) -> ArmyFighter:
	var target: ArmyFighter = fighter(target_key)
	if target == null or target.side == actor.side or not target.is_active():
		return null
	return target


func _target_problem(actor: ArmyFighter, defender: ArmyFighter, target_key: String) -> String:
	if defender == null:
		var named: ArmyFighter = fighter(target_key)
		if named != null and named.side == actor.side:
			return "%s can't attack an ally." % actor.display_name()
		return "%s isn't an enemy on the field." % target_key
	return reach_problem(actor, defender)


## A regiment's strike: its standing soldiers × damage per soldier, plus its army's buffs, a
## role bonus (spears on horses), a charge, then the variation roll. A ranged regiment shooting
## with an enemy next to it, and a regiment hitting back, hit weaker.
func _troop_power(actor: ArmyFighter, defender: ArmyFighter, retaliating: bool) -> float:
	var power: float = actor.troop.soldiers() * float(actor.troop.stats()["damage_per_soldier"])
	var bonus: float = actor.army.damage_bonus(actor.troop)
	if not defender.is_hero():
		bonus += TroopCatalog.bonus_against(actor.troop.troop_id, defender.combat_type())
	if not retaliating and _is_charging(actor):
		bonus += _num("CHARGE_BONUS_PERCENT")
	power *= 1.0 + bonus / 100.0
	if actor.is_ranged() and map.next_to_enemy(cell_of(actor), actor.side):
		power *= _num("RANGED_IN_MELEE_PERCENT") / 100.0
	if retaliating:
		power *= _num("RETALIATION_PERCENT") / 100.0
	var spread: float = _num("DAMAGE_VARIATION_PERCENT")
	return power * (1.0 + rng.roll_float(-spread, spread) / 100.0)


func _is_charging(actor: ArmyFighter) -> bool:
	return actor == current() and (_data().array_value(COMBAT, "CHARGE_TYPES")).has(actor.combat_type()) \
		and moved_this_turn() >= _data().int_value(COMBAT, "CHARGE_MIN_TILES")


func _troop_strike(actor: ArmyFighter, defender: ArmyFighter, retaliating: bool = false) -> Dictionary:
	var power: float = _troop_power(actor, defender, retaliating)
	if defender.is_hero():
		power *= _num("TROOP_VS_HERO_PERCENT") / 100.0
	var verb: String = "hits back at" if retaliating else ("shoots" if actor.is_ranged() and distance(actor, defender) > 1 else "attacks")
	if _is_charging(actor) and not retaliating:
		verb = "charges"
	var hit: Dictionary = _deal(actor, defender, power, "%s %s %s" % [actor.display_name(), verb, defender.display_name()])
	if not retaliating:
		hit["text"] = str(hit["text"]) + _retaliate(actor, defender)
	return hit


## A hero's weapon strike: a hero target may dodge; a crit hits harder; on a regiment it cuts
## down several soldiers (HERO_VS_TROOP_MULTIPLIER).
func _hero_strike(actor: ArmyFighter, defender: ArmyFighter, multiplier: float = 1.0, options: Dictionary = {}) -> Dictionary:
	var verb: String = str(options.get("verb", "strikes"))
	if defender.is_hero():
		var dodge: float = BattleRules.dodge_chance(defender.hero, actor.hero)
		if rng.next_float() * 100.0 < dodge:
			return {"amount": 0, "killed": 0, "text": "%s %s %s, but %s dodges (%.0f%% chance)" % [actor.display_name(), verb,
				defender.display_name(), defender.display_name(), dodge]}
	var rolled: Array = actor.hero.roll_strike(rng, "", bool(options.get("is_skill", false)), str(options.get("damage_stat", "")))
	var amount: float = float(rolled[0]) * multiplier
	var critical: bool = rng.next_float() * 100.0 < BattleRules.crit_chance(actor.hero, float(options.get("crit_bonus", 0.0)))
	if critical:
		amount *= BattleRules.crit_multiplier(actor.hero)
	if not defender.is_hero():
		amount *= _num("HERO_VS_TROOP_MULTIPLIER")
	var hit: Dictionary = _deal(actor, defender, amount, "%s %s %s%s" % [actor.display_name(), verb,
		defender.display_name(), " (critical)" if critical else ""], str(rolled[1]))
	hit["critical"] = critical
	hit["text"] = str(hit["text"]) + _retaliate(actor, defender)
	return hit


## Put [param power] on [param defender]: a regiment's armour and holding its ground reduce it,
## a hero takes it through their own armour. Then the fallen leave and a battered regiment may
## flee. Returns {amount (HP lost), killed (soldiers), text}.
func _deal(_actor: ArmyFighter, defender: ArmyFighter, power: float, lead: String, damage_type: String = "physical") -> Dictionary:
	var text: String = lead
	var amount: int
	var killed: int = 0
	if defender.is_hero():
		var taken: float = power * (_data().float_value(BATTLE, "DEFEND_DAMAGE_MULTIPLIER") if defender.defending else 1.0)
		amount = defender.hero.receive_damage(taken, damage_type)
		text += " for %d" % amount
		if not defender.is_alive():
			text += _hero_down(defender)
	else:
		var armour: float = float(defender.troop.stats()["armour_percent"])
		var taken: float = power * (1.0 - armour / 100.0)
		if defender.defending:
			taken *= _num("DEFEND_DAMAGE_PERCENT") / 100.0
		var before: int = defender.troop.soldiers()
		amount = defender.troop.take_damage(roundi(taken))
		killed = before - defender.troop.soldiers()
		text += ": %d soldiers fall (%d left)" % [killed, defender.troop.soldiers()]
		if defender.troop.is_destroyed():
			text += "; %s is wiped out" % defender.display_name()
			defender.last_cell = map.cell_of(defender.key)
			map.remove(defender.key)
		else:
			text += _flee_check(defender, killed, before)
	return {"amount": amount, "killed": killed, "text": text}


## A regiment hit in melee that is still standing hits back.
func _retaliate(actor: ArmyFighter, defender: ArmyFighter) -> String:
	if defender.is_hero() or not defender.is_active() or not actor.is_active() or distance(actor, defender) > 1:
		return ""
	var hit: Dictionary = _troop_strike(defender, actor, true)
	return "; " + str(hit["text"])


func _flee_check(troop_fighter: ArmyFighter, killed: int, before: int) -> String:
	if not FleeCheck.is_heavy_loss(killed, before):
		return ""
	var chance: float = FleeCheck.chance(leadership(troop_fighter.side))
	if FleeCheck.roll(killed, before, leadership(troop_fighter.side), rng):
		troop_fighter.fled = true
		troop_fighter.last_cell = map.cell_of(troop_fighter.key)
		map.remove(troop_fighter.key)
		troop_fled.emit(troop_fighter.key)
		return "; %s breaks and flees the field (%.0f%% chance)" % [troop_fighter.display_name(), chance * 100.0]
	return "; %s holds firm (%.0f%% chance to flee)" % [troop_fighter.display_name(), chance * 100.0]


## The round's turn order: heroes by initiative, each army's regiments straight after its first
## hero still standing (or at the end if it has none), by type number. Everyone is listed, those
## out of the fight too (they're skipped).
func build_order() -> Array[ArmyFighter]:
	var by_initiative: Callable = func(a: ArmyFighter, b: ArmyFighter) -> bool:
		return a.initiative > b.initiative or (a.initiative == b.initiative and a.tiebreak > b.tiebreak)
	var heroes: Array[ArmyFighter] = []
	var regiments: Dictionary = {SIDE_A: [] as Array[ArmyFighter], SIDE_B: [] as Array[ArmyFighter]}
	for each: ArmyFighter in units:
		if each.is_hero():
			heroes.append(each)
		else:
			(regiments[each.side] as Array[ArmyFighter]).append(each)
	heroes.sort_custom(by_initiative)
	var result: Array[ArmyFighter] = []
	var placed: Dictionary = {}
	for side: String in [SIDE_A, SIDE_B]:
		(regiments[side] as Array[ArmyFighter]).sort_custom(by_initiative)
	for hero_fighter: ArmyFighter in heroes:
		result.append(hero_fighter)
		if hero_fighter.is_active() and not placed.has(hero_fighter.side):
			placed[hero_fighter.side] = true
			result.append_array(regiments[hero_fighter.side] as Array[ArmyFighter])
	for side: String in [SIDE_A, SIDE_B]:
		if not placed.has(side):
			result.append_array(regiments[side] as Array[ArmyFighter])
	return result


## Who acts next: the rest of this round, then the next round as things stand.
func upcoming() -> Array[ArmyFighter]:
	var result: Array[ArmyFighter] = []
	if is_over():
		return result
	result.append(current())
	for step: int in range(turn_index + 1, order.size()):
		if order[step].is_active() and not _acted.has(order[step].key):
			result.append(order[step])
	for each: ArmyFighter in build_order():
		if each.is_active():
			result.append(each)
	return result


## After a hero falls: work the order out again, keeping whoever hasn't acted yet this round
## (anyone the new order puts behind the current turn moves to just after it).
func _rebuild_order() -> void:
	var now: ArmyFighter = order[turn_index]
	order = build_order()
	var waiting: Array[ArmyFighter] = []
	var index: int = order.find(now)
	for step: int in range(index):
		if order[step].is_active() and not _acted.has(order[step].key):
			waiting.append(order[step])
	for each: ArmyFighter in waiting:
		order.erase(each)
	turn_index = order.find(now)
	for offset: int in range(waiting.size()):
		order.insert(turn_index + 1 + offset, waiting[offset])


func _hero_down(fallen: ArmyFighter) -> String:
	_reorder = true
	fallen.last_cell = map.cell_of(fallen.key)
	map.remove(fallen.key)
	var was_commander: bool = fallen.army.commander_id == fallen.character().character_id
	var text: String = "; %s falls" % fallen.display_name()
	var successor: String = fallen.army.succeed_commander()
	if was_commander:
		if successor.is_empty():
			text += "; %s has no one left to lead it (Leadership 0)" % fallen.army.name
		else:
			text += "; %s takes command (Leadership %d)" % [fallen.army.hero_by_id(successor).name, fallen.army.leadership()]
	hero_fell.emit(fallen.key, successor)
	return text


# ----- turns and rounds -----


func _record(action: String, actor: ArmyFighter, target: ArmyFighter, amount: int, text: String, details: Dictionary = {}) -> Dictionary:
	var event: Dictionary = {
		"round": round_number, "actor": actor.key if actor != null else "", "action": action,
		"target": target.key if target != null else "", "amount": amount, "text": text, "details": details,
	}
	events.append(event)
	event_logged.emit(event)
	return event


func _finish(event: Dictionary) -> ActionResult:
	_end_turn()
	return ActionResult.success(str(event["text"]), {"event": event})


func _end_turn() -> void:
	if turn != null:
		turn.end_turn()
	_check_outcome()
	if is_over():
		return
	if _reorder:
		_reorder = false
		_rebuild_order()
	_advance_index()
	if not is_over():
		_begin_turn()


func _advance_index() -> void:
	for _step: int in range(order.size() + 1):
		turn_index += 1
		if turn_index >= order.size():
			turn_index = 0
			_end_round()
			if is_over():
				return
			_acted.clear()
			order = build_order()
		if order[turn_index].is_active() and not _acted.has(order[turn_index].key):
			return
	_check_outcome()


func _begin_turn() -> void:
	var actor: ArmyFighter = order[turn_index]
	if not actor.is_active():
		_advance_index()
		if is_over():
			return
		actor = order[turn_index]
	actor.defending = false
	_acted[actor.key] = true
	turn = HexTurn.begin(actor.key, actor.speed())
	_record("turn", actor, null, 0, "%s's turn" % actor.display_name())


func _end_round() -> void:
	_record("round", null, null, 0, "Round %d ends" % round_number)
	round_number += 1
	if round_number > _data().int_value(COMBAT, "MAX_ROUNDS"):
		outcome = OUTCOME_STALEMATE
		_finish_battle()


func _check_outcome() -> void:
	if is_over():
		return
	var a_active: bool = false
	var b_active: bool = false
	for each: ArmyFighter in units:
		if each.is_active():
			if each.side == SIDE_A:
				a_active = true
			else:
				b_active = true
	if a_active and b_active:
		return
	outcome = OUTCOME_VICTORY if a_active else OUTCOME_DEFEAT
	_finish_battle()


# ----- the end -----


## Settle the battle into the armies: of each regiment's losses WOUNDED_SHARE_PERCENT are
## wounded and the rest dead; the winners' standing heroes share XP; destroyed regiments and
## fallen heroes leave their armies; an army with no hero left is leaderless.
func _finish_battle() -> void:
	turn = null
	var winner: String = ""
	if outcome == OUTCOME_VICTORY:
		winner = SIDE_A
	elif outcome == OUTCOME_DEFEAT:
		winner = SIDE_B
	var share: float = _num("WOUNDED_SHARE_PERCENT") / 100.0
	var losses: Dictionary = {SIDE_A: {}, SIDE_B: {}}
	var killed: Dictionary = {SIDE_A: 0, SIDE_B: 0}
	var fled: Dictionary = {SIDE_A: [], SIDE_B: []}
	for each: ArmyFighter in units:
		if each.is_hero():
			continue
		var lost: int = each.start_soldiers - each.troop.soldiers()
		(losses[each.side] as Dictionary)[each.display_name()] = lost
		killed[each.side] = int(killed[each.side]) + lost
		if each.fled:
			(fled[each.side] as Array).append(each.display_name())
		each.troop.settle_losses(lost, share)
	var experience: Dictionary = {}
	if award_experience and not winner.is_empty():
		experience = _award_experience(winner, int(killed[other_side(winner)]))
	var removed: Dictionary = {}
	var leaderless: Dictionary = {}
	for side: String in [SIDE_A, SIDE_B]:
		removed[side] = army_of(side).remove_fallen()
		leaderless[side] = army_of(side).leaderless
	results = {"outcome": outcome, "rounds": round_number, "losses": losses, "fled": fled, "removed": removed,
		"leaderless": leaderless, "experience": experience}
	var text: String = "The battle ends: %s" % outcome
	if bool(leaderless[SIDE_A]):
		text += "; %s has no commander left and can only march home" % army_of(SIDE_A).name
	_record("end", null, null, 0, text, results)


func _award_experience(winner: String, enemy_soldiers_lost: int) -> Dictionary:
	var receivers: Array[ArmyFighter] = []
	var enemy_heroes_fallen: Array[ArmyFighter] = []
	for each: ArmyFighter in units:
		if not each.is_hero():
			continue
		if each.side == winner and each.is_alive():
			receivers.append(each)
		elif each.side != winner and not each.is_alive():
			enemy_heroes_fallen.append(each)
	var awards: Dictionary = {}
	if receivers.is_empty():
		return awards
	var rank: String = _data().string_value(COMBAT, "ENEMY_HERO_XP_RANK")
	for hero_fighter: ArmyFighter in receivers:
		var total: float = enemy_soldiers_lost * _num("XP_PER_ENEMY_SOLDIER")
		for foe: ArmyFighter in enemy_heroes_fallen:
			total += Progression.enemy_experience(foe.hero.level(), rank, hero_fighter.hero.level())
		var gained: int = maxi(1, ceili(total / receivers.size()))
		var levelled: ActionResult = hero_fighter.character().gain_experience(gained)
		awards[hero_fighter.key] = gained
		var text: String = "%s gains %d XP" % [hero_fighter.display_name(), gained]
		if int(levelled.details.get("levels_gained", 0)) > 0:
			text += " and reaches level %d" % int(levelled.details["level"])
		_record("experience", null, hero_fighter, gained, text)
	return awards


## The battle's result: outcome (from side A's view), rounds, losses and fled regiments by
## side, who left each army, which army is leaderless, and the XP each hero gained.
func result() -> Dictionary:
	return results.duplicate(true)


func summary() -> String:
	var lines: PackedStringArray = PackedStringArray(["Round %d: %s" % [round_number, outcome]])
	for each: ArmyFighter in order:
		var state: String = "fled" if each.fled else ("down" if not each.is_alive() else (
			"%d/%d HP" % [each.hp(), each.max_hp()] if each.is_hero() else "%d soldiers" % each.soldiers()))
		lines.append("%s [%s] %s: %s" % ["->" if each == current() else "  ", each.side, each.display_name(), state])
	return "\n".join(lines)
