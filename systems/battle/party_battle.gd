class_name PartyBattle
extends RefCounted
## A turn-based fight between the party and its foes on a [HexMap] (the 12×12 party grid).
##
## Fighters act one at a time in initiative order (0.6 × Sense + 0.4 × Agility, worked out once
## at the start). On its turn a fighter may [method move] (up to its speed), then takes one
## action: [method attack], [method use_skill], [method use_technique], [method cast], [method use_item],
## [method defend], [method guard], [method flee], [method struggle] or [method wait]. Any
## action ends the turn. An action that isn't allowed returns a failure and uses nothing up.
##
## Ported from the Python battle.py (attacks, crits, dodge, block, parry, guards, afflictions,
## skills, techniques, items, passives, rewards), with the grid added: attacks need reach (melee
## next to the target, bows and crossbows up to 4 tiles with line of sight), spells reach
## SPELL_RANGE, items and guarding reach the next tile, and fleeing works only from the edge.
## True Word spells go through [SpellCasting]; the battle checks reach, applies what they do and
## keeps track of the ones that last.
##
## Shared rules from the class redesign (numbers in data/battle/combat_core.json): each fighter has
## one reaction a round, spent on an opportunity attack when an enemy walks away from the tile next
## to it; big enemy attacks are announced a turn ahead ([Telegraph]); and Surge builds up in every
## fighter for the ultimates.
##
## The battle is the same every time for the same [GameRng] seed and choices.

const BATTLE: String = "rpg/battle"
const GRID: String = "battle/battle_grid"
const CORE: String = "battle/combat_core"
const SIDE_PARTY: String = "party"
const SIDE_FOES: String = "foes"
const OUTCOME_ONGOING: String = "ongoing"
const OUTCOME_VICTORY: String = "victory"
const OUTCOME_DEFEAT: String = "defeat"
const OUTCOME_ESCAPED: String = "escaped"
const STRIKING_TECHNIQUES: Array[String] = ["crushing_blow", "shield_bash", "twin_strike", "backstab", "sweep"]

## Sent for every log entry (a scene shows them in its combat log).
signal event_logged(event: Dictionary)

var map: HexMap
var rng: GameRng
var units: Array[BattleUnit] = []
## Turn order, worked out once at the start.
var order: Array[BattleUnit] = []
var round_number: int = 1
var turn_index: int = 0
## The current fighter's movement this turn.
var turn: HexTurn
var outcome: String = OUTCOME_ONGOING
## True Word barriers and bindings still in place.
var lasting_spells: Array[LastingSpell] = []
## Announced enemy attacks that haven't landed yet.
var telegraphs: Array[Telegraph] = []
## The category of what the current fighter did last this turn, and what the one before it did:
## {"key", "category"}. Flow pays out when allies follow each other up ([BattleAbilities]).
var this_beat: String = ""
var last_beat: Dictionary = {}
## Every log entry: {round, actor, action, target, amount, critical, text, details}.
var events: Array[Dictionary] = []
var award_experience: bool = true
var award_loot: bool = true
## Rewards, filled when the battle ends: key -> XP gained, key -> Loot.LootDrop, and the keys of
## party members left at 0 HP (injured).
var experience_awards: Dictionary = {}
var loot_awards: Dictionary = {}
var injured: PackedStringArray = PackedStringArray()


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _num(key: String) -> float:
	return _data().float_value(BATTLE, key)


## Start a battle. [param party] and [param foes] are arrays of {"unit": CharacterState or
## EnemyState, "cell": Vector2i}. Options, for tests: "ai_party" (the AI plays the party too), "ai_foes" (default true); also
## "award_experience", "award_loot" (both default true). Returns null and fills [param errors]
## if the setup is wrong.
static func create(map_: HexMap, party: Array, foes: Array, rng_: GameRng, options: Dictionary = {},
		errors: Array[String] = []) -> PartyBattle:
	if party.is_empty() or foes.is_empty():
		errors.append("A battle needs at least one fighter on each side.")
		return null
	var battle: PartyBattle = PartyBattle.new()
	battle.map = map_
	battle.rng = rng_
	battle.award_experience = bool(options.get("award_experience", true))
	battle.award_loot = bool(options.get("award_loot", true))
	var used: Dictionary = {}
	var seen: Array[Object] = []
	for side: String in [SIDE_PARTY, SIDE_FOES]:
		var entries: Array = party if side == SIDE_PARTY else foes
		for entry: Variant in entries:
			var spec: Dictionary = entry as Dictionary
			var fighter_unit: Object = spec.get("unit") as Object
			if not (fighter_unit is CharacterState or fighter_unit is EnemyState):
				errors.append("Only characters and enemies can fight.")
				return null
			if seen.has(fighter_unit):
				errors.append("%s can't be in the battle twice." % fighter_unit.get("name"))
				return null
			seen.append(fighter_unit)
			var base: String = str(fighter_unit.get("character_id") if fighter_unit is CharacterState else fighter_unit.get("enemy_id"))
			if base.is_empty():
				base = str(fighter_unit.get("name"))
			used[base] = int(used.get(base, 0)) + 1
			var key: String = base if int(used[base]) == 1 else "%s#%d" % [base, int(used[base])]
			var ai: bool = bool(options.get("ai_foes", true)) if side == SIDE_FOES else bool(options.get("ai_party", false))
			var fighter: BattleUnit = BattleUnit.create(key, fighter_unit, side, ai)
			var placed: ActionResult = map_.place(key, side, spec.get("cell", HexGrid.NO_CELL) as Vector2i)
			if not placed.ok:
				errors.append(placed.message)
				return null
			battle.units.append(fighter)
	for fighter: BattleUnit in battle.units:
		fighter.initiative = BattleRules.initiative(fighter)
		fighter.tiebreak = rng_.next_float()
	battle.order = battle.units.duplicate()
	battle.order.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool: return BattleRules.acts_before(a, b))
	var parts: PackedStringArray = PackedStringArray()
	for fighter: BattleUnit in battle.order:
		parts.append("%s %.1f" % [fighter.display_name(), fighter.initiative])
	battle._record("battle", null, null, 0, false, "Turn order: " + ", ".join(parts))
	battle._check_outcome()
	if not battle.is_over():
		battle._begin_turn()
	return battle


# ----- questions -----


func is_over() -> bool:
	return outcome != OUTCOME_ONGOING


## The fighter whose turn it is, or null once the battle is over.
func current() -> BattleUnit:
	return null if is_over() else order[turn_index]


func fighter(key: String) -> BattleUnit:
	for candidate: BattleUnit in units:
		if candidate.key == key:
			return candidate
	return null


func opponents(of: BattleUnit) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for other: BattleUnit in units:
		if other.side != of.side and other.is_active():
			result.append(other)
	return result


## Active fighters on the same side, [param of] included.
func allies(of: BattleUnit) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for other: BattleUnit in units:
		if other.side == of.side and other.is_active():
			result.append(other)
	return result


## Whether [param viewer] can target [param target] (an invisible opponent can't be targeted).
func can_see(viewer: BattleUnit, target: BattleUnit) -> bool:
	return viewer == target or viewer.side == target.side or not target.invisible


func cell_of(of: BattleUnit) -> Vector2i:
	return map.cell_of(of.key)


func distance(a: BattleUnit, b: BattleUnit) -> int:
	return HexGrid.distance(cell_of(a), cell_of(b))


## True if the tile is on the map's outer edge (where fleeing is allowed).
func is_edge(cell: Vector2i) -> bool:
	return cell.x == 0 or cell.y == 0 or cell.x == map.grid.columns - 1 or cell.y == map.grid.rows - 1


## Why [param actor] can't reach [param target] with its weapon from where it stands, or "".
func weapon_reach_problem(actor: BattleUnit, target: BattleUnit) -> String:
	return HexReach.attack_problem(map, actor.key, target.key, actor.attack_kind())


## Why [param actor] can't reach [param target] within [param reach] tiles (with line of sight
## when [param need_sight]), or "".
func reach_problem(actor: BattleUnit, target: BattleUnit, reach: int, need_sight: bool = true) -> String:
	if actor == target:
		return ""
	var gap: int = distance(actor, target)
	if gap > reach:
		return "%s is %d tiles away; this reaches %d." % [target.display_name(), gap, reach]
	if need_sight and gap > 1 and not HexReach.has_line_of_sight(map, cell_of(actor), cell_of(target)):
		return "%s can't see %s: something blocks the way." % [actor.display_name(), target.display_name()]
	return ""


## Opponents [param actor] can hit with its weapon from where it stands.
func weapon_targets(actor: BattleUnit) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for other: BattleUnit in opponents(actor):
		if can_see(actor, other) and weapon_reach_problem(actor, other).is_empty():
			result.append(other)
	return result


## Tiles the current fighter can still move to, with their cost.
func reachable_cells() -> Dictionary:
	return {} if is_over() or turn == null else turn.reachable(map)


## Combat skills of [param of]: skill name -> move (power_strike, flurry...).
func skill_moves(of: BattleUnit) -> Dictionary:
	var moves: Dictionary = {}
	for skill: SkillState in of.skills():
		var move: String = Techniques.skill_move(skill)
		if not move.is_empty():
			moves[skill.name] = move
	return moves


func skill_ready(of: BattleUnit, skill_name: String) -> bool:
	var skill: SkillState = _find_skill(of, skill_name)
	return skill != null and int(of.cooldowns.get("skill:" + skill.name, 0)) <= round_number


func techniques(of: BattleUnit) -> PackedStringArray:
	return Techniques.enemy_techniques(of.enemy_type(), of.rank()) if not of.is_character() else PackedStringArray()


## Known, off cooldown and affordable.
func technique_ready(of: BattleUnit, technique: String) -> bool:
	return techniques(of).has(technique) and int(of.cooldowns.get(technique, 0)) <= round_number \
		and of.mana() >= BattleRules.technique_cost(of, technique) \
		and not (of.has_condition("silenced") and BattleRules.technique_cost(of, technique) > 0)


## The fastest living opponent's Agility (used by the flee chance).
func fastest_opponent_agility(of: BattleUnit) -> int:
	var fastest: int = 0
	for other: BattleUnit in opponents(of):
		fastest = maxi(fastest, other.stat("Agility"))
	return fastest


func summary() -> String:
	var lines: PackedStringArray = PackedStringArray(["Round %d: %s" % [round_number, outcome]])
	for each: BattleUnit in order:
		var state: String = "fled" if each.fled else ("down" if not each.is_alive() else "%d/%d HP" % [each.hp(), each.max_hp()])
		var marker: String = "->" if each == current() else "  "
		lines.append("%s [%s] %s: %s" % [marker, each.side, each.display_name(), state])
	return "\n".join(lines)


# ----- actions (all act as the current fighter) -----


func _actor_problem() -> String:
	return "The battle is over (%s)." % outcome if is_over() else ""


## Move the current fighter to [param cell] (before its action). Walking away from an enemy next
## to it draws an opportunity attack first. If that fells the mover, its turn is over and the
## details say "turn_over".
func move(cell: Vector2i) -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: BattleUnit = current()
	problem = turn.move_problem(map, cell)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var struck: String = _opportunity_attacks(actor)
	if not actor.is_alive():
		_end_turn()
		return ActionResult.success(struck, {"turn_over": true})
	var from: String = map.grid.label_of(cell_of(actor))
	var first_step: bool = not turn.has_moved
	var result: ActionResult = turn.move_to(map, cell)
	if not result.ok:
		return result
	if first_step:
		_note(actor, "move")
	var event: Dictionary = _record("move", actor, null, 0, false, "%s moves from %s to %s" % [
		actor.display_name(), from, map.grid.label_of(cell)], result.details)
	return ActionResult.success(event["text"], {"event": event})


func attack(target_key: String) -> ActionResult:
	var actor: BattleUnit = current()
	var problem: String = _actor_problem()
	if problem.is_empty() and actor.is_bound():
		problem = "%s is bound and can't attack; struggle to break free." % actor.display_name()
	var defender: BattleUnit = null
	if problem.is_empty():
		defender = _opponent(actor, target_key)
		problem = _strike_target_problem(actor, defender, target_key)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var strike: Dictionary = _strike(actor, defender)
	_note(actor, "attack")
	return _finish(_record("attack", actor, defender, int(strike["dealt"]), bool(strike["critical"]),
		str(strike["text"]), strike["details"] as Dictionary))


func defend() -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: BattleUnit = current()
	actor.defending = true
	_note(actor, "defend")
	return _finish(_record("defend", actor, null, 0, false, "%s defends (half damage until their next turn)" % actor.display_name()))


## End the turn without acting.
func wait() -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: BattleUnit = current()
	return _finish(_record("wait", actor, null, 0, false, "%s waits" % actor.display_name()))


## Protect an ally on the next tile until your next turn: the first weapon attack on them hits
## you instead (it can't be dodged; your shield can block it).
func guard(ally_key: String) -> ActionResult:
	var problem: String = _actor_problem()
	var actor: BattleUnit = current()
	var ally: BattleUnit = fighter(ally_key) if problem.is_empty() else null
	if problem.is_empty():
		if ally == null or ally == actor or ally.side != actor.side or not ally.is_active():
			problem = "%s isn't another ally in the fight." % ally_key
		else:
			problem = reach_problem(actor, ally, _data().int_value(GRID, "SUPPORT_RANGE"), false)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	actor.guarding = ally.key
	_note(actor, "guard")
	return _finish(_record("guard", actor, ally, 0, false, "%s guards %s" % [actor.display_name(), ally.display_name()]))


## Try to escape the battle. Only from a tile on the map's edge (FLEE_FROM_EDGE_ONLY); the
## chance is 50% plus your Agility minus the fastest opponent's, 10-90%.
func flee() -> ActionResult:
	var problem: String = _actor_problem()
	var actor: BattleUnit = current()
	if problem.is_empty() and actor.is_bound():
		problem = "%s is bound and can't flee; struggle to break free." % actor.display_name()
	if problem.is_empty() and _data().value(GRID, "FLEE_FROM_EDGE_ONLY") == true and not is_edge(cell_of(actor)):
		problem = "%s can only flee from a tile on the edge of the map." % actor.display_name()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var chance: float = BattleRules.flee_chance(actor, fastest_opponent_agility(actor))
	var escaped: bool = rng.next_float() * 100.0 < chance
	if escaped:
		actor.fled = true
		map.remove(actor.key)
	var text: String = "%s %s (%.0f%% chance)" % [actor.display_name(), "escapes" if escaped else "fails to escape", chance]
	return _finish(_record("flee", actor, null, 1 if escaped else 0, false, text, {"escaped": escaped, "chance": chance}))


## A bound fighter strains against its binding ([method SpellCasting.struggle]).
func struggle() -> ActionResult:
	var problem: String = _actor_problem()
	var actor: BattleUnit = current()
	if problem.is_empty() and not actor.is_bound():
		problem = "%s isn't bound." % actor.display_name()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var escape: Array = SpellCasting.struggle(actor)
	actor.binding = float(escape[0])
	var text: String = "%s struggles against the binding: %s" % [actor.display_name(), escape[1]]
	if actor.is_bound():
		text += " (%.0f strength left)" % actor.binding
	return _finish(_record("struggle", actor, null, 0 if actor.is_bound() else 1, false, text))


## Use a consumable on yourself or an ally on the next tile. It heals, restores mana and cures
## the afflictions it lists. Costs the action and one of the item.
func use_item(consumable_id: String, target_key: String = "") -> ActionResult:
	var problem: String = _actor_problem()
	var actor: BattleUnit = current()
	var chosen: BattleUnit = null
	if problem.is_empty():
		chosen = actor if target_key.is_empty() else fighter(target_key)
		if actor.is_bound():
			problem = "%s is bound and can't reach their pack; struggle to break free." % actor.display_name()
		elif not Consumables.exists(consumable_id):
			problem = "There's no consumable called \"%s\"." % consumable_id
		elif int(actor.consumables().get(consumable_id, 0)) < 1:
			problem = "%s has no %s." % [actor.display_name(), Consumables.name_of(consumable_id)]
		elif chosen == null or chosen.side != actor.side or not chosen.is_active():
			problem = "%s isn't an ally in the fight." % target_key
		else:
			problem = reach_problem(actor, chosen, _data().int_value(GRID, "SUPPORT_RANGE"), false)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	actor.character().remove_consumable(consumable_id)
	var effect: ActionResult = Consumables.apply(consumable_id, chosen.unit)
	var healed: int = int(effect.details["healed"])
	var restored: int = int(effect.details["mana_restored"])
	var bonus: float = actor.combat_bonus("consumable_bonus")
	if bonus != 0.0 and healed > 0:
		healed += chosen.heal(ceili(healed * bonus / 100.0))
	if bonus != 0.0 and restored > 0:
		restored += chosen.restore_mana(ceili(restored * bonus / 100.0))
	var cured: PackedStringArray = PackedStringArray()
	for kind: String in effect.details["cures"] as PackedStringArray:
		if chosen.afflictions.has(kind):
			chosen.afflictions.erase(kind)
			cured.append(kind)
	cured.sort()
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
	return _finish(_record("use_item", actor, chosen, healed, false, text,
		{"item": consumable_id, "mana": restored, "cured": cured}))


## Use one of your advancement skills as a combat move (chosen by the skill's stat, stronger
## with rank, then on cooldown). Striking moves need an opponent in weapon reach as the target;
## Second Wind and Steadfast need no target.
func use_skill(skill_name: String, target_key: String = "") -> ActionResult:
	var problem: String = _actor_problem()
	var actor: BattleUnit = current()
	var skill: SkillState = _find_skill(actor, skill_name) if problem.is_empty() else null
	if problem.is_empty() and skill == null:
		problem = "%s has no combat skill \"%s\"." % [actor.display_name(), skill_name]
	var cooldown_key: String = "skill:" + skill.name if skill != null else ""
	if problem.is_empty() and int(actor.cooldowns.get(cooldown_key, 0)) > round_number:
		problem = "%s isn't ready until round %d." % [skill.name, int(actor.cooldowns[cooldown_key])]
	var move_name: String = Techniques.skill_move(skill) if skill != null else ""
	var stats: Dictionary = Techniques.skill_move_stats(move_name, maxi(1, skill.rank)) if skill != null else {}
	var defender: BattleUnit = null
	if problem.is_empty() and bool(stats["damaging"]):
		if actor.is_bound():
			problem = "%s is bound and can't strike; struggle to break free." % actor.display_name()
		else:
			defender = _opponent(actor, target_key)
			problem = _strike_target_problem(actor, defender, target_key)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var cooldown: int = maxi(1, int(stats["cooldown"]) - int(actor.combat_bonus("skill_cooldown")))
	actor.cooldowns[cooldown_key] = round_number + cooldown
	var label: String = "uses " + skill.name
	var details: Dictionary = {"skill": skill.name, "move": move_name, "rank": skill.rank}
	var multiplier: float = float(stats.get("multiplier", 1.0))
	var options: Dictionary = {"is_skill": true, "damage_stat": skill.damage_stat, "verb": label, "multiplier": multiplier}
	var dealt: int = 0
	var critical: bool = false
	var text: String = ""
	match move_name:
		"power_strike", "expose_weakness", "arcane_strike", "adaptive_strike", "lucky_strike":
			if move_name == "arcane_strike":
				options["damage_type"] = "magical"
				options["dodgeable"] = false
			elif move_name == "adaptive_strike":
				options["damage_type"] = "magical" if float(defender.unit.call("magic_dr")) < float(defender.unit.call("physical_dr")) else "physical"
			elif move_name == "lucky_strike":
				options["crit_bonus"] = float(stats.get("crit_bonus", 0.0))
			var strike: Dictionary = _strike(actor, defender, options)
			text = str(strike["text"])
			dealt = int(strike["dealt"])
			critical = bool(strike["critical"])
			if move_name == "adaptive_strike":
				text += " (%s)" % options["damage_type"]
			if move_name == "expose_weakness" and defender.is_active() and not (strike["details"] as Dictionary).get("dodged", false):
				defender.exposed_percent = float(stats.get("exposed", 0.0))
				defender.exposed_until = round_number + 1
				text += "; %s is exposed (+%.0f%% damage taken)" % [defender.display_name(), defender.exposed_percent]
		"flurry":
			var texts: PackedStringArray = PackedStringArray()
			for _hit: int in range(int(stats.get("hits", 2))):
				if not defender.is_active():
					break
				var strike: Dictionary = _strike(actor, defender, options)
				texts.append(str(strike["text"]))
				dealt += int(strike["dealt"])
				critical = critical or bool(strike["critical"])
			text = "; then ".join(texts)
		"second_wind":
			dealt = actor.heal(ceili(actor.max_hp() * float(stats.get("heal", 0.0)) / 100.0))
			text = "%s %s: catches their breath and recovers %d HP" % [actor.display_name(), label, dealt]
			text += _cure_all(actor, ", shaking off ")
		_:  # steadfast
			actor.defending = true
			text = "%s %s: braces (half damage until their next turn)" % [actor.display_name(), label]
			text += _cure_all(actor, " and shakes off ")
	_note(actor, "defend" if move_name == "steadfast" else "skill")
	return _finish(_record("skill", actor, defender, dealt, critical, text, details))


## Use an enemy technique: Arcane Bolt (Caster), Mend (Healer), Daze (Controller), Crushing Blow
## (Brute), Shield Bash (Soldier), Twin Strike (Skirmisher), Backstab (Rogue), Sweep (Bosses).
## Spells reach SPELL_RANGE; blows need weapon reach; Sweep hits every opponent in reach.
func use_technique(technique: String, target_key: String = "") -> ActionResult:
	var problem: String = _actor_problem()
	var actor: BattleUnit = current()
	if problem.is_empty():
		if not techniques(actor).has(technique):
			problem = "%s doesn't know %s." % [actor.display_name(), technique.replace("_", " ")]
		elif int(actor.cooldowns.get(technique, 0)) > round_number:
			problem = "%s isn't ready until round %d." % [technique.replace("_", " "), int(actor.cooldowns[technique])]
		elif actor.mana() < BattleRules.technique_cost(actor, technique):
			problem = "%s needs %d mana for %s." % [actor.display_name(), BattleRules.technique_cost(actor, technique), technique.replace("_", " ")]
		elif actor.has_condition("silenced") and BattleRules.technique_cost(actor, technique) > 0:
			problem = "%s is silenced." % actor.display_name()
		elif STRIKING_TECHNIQUES.has(technique) and actor.is_bound():
			problem = "%s is bound and can't strike; struggle to break free." % actor.display_name()
	var chosen: BattleUnit = null
	var swept: Array[BattleUnit] = []
	var spell_range: int = _data().int_value(GRID, "SPELL_RANGE")
	if problem.is_empty():
		if technique == "sweep":
			swept = weapon_targets(actor)
			if swept.is_empty():
				problem = "%s has no opponent in reach to sweep." % actor.display_name()
		elif technique == "mend":
			chosen = actor if target_key.is_empty() else fighter(target_key)
			if chosen == null or chosen.side != actor.side or not chosen.is_active():
				problem = "%s isn't an ally in the fight." % target_key
			else:
				problem = reach_problem(actor, chosen, spell_range)
		else:
			chosen = _opponent(actor, target_key)
			if chosen == null or not can_see(actor, chosen):
				problem = "%s isn't an opponent %s can target." % [target_key, actor.display_name()]
			elif STRIKING_TECHNIQUES.has(technique):
				problem = weapon_reach_problem(actor, chosen)
			else:
				problem = reach_problem(actor, chosen, spell_range)
	if not problem.is_empty():
		return ActionResult.failure(problem)
	actor.spend_mana(BattleRules.technique_cost(actor, technique))
	var cooldown: int = Techniques.technique_cooldown(technique)
	if cooldown > 0:
		actor.cooldowns[technique] = round_number + cooldown
	var verb: String = "uses " + technique.replace("_", " ")
	var amount: int = 0
	var critical: bool = false
	var text: String = ""
	match technique:
		"sweep":
			var texts: PackedStringArray = PackedStringArray()
			for victim: BattleUnit in swept:
				var strike: Dictionary = _strike(actor, victim, {"multiplier": _num("SWEEP_MULTIPLIER"), "is_skill": true, "verb": "sweeps"})
				texts.append(str(strike["text"]))
				amount += int(strike["dealt"])
				critical = critical or bool(strike["critical"])
			text = "; ".join(texts)
		"twin_strike":
			var texts: PackedStringArray = PackedStringArray()
			for _hit: int in range(2):
				if not chosen.is_active():
					break
				var strike: Dictionary = _strike(actor, chosen, {"multiplier": _num("TWIN_STRIKE_MULTIPLIER"), "is_skill": true, "verb": verb})
				texts.append(str(strike["text"]))
				amount += int(strike["dealt"])
				critical = critical or bool(strike["critical"])
			text = "; then ".join(texts)
		"crushing_blow":
			var strike: Dictionary = _strike(actor, chosen, {"multiplier": _num("CRUSHING_BLOW_MULTIPLIER"), "is_skill": true, "blockable": false, "verb": verb})
			amount = int(strike["dealt"])
			critical = bool(strike["critical"])
			text = str(strike["text"])
		"backstab":
			var opening: bool = chosen.hp_ratio() < _num("BACKSTAB_HP_BELOW") or chosen.stunned or chosen.is_bound()
			var multiplier: float = _num("BACKSTAB_EXPOSED_MULTIPLIER") if opening else _num("BACKSTAB_MULTIPLIER")
			var strike: Dictionary = _strike(actor, chosen, {"multiplier": multiplier, "is_skill": true, "verb": verb})
			amount = int(strike["dealt"])
			critical = bool(strike["critical"])
			text = str(strike["text"]) + (" (an opening: double damage)" if opening and amount > 0 else "")
		"shield_bash":
			var strike: Dictionary = _strike(actor, chosen, {"multiplier": _num("SHIELD_BASH_MULTIPLIER"), "is_skill": true, "verb": verb})
			amount = int(strike["dealt"])
			critical = bool(strike["critical"])
			text = str(strike["text"])
			if not (strike["details"] as Dictionary).get("dodged", false) and chosen.is_active():
				var chance: float = _daze_chance(actor, chosen, "Strength")
				if rng.next_float() * 100.0 < chance:
					chosen.stunned = true
					text += "; %s is dazed and will lose their next turn (%.0f%% chance)" % [chosen.display_name(), chance]
		"arcane_bolt":
			var raw: float
			if actor.is_armed():
				raw = float(actor.roll_strike(rng, "", true)[0])
			else:
				var unarmed: Array = _data().array_value(BATTLE, "UNARMED_DAMAGE")
				raw = actor.outgoing_damage(rng.roll_int(int(unarmed[0]), int(unarmed[1])), "magical", true)
			raw *= _enrage_multiplier(actor) * _num("ARCANE_BOLT_MULTIPLIER")
			amount = int(_apply_damage(chosen, raw, "magical", actor)[0])
			text = "%s hurls an arcane bolt at %s for %d" % [actor.display_name(), chosen.display_name(), amount]
			if not chosen.is_alive():
				text += "; %s falls" % chosen.display_name()
		"mend":
			amount = chosen.heal(ceili(chosen.max_hp() * _num("MEND_PERCENT_OF_MAX_HP") / 100.0) + actor.stat("Will"))
			text = "%s mends %s for %d HP" % [actor.display_name(), chosen.display_name(), amount]
			text += _cure_all(chosen, " and cures ")
		_:  # daze
			var chance: float = _daze_chance(actor, chosen)
			if rng.next_float() * 100.0 < chance:
				chosen.stunned = true
				amount = 1
				text = "%s dazes %s, who will lose their next turn (%.0f%% chance)" % [actor.display_name(), chosen.display_name(), chance]
			else:
				text = "%s fails to daze %s (%.0f%% chance)" % [actor.display_name(), chosen.display_name(), chance]
	return _finish(_record(technique, actor, chosen, amount, critical, text))


# ----- class abilities -----


## The abilities a fighter has from its class, Exotic and ultimates ([BattleAbilities]).
func abilities(of: BattleUnit) -> PackedStringArray:
	return BattleAbilities.known_by(of)


## Use one of the current fighter's abilities on [param target_key] or [param cell], whichever it
## needs. Maneuvers, Presence and some ultimates leave the turn going; the rest are the action.
func use_ability(id: String, target_key: String = "", cell: Vector2i = HexGrid.NO_CELL) -> ActionResult:
	var why: String = _actor_problem()
	return BattleAbilities.use(self, id, target_key, cell) if why.is_empty() else ActionResult.failure(why)


## Remember what kind of action this was (for Flow and Counterforce).
func _note(actor: BattleUnit, action: String) -> void:
	BattleAbilities.note(self, actor, BattleAbilities.category_of(actor, action))


## Put the current fighter on a tile without walking: no opportunity attacks. Next to an enemy it
## has no movement left, as when walking.
func step_to(actor: BattleUnit, cell: Vector2i) -> void:
	map.relocate(actor.key, cell)
	if turn != null and map.next_to_enemy(cell, actor.side):
		turn.movement_left = 0


## Tear down a fighter's magic: its barrier, the lasting spells it cast and any attack it was
## preparing. Returns whether there was any.
func end_magic(of: BattleUnit) -> bool:
	var found: bool = of.barrier > 0.0
	of.barrier = 0.0
	for lasting: LastingSpell in lasting_spells:
		if lasting.caster == of:
			lasting.end()
			found = true
	_drop_empty_spells()
	var prepared: Telegraph = telegraph_of(of)
	if prepared != null:
		telegraphs.erase(prepared)
		found = true
		_record("interrupted", of, null, 0, false, "%s's %s is interrupted" % [of.display_name(), Telegraph.name_of(prepared.ability)])
	return found


## The chance to daze someone; a Rally around them lowers it.
func _daze_chance(actor: BattleUnit, target: BattleUnit, power_stat: String = "Intellect") -> float:
	var chance: float = BattleRules.daze_chance(actor, target, power_stat)
	return chance * Presence.rule("rally", "daze_factor") if Presence.felt_by(self, target, "rally") != null else chance


# ----- reactions -----


## Whether a fighter still has its reaction this round and is able to use it.
func can_react(of: BattleUnit) -> bool:
	return of.is_active() and not of.stunned and not of.is_bound() \
		and of.reactions_used < _data().int_value(CORE, "REACTIONS_PER_ROUND")


## The opponents who would strike [param mover] if it walked away from [param cell]: next to it,
## fighting in melee, able to see it, with a reaction left.
func opportunity_threats(mover: BattleUnit, cell: Vector2i) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	if mover.has_condition("sure_footed"):
		return result
	for other: BattleUnit in opponents(mover):
		if other.attack_kind() == HexReach.MELEE and HexGrid.distance(cell_of(other), cell) == 1 and can_see(other, mover) and can_react(other):
			result.append(other)
	return result


## Enemies next to a fighter about to walk away each spend their reaction on a strike. Entering
## a tile next to an enemy ends a move, so only the tile it starts from matters.
func _opportunity_attacks(mover: BattleUnit) -> String:
	var texts: PackedStringArray = PackedStringArray()
	for threat: BattleUnit in opportunity_threats(mover, cell_of(mover)):
		if not mover.is_active():
			break
		threat.reactions_used += 1
		var strike: Dictionary = _strike(threat, mover, {"multiplier": float(_data().float_value(CORE, "OPPORTUNITY_DAMAGE_MULTIPLIER")), "reaction": true})
		var text: String = "Opportunity attack: " + str(strike["text"])
		_record("opportunity", threat, mover, int(strike["dealt"]), bool(strike["critical"]), text, strike["details"] as Dictionary)
		texts.append(text)
	return "; ".join(texts)


# ----- announced attacks -----


## Known, off cooldown, affordable, and nothing already being prepared.
func wind_up_ready(of: BattleUnit, ability: String) -> bool:
	return Telegraph.known_by(of).has(ability) and int(of.cooldowns.get(ability, 0)) <= round_number \
		and of.mana() >= Telegraph.mana_cost(of, ability) and telegraph_of(of) == null \
		and not (of.has_condition("silenced") and Telegraph.mana_cost(of, ability) > 0)


func telegraph_of(of: BattleUnit) -> Telegraph:
	for each: Telegraph in telegraphs:
		if each.actor == of:
			return each
	return null


## The announced attacks that would hit [param of] on [param cell].
func telegraphs_on(of: BattleUnit, cell: Vector2i) -> Array[Telegraph]:
	var result: Array[Telegraph] = []
	for each: Telegraph in telegraphs:
		if each.actor.side != of.side and each.cells.has(cell):
			result.append(each)
	return result


## Prepare a big attack aimed at [param cell]: it lands at the start of this fighter's next turn.
## Costs the action (and mana, for some).
func wind_up(ability: String, cell: Vector2i) -> ActionResult:
	var problem: String = _actor_problem()
	var actor: BattleUnit = current()
	if problem.is_empty():
		var reach: int = int(Telegraph.rules(ability).get("range", 0))
		if not Telegraph.known_by(actor).has(ability):
			problem = "%s doesn't know %s." % [actor.display_name(), Telegraph.name_of(ability)]
		elif not wind_up_ready(actor, ability):
			problem = "%s isn't ready." % Telegraph.name_of(ability)
		elif actor.is_bound():
			problem = "%s is bound; struggle to break free." % actor.display_name()
		elif not map.grid.in_bounds(cell) or HexGrid.distance(cell_of(actor), cell) > reach:
			problem = "That tile is out of reach (%d)." % reach
		elif reach > 1 and not HexReach.has_line_of_sight(map, cell_of(actor), cell):
			problem = "Something blocks the way."
	if not problem.is_empty():
		return ActionResult.failure(problem)
	actor.spend_mana(Telegraph.mana_cost(actor, ability))
	actor.cooldowns[ability] = round_number + int(Telegraph.rules(ability).get("cooldown", 0))
	telegraphs.append(Telegraph.create(actor, ability, map.grid, cell))
	return _finish(_record("wind_up", actor, null, 0, false, "%s prepares %s: it hits the marked tiles on their next turn" % [
		actor.display_name(), Telegraph.name_of(ability)]))


## Forget announced attacks whose user can no longer finish them.
func _drop_broken_telegraphs() -> void:
	for each: Telegraph in telegraphs.duplicate():
		if each.actor.is_active() and not each.actor.stunned and not each.actor.is_bound():
			continue
		telegraphs.erase(each)
		if each.actor.is_active():
			_record("interrupted", each.actor, null, 0, false, "%s's %s is interrupted" % [each.actor.display_name(), Telegraph.name_of(each.ability)])


## An announced attack lands on every opponent still on its tiles.
func _land_telegraph(of: BattleUnit) -> void:
	var landing: Telegraph = telegraph_of(of)
	if landing == null:
		return
	telegraphs.erase(landing)
	var rules: Dictionary = Telegraph.rules(landing.ability)
	var texts: PackedStringArray = PackedStringArray()
	var total: int = 0
	for victim: BattleUnit in opponents(of):
		if not landing.cells.has(cell_of(victim)):
			continue
		var strike: Dictionary = _strike(of, victim, {"multiplier": float(rules["multiplier"]), "is_skill": true, "dodgeable": false,
			"blockable": bool(rules["blockable"]), "damage_type": str(rules["damage_type"]), "area": true, "verb": "catches them with " + Telegraph.name_of(landing.ability)})
		total += int(strike["dealt"])
		texts.append(str(strike["text"]))
	var text: String = "; ".join(texts) if not texts.is_empty() else "%s's %s hits nobody" % [of.display_name(), Telegraph.name_of(landing.ability)]
	_record("telegraph_lands", of, null, total, false, text, {"ability": landing.ability})


# ----- Surge and forced movement -----


## Fill a fighter's Surge, up to its cap.
func gain_surge(of: BattleUnit, amount: float) -> void:
	of.surge = clampf(of.surge + amount, 0.0, BattleRules.surge_cap(of))


func gain_surge_for_finisher(of: BattleUnit) -> void:
	gain_surge(of, _surge_rule("FINISHER"))


func is_heavy_hit(target: BattleUnit, lost: int) -> bool:
	return lost > 0 and 100.0 * lost / maxi(1, target.max_hp()) >= _data().float_value(CORE, "HEAVY_HIT_PERCENT")


static func _surge_rule(key: String) -> float:
	return float(_data().dict_value(CORE, "SURGE")[key])


## Push a fighter up to [param tiles] straight away from [param from]. Whatever blocks it (the
## map's edge, blocking ground or another fighter) hurts. Returns what happened, for the log.
func _push(target: BattleUnit, from: Vector2i, tiles: int, pusher: BattleUnit) -> String:
	var path: Array[Vector2i] = []
	var here: Vector2i = cell_of(target)
	# Asking for far more tiles than needed keeps the line going past the target.
	for cell: Vector2i in HexShapes.line(map.grid, from, here, HexGrid.distance(from, here) + tiles):
		if HexGrid.distance(from, cell) > HexGrid.distance(from, here):
			path.append(cell)
	var moved: int = 0
	while moved < mini(tiles, path.size()) and map.is_passable(path[moved]) and not map.is_occupied(path[moved]):
		map.relocate(target.key, path[moved])
		moved += 1
	var text: String = "; %s is pushed back %d" % [target.display_name(), moved] if moved > 0 else ""
	if moved < tiles:
		var hurt: int = target.lose_hp(ceili(target.max_hp() * _data().float_value(CORE, "KNOCKBACK_BLOCKED_PERCENT") / 100.0 * (tiles - moved)))
		_surge_from_damage(target, pusher, hurt)
		text += "; %s slams into something for %d" % [target.display_name(), hurt]
		if not target.is_alive():
			text += "; %s falls" % target.display_name()
	return text


## Both sides of a hit gain Surge, by how much it is of their own max HP.
func _surge_from_damage(target: BattleUnit, attacker: BattleUnit, lost: int) -> void:
	if lost <= 0:
		return
	gain_surge(target, 100.0 * lost / maxi(1, target.max_hp()) * _surge_rule("PER_PERCENT_TAKEN"))
	if attacker != null and attacker.side != target.side:
		gain_surge(attacker, 100.0 * lost / maxi(1, attacker.max_hp()) * _surge_rule("PER_PERCENT_DEALT"))


## Work out a True Word spell without casting it: its cost, effects and problems (reach too).
## With a [param shape] (from [method spell_shapes]), the one target is where the shape is aimed.
func preview_cast(phrase: String, target_keys: Array[String] = [], shape: String = "") -> SpellCast:
	var actor: BattleUnit = current()
	var targets: Array[BattleUnit] = []
	var problems: PackedStringArray = PackedStringArray()
	for target_key: String in target_keys:
		var target: BattleUnit = fighter(target_key)
		if target == null or not target.is_active() or (target.side != actor.side and not can_see(actor, target)):
			problems.append("%s isn't someone %s can target." % [target_key, actor.display_name()])
		elif not targets.has(target):
			targets.append(target)
	if actor.has_condition("silenced"):
		problems.append("%s is silenced." % actor.display_name())
	var aim: BattleUnit = actor if targets.is_empty() else targets[0]
	if not shape.is_empty():
		if not spell_shapes(actor).has(shape):
			problems.append("%s can't shape a spell like that." % actor.display_name())
		elif targets.size() > 1:
			problems.append("Aim a shaped spell at one target.")
		else:
			var problem: String = reach_problem(actor, aim, _shape_reach(shape))
			if not problem.is_empty():
				problems.append(problem)
			var plain: Spell = SpellCasting.prepare(actor, phrase, [aim]).spell
			if plain != null:
				targets = units_in_shape(shape, aim, plain.hostile)
	var spell_cast: SpellCast = SpellCasting.prepare(actor, phrase, targets, shape)
	spell_cast.problems.append_array(problems)
	if spell_cast.spell != null and shape.is_empty():
		for target: BattleUnit in spell_cast.targets:
			var problem: String = reach_problem(actor, target, _spell_reach(spell_cast.spell.delivery))
			if not problem.is_empty():
				spell_cast.problems.append(problem)
	return spell_cast


## The shapes a fighter's Exotic lets it give a spell ([SpellshapeModifier]), by id.
func spell_shapes(of: BattleUnit) -> PackedStringArray:
	var found: PackedStringArray = PackedStringArray()
	for modifier: SpellModifier in SpellModifier.for_caster(of):
		found.append_array(modifier.spell_shapes())
	return found


func _shape_reach(shape: String) -> int:
	if shape in ["line", "cone"]:
		return int((SpellshapeModifier.shapes()[shape] as Dictionary)["length"])
	return _data().int_value(GRID, "SPELL_RANGE")


## The tiles a shaped spell covers when the current fighter aims it at [param aim].
func shape_cells(shape: String, aim: BattleUnit) -> Array[Vector2i]:
	var from: Vector2i = cell_of(current())
	var to: Vector2i = cell_of(aim)
	var length: int = int((SpellshapeModifier.shapes()[shape] as Dictionary)["length"])
	match shape:
		"line":
			return HexShapes.line(map.grid, from, to, length)
		"cone":
			return HexShapes.cone(map.grid, from, to, length)
	return HexShapes.radius(map.grid, to, length)


## Whom a shaped spell reaches: everyone in its tiles on the right side (opponents for one that
## harms) that isn't behind a wall.
func units_in_shape(shape: String, aim: BattleUnit, hostile: bool) -> Array[BattleUnit]:
	var caster: BattleUnit = current()
	var start: Vector2i = cell_of(caster) if shape in ["line", "cone"] else cell_of(aim)
	var tiles: Array[Vector2i] = shape_cells(shape, aim)
	var found: Array[BattleUnit] = []
	for each: BattleUnit in units:
		if not each.is_active() or hostile == (each.side == caster.side) or not tiles.has(cell_of(each)):
			continue
		if cell_of(each) == start or HexReach.has_line_of_sight(map, start, cell_of(each)):
			found.append(each)
	return found


## Everyone the current fighter can aim a phrase at from here: opponents for a spell that harms,
## otherwise itself and its allies.
func spell_targets(phrase: String, shape: String = "") -> Array[BattleUnit]:
	var actor: BattleUnit = current()
	var found: Array[BattleUnit] = []
	var spell: Spell = SpellCasting.prepare(actor, phrase, [actor]).spell
	if spell == null:
		return found
	var reach: int = _spell_reach(spell.delivery) if shape.is_empty() else _shape_reach(shape)
	for each: BattleUnit in units:
		if not each.is_active() or spell.hostile == (each.side == actor.side) or (each == actor and shape in ["line", "cone"]):
			continue
		if (each.side == actor.side or can_see(actor, each)) and reach_problem(actor, each, reach).is_empty():
			found.append(each)
	return found


## What casting a phrase would do, for the screen: {lines, ready, needs_target, most_targets}.
func describe_spell(phrase: String, shape: String = "") -> Dictionary:
	var actor: BattleUnit = current()
	var view: Dictionary = {"lines": PackedStringArray(), "ready": false, "needs_target": false, "most_targets": 1}
	var lines: PackedStringArray = PackedStringArray()
	var spell: Spell = SpellCasting.prepare(actor, phrase, [actor]).spell
	var aimed: Array[BattleUnit] = []
	var in_reach: Array[BattleUnit] = []
	if spell != null:
		view["needs_target"] = spell.hostile or not SpellCasting.about_caster(spell) or not shape.is_empty()
		view["most_targets"] = maxi(1, ceili(spell.target_load)) if shape.is_empty() else 1
		in_reach = spell_targets(phrase, shape)
		# Try it on someone in reach, or on any opponent just to read its numbers.
		if bool(view["needs_target"]):
			aimed.append(in_reach[0] if not in_reach.is_empty() else (opponents(actor)[0] if spell.hostile else actor))
	var tried: SpellCast = SpellCasting.prepare(actor, phrase, aimed, shape)
	if actor.has_condition("silenced"):
		tried.problems.append("%s is silenced." % actor.display_name())
	if spell != null:
		if not shape.is_empty():
			lines.append("%s: %s." % [(SpellshapeModifier.shapes()[shape] as Dictionary)["name"], (SpellshapeModifier.shapes()[shape] as Dictionary)["description"]])
		var cost: String = "Costs %d mana" % tried.mana_cost
		var upkeep: int = LastingSpell.create(tried).upkeep
		if upkeep > 0 and tried.effects.any(func(effect: SpellEffect) -> bool: return effect.kind == "protection" or effect.kind == "binding"):
			cost += ", then %d each turn to keep it up" % upkeep
		lines.append(cost + ".")
		for effect: SpellEffect in tried.effects:
			lines.append(_effect_line(effect))
			if effect.kind == "binding" or effect.resisted:
				var resist: PackedStringArray = PackedStringArray()
				for each: BattleUnit in in_reach:
					if effect.power < SpellCasting.resistance(each, "binding" if effect.kind == "binding" else "other", spell.inside_body):
						resist.append(each.display_name())
				if not resist.is_empty():
					lines.append("Too weak for: %s." % ", ".join(resist))
		if bool(view["needs_target"]) and int(view["most_targets"]) > 1:
			lines.append("Up to %d targets." % int(view["most_targets"]))
		if bool(view["needs_target"]) and in_reach.is_empty() and tried.is_ready():
			tried.problems.append("Nobody it can be cast on is in reach: move first.")
	if not tried.problems.is_empty():
		lines = tried.problems + lines
	view["lines"] = lines
	view["ready"] = tried.is_ready()
	return view


func _effect_line(effect: SpellEffect) -> String:
	match effect.kind:
		"healing":
			return "Heals up to %d HP." % StatFormulas.round_half_even(effect.power)
		"protection":
			return "A barrier that absorbs %.0f damage." % effect.power
		"binding":
			return "A binding of strength %.0f: no moving, attacking or fleeing." % effect.power
	return "About %.0f magic damage, before defences." % effect.power


func _spell_reach(delivery: String) -> int:
	match delivery:
		"self":
			return 0
		"touch":
			return 1
	return _data().int_value(GRID, "SPELL_RANGE")


## Cast a True Word spell by speaking [param phrase] at the targets (none means yourself, for a
## spell that harms nobody). Spells reach SPELL_RANGE with line of sight, a touch the next tile.
## They can't be dodged, blocked or parried. Costs mana and the action.
func cast(phrase: String, target_keys: Array[String] = [], shape: String = "") -> ActionResult:
	var problem: String = _actor_problem()
	if not problem.is_empty():
		return ActionResult.failure(problem)
	var actor: BattleUnit = current()
	var spell_cast: SpellCast = preview_cast(phrase, target_keys, shape)
	var lasting: LastingSpell = LastingSpell.create(spell_cast) if spell_cast.spell != null else null
	var result_: ActionResult = SpellCasting.resolve(spell_cast, _apply_spell_effect.bind(actor, lasting))
	if not result_.ok:
		return result_
	if not lasting.holds.is_empty():
		lasting_spells.append(lasting)
	_drop_empty_spells()
	var total: int = 0
	var parts: PackedStringArray = PackedStringArray()
	for effect: SpellEffect in spell_cast.effects:
		total += effect.amount
		if effect.resisted:
			parts.append("%s resists" % effect.target.display_name())
		elif not effect.note.is_empty():
			parts.append(effect.note)
	parts.append_array(spell_cast.notes)
	for target: BattleUnit in spell_cast.targets:
		if not target.is_alive():
			parts.append("%s falls" % target.display_name())
	var shaped: String = " as a %s" % str((SpellshapeModifier.shapes()[shape] as Dictionary)["name"]).to_lower() if not shape.is_empty() else ""
	var text: String = "%s casts \"%s\"%s: %s" % [actor.display_name(), phrase, shaped, "; ".join(parts)]
	_note(actor, "cast")
	var first: BattleUnit = spell_cast.targets[0] if spell_cast.targets.size() == 1 else null
	return _finish(_record("cast", actor, first, total, false, text, {"mana": spell_cast.mana_cost}))


## Do one spell effect to its target.
func _apply_spell_effect(effect: SpellEffect, caster: BattleUnit, lasting: LastingSpell) -> void:
	var target: BattleUnit = effect.target
	if not target.is_alive():
		return  # an earlier effect of this spell felled it
	match effect.kind:
		"damage", "destruction":
			var hit: Array = _apply_damage(target, effect.power, "magical", caster)
			effect.amount = int(hit[0])
			effect.applied = true
			effect.note = "%s takes %d" % [target.display_name(), effect.amount]
			if int(hit[1]) > 0:
				effect.note += " (a barrier absorbs %d)" % int(hit[1])
		"healing":
			effect.amount = target.heal(StatFormulas.round_half_even(effect.power))
			effect.applied = true
			effect.note = "%s recovers %d HP" % [target.display_name(), effect.amount]
		"protection":
			_hold(effect, "barrier", lasting)
		"binding":
			_hold(effect, "binding", lasting)


## Put a barrier or binding on a target. They don't stack: the stronger one stays.
func _hold(effect: SpellEffect, kind: String, lasting: LastingSpell) -> void:
	var target: BattleUnit = effect.target
	if effect.power <= float(target.get(kind)):
		effect.note = "%s already has a stronger %s" % [target.display_name(), kind]
		return
	for older: LastingSpell in lasting_spells:
		older.release(target, kind)
	lasting.release(target, kind)
	target.set(kind, effect.power)
	lasting.holds.append([target, kind])
	effect.applied = true
	effect.note = ("%s gains a barrier (%.0f)" if kind == "barrier" else "%s is bound (%.0f)") % [target.display_name(), effect.power]


## Forget lasting spells with nothing left to hold.
func _drop_empty_spells() -> void:
	for lasting: LastingSpell in lasting_spells:
		lasting.drop_broken()
	lasting_spells = lasting_spells.filter(func(lasting: LastingSpell) -> bool: return not lasting.holds.is_empty())


## Put a damage-over-time effect (bleed, burn or poison) on [param target_key]. Not an action:
## no turn passes. A repeat keeps the stronger damage and the longer time; they don't stack.
func afflict(target_key: String, kind: String, damage: int, rounds: int = -1, source_key: String = "") -> ActionResult:
	var rules: Dictionary = _data().dict_value(BATTLE, "AFFLICTION_RULES")
	if not rules.has(kind):
		return ActionResult.failure("\"%s\" isn't an affliction; use bleed, burn or poison." % kind)
	var victim: BattleUnit = fighter(target_key)
	if victim == null or not victim.is_active():
		return ActionResult.failure("%s isn't in the fight." % target_key)
	var turns: int = int((rules[kind] as Dictionary)["rounds"]) if rounds < 0 else rounds
	if damage < 1 or turns < 1:
		return ActionResult.failure("An affliction needs at least 1 damage and 1 round.")
	var existing: Dictionary = victim.afflictions.get(kind, {}) as Dictionary
	if existing.is_empty():
		victim.afflictions[kind] = {"damage": damage, "rounds_left": turns, "source": source_key}
	else:
		existing["damage"] = maxi(int(existing["damage"]), damage)
		existing["rounds_left"] = maxi(int(existing["rounds_left"]), turns)
		if not source_key.is_empty():
			existing["source"] = source_key
	return ActionResult.success("", {"affliction": victim.afflictions[kind]})


# ----- one weapon strike -----


func _opponent(actor: BattleUnit, target_key: String) -> BattleUnit:
	var target: BattleUnit = fighter(target_key)
	if target == null or target.side == actor.side or not target.is_active():
		return null
	return target


func _strike_target_problem(actor: BattleUnit, defender: BattleUnit, target_key: String) -> String:
	if defender == null:
		var named: BattleUnit = fighter(target_key)
		if named != null and named.side == actor.side:
			return "%s can't attack an ally." % actor.display_name()
		return "%s isn't an opponent in the fight." % target_key
	if not can_see(actor, defender):
		return "%s can't see %s." % [actor.display_name(), defender.display_name()]
	return weapon_reach_problem(actor, defender)


## One weapon strike: dodge, damage and crit roll, passives, defending, a guard taking the hit,
## shield block or parry, barrier and mitigation, afflictions, on-hit passives and thorns.
## Options: multiplier, is_skill, damage_stat, damage_type, dodgeable, blockable, crit_bonus,
## verb, area (part of an area attack or an ultimate: nobody can step in or turn it aside),
## reaction (this strike is itself a reaction, so nothing answers it).
## Returns {dealt, critical, text, details}.
func _strike(actor: BattleUnit, defender: BattleUnit, options: Dictionary = {}) -> Dictionary:
	var verb: String = str(options.get("verb", ""))
	var area: bool = bool(options.get("area", false))
	var reaction: bool = bool(options.get("reaction", false))
	var guardian: BattleUnit = _guardian_of(defender) if not area else null
	var counter: BattleUnit = BattleAbilities.countering(self, guardian if guardian != null else defender) if not area and not reaction else null
	if counter != null and counter != defender:
		guardian = counter
	var feinted: bool = defender.has_condition("feinted")
	defender.remove_condition("feinted")
	if bool(options.get("dodgeable", true)) and not feinted:
		var dodge: float = BattleRules.dodge_chance(defender, actor)
		if Presence.felt_by(self, actor, "intimidate") != null and not defender.is_bound():
			dodge += Presence.rule("intimidate", "percent")
		if guardian == null and rng.next_float() * 100.0 < dodge:
			var aimed: String = verb + " at" if not verb.is_empty() else "attacks"
			return {"dealt": 0, "critical": false, "details": {"dodged": true},
				"text": "%s %s %s, but %s dodges (%.0f%% chance)" % [actor.display_name(), aimed,
					defender.display_name(), defender.display_name(), dodge]}
	var rolled: Array = actor.roll_strike(rng, str(options.get("damage_type", "")), bool(options.get("is_skill", false)),
		str(options.get("damage_stat", "")))
	var amount: float = float(rolled[0])
	var dtype: String = str(rolled[1])
	var critical: bool = rng.next_float() * 100.0 < BattleRules.crit_chance(actor, float(options.get("crit_bonus", 0.0)))
	if critical:
		amount *= BattleRules.crit_multiplier(actor)
	amount *= float(options.get("multiplier", 1.0)) * _enrage_multiplier(actor) * _passive_damage_multiplier(actor, defender)
	if critical:
		amount *= BattleRules.critical_taken_factor(actor, defender)
	if defender.defending:
		amount *= _num("DEFEND_DAMAGE_MULTIPLIER")
	var challenger: BattleUnit = Presence.felt_by(self, actor, "challenge")
	if challenger != null and challenger != defender:
		amount *= 1.0 - Presence.rule("challenge", "percent") / 100.0
	var force: float = amount
	if counter != null:
		amount *= BattleAbilities.counterforce("taken")
	var hit: String = "critically hits" if critical else "hits"
	if not verb.is_empty():
		hit = "%s%s and hits" % [verb, " (critical)" if critical else ""]
	var blockable: bool = bool(options.get("blockable", true)) and not feinted
	var details: Dictionary = {}
	var dealt: int
	var text: String
	var victim: BattleUnit = defender
	if guardian != null:
		victim = guardian
		guardian.guarding = ""
		var blocked_by_guard: bool = blockable and _roll_block(guardian)
		dealt = int(_apply_damage(guardian, amount * (_num("BLOCK_DAMAGE_MULTIPLIER") if blocked_by_guard else 1.0), dtype, actor)[0])
		text = "%s %s %s, but %s guards them and takes %d" % [actor.display_name(), hit, defender.display_name(), guardian.display_name(), dealt]
		if blocked_by_guard:
			text += " (blocked with a shield)"
			details["blocked"] = true
		details["guarded_by"] = guardian.key
		if not guardian.is_alive():
			text += "; %s falls" % guardian.display_name()
	else:
		var blocked: bool = blockable and _roll_block(defender)
		var parried: bool = blockable and not blocked and _roll_parry(defender)
		if blocked:
			amount *= _num("BLOCK_DAMAGE_MULTIPLIER")
			details["blocked"] = true
		if parried:
			amount *= _num("PARRY_DAMAGE_MULTIPLIER")
			details["parried"] = true
		var applied: Array = _apply_damage(defender, amount, dtype, actor)
		dealt = int(applied[0])
		text = "%s %s %s for %d" % [actor.display_name(), hit, defender.display_name(), dealt]
		if blocked:
			text += " (%s blocks with a shield)" % defender.display_name()
		if parried:
			text += " (%s parries)" % defender.display_name()
		if int(applied[1]) > 0:
			text += " (%d absorbed by a barrier%s)" % [int(applied[1]), ", which breaks" if defender.barrier <= 0.0 else ""]
		if not defender.is_alive():
			text += "; %s falls" % defender.display_name()
	text += _afflict_on_hit(actor, victim, dealt, dtype, critical)
	text += _passive_on_hit(actor, victim, dealt)
	text += _thorns(victim, actor, dealt)
	if counter != null and counter.is_alive():
		text += BattleAbilities.redirect(self, counter, actor, force, dtype, not bool(options.get("blockable", true)) or is_heavy_hit(victim, dealt))
	if not reaction and victim.has_condition("counter_guard") and victim.is_alive() and actor.is_alive() and distance(victim, actor) <= 1:
		var answer: Dictionary = _strike(victim, actor, {"multiplier": victim.condition_value("counter_guard") / 100.0, "reaction": true, "verb": "strikes back"})
		text += "; " + str(answer["text"])
	return {"dealt": dealt, "critical": critical, "text": text, "details": details}


## The ally guarding [param defender] right now, or null.
func _guardian_of(defender: BattleUnit) -> BattleUnit:
	for other: BattleUnit in units:
		if other.guarding == defender.key and other.is_active() and other != defender:
			return other
	return null


func _roll_block(defender: BattleUnit) -> bool:
	var chance: float = BattleRules.block_chance(defender)
	return chance > 0.0 and rng.next_float() * 100.0 < chance


func _roll_parry(defender: BattleUnit) -> bool:
	var chance: float = BattleRules.parry_chance(defender)
	return chance > 0.0 and rng.next_float() * 100.0 < chance


## A Boss below BOSS_ENRAGE_BELOW of its HP is enraged and hits harder (announced once).
func _enrage_multiplier(actor: BattleUnit) -> float:
	if actor.rank() != "Boss" or not actor.is_alive() or actor.hp_ratio() >= _num("BOSS_ENRAGE_BELOW"):
		return 1.0
	if not actor.enraged:
		actor.enraged = true
		_record("enrage", actor, null, 0, false, "%s is enraged (+%.0f%% damage)" % [actor.display_name(),
			(_num("BOSS_ENRAGE_MULTIPLIER") - 1.0) * 100.0])
	return _num("BOSS_ENRAGE_MULTIPLIER")


## Weapon damage passives and perks: Weapon Training, Rage, Battle Hymn on the actor's side,
## Giant-Slayer (against Elites and Bosses) and Opportunist (against afflicted or dazed targets).
func _passive_damage_multiplier(actor: BattleUnit, defender: BattleUnit) -> float:
	var bonus: float = actor.combat_bonus("weapon_damage")
	var rage: float = actor.combat_bonus("rage_damage")
	if rage != 0.0 and actor.hp_ratio() < ClassPathCatalog.rage_below():
		bonus += rage
	var hymn: float = 0.0
	for ally: BattleUnit in allies(actor):
		hymn = maxf(hymn, ally.passive_value("party_damage"))
	bonus += hymn + actor.condition_value("inspired")
	if Presence.felt_by(self, actor, "command") != null:
		bonus += Presence.rule("command", "percent")
	if defender != null:
		if defender.rank() == "Elite" or defender.rank() == "Boss":
			bonus += actor.gear_value("vs_elite")
		if not defender.afflictions.is_empty() or defender.stunned:
			bonus += actor.gear_value("vs_afflicted")
	return 1.0 + bonus / 100.0


## Apply a hit: an exposed target takes more, Aegis and Warding Bond take less, a barrier soaks
## it up first, then armour and the rest. Returns [HP lost, absorbed by a barrier].
func _apply_damage(target: BattleUnit, amount: float, dtype: String, attacker: BattleUnit) -> Array:
	var total: float = amount
	if target.exposed_percent > 0.0 and target.exposed_until >= round_number:
		total *= 1.0 + target.exposed_percent / 100.0
	var ward: float = target.combat_bonus("damage_taken")
	var best_ward: float = 0.0
	for ally: BattleUnit in allies(target):
		best_ward = maxf(best_ward, ally.passive_value("party_ward"))
	ward += best_ward
	total *= maxf(0.0, 1.0 - minf(BattleRules._perk_cap("damage_taken"), ward) / 100.0)
	total *= 1.0 - target.condition_value("braced") / 100.0
	if Presence.felt_by(self, target, "rally") != null:
		total *= 1.0 - Presence.rule("rally", "percent") / 100.0
	var absorbed: float = 0.0
	if target.barrier > 0.0:
		absorbed = minf(target.barrier, total)
		target.barrier -= absorbed
		total -= absorbed
	var lost: int = target.receive_damage(total, dtype) if total > 0.0 else 0
	_surge_from_damage(target, attacker, lost)
	if is_heavy_hit(target, lost):
		BattleAbilities.break_flow(self, target)
	return [lost, StatFormulas.round_half_even(absorbed)]


## Afflictions a landed hit causes: a critical physical hit bleeds, a critical magical one burns,
## Rogues (and Envenomed Blades, and sometimes Venomous gear) poison.
func _afflict_on_hit(attacker: BattleUnit, victim: BattleUnit, dealt: int, dtype: String, critical: bool) -> String:
	if dealt <= 0 or not victim.is_active():
		return ""
	var kinds: PackedStringArray = PackedStringArray()
	var by_type: Dictionary = _data().dict_value(BATTLE, "CRITICAL_AFFLICTION_BY_DAMAGE_TYPE")
	if critical and by_type.has(dtype):
		kinds.append(str(by_type[dtype]))
	var on_hit: String = str(_data().dict_value(BATTLE, "ENEMY_TYPE_ON_HIT_AFFLICTION").get(attacker.enemy_type(), ""))
	if attacker.passive_value("poison_on_hit") != 0.0:
		on_hit = "poison"
	var venom: float = attacker.gear_value("poison_chance")
	if venom != 0.0 and on_hit.is_empty() and rng.next_float() * 100.0 < venom:
		on_hit = "poison"
	if not on_hit.is_empty() and not kinds.has(on_hit):
		kinds.append(on_hit)
	var rules: Dictionary = _data().dict_value(BATTLE, "AFFLICTION_RULES")
	var verbs: Dictionary = {"bleed": "bleeds", "burn": "burns", "poison": "is poisoned"}
	var text: String = ""
	for kind: String in kinds:
		afflict(victim.key, kind, maxi(1, ceili(dealt * float((rules[kind] as Dictionary)["percent"]) / 100.0)), -1, attacker.key)
		text += "; %s %s" % [victim.display_name(), verbs.get(kind, kind)]
	return text


## Passives and perks that trigger when a weapon hit lands: Staggering (daze), Hex, Spellstrike
## (mana), Blood Rite (drain) and Soul Harvest (heal on a kill).
func _passive_on_hit(actor: BattleUnit, victim: BattleUnit, dealt: int) -> String:
	if dealt <= 0 or not actor.is_alive():
		return ""
	var text: String = ""
	var daze: float = actor.combat_bonus("daze_chance")
	if daze != 0.0 and victim.is_active() and rng.next_float() * 100.0 < daze:
		victim.stunned = true
		text += "; %s is dazed" % victim.display_name()
	var hex: float = actor.combat_bonus("hex")
	if hex != 0.0 and victim.is_active() and (victim.exposed_until < round_number or victim.exposed_percent < hex):
		victim.exposed_percent = hex
		victim.exposed_until = round_number + 1
		text += "; %s is hexed (+%.0f%% damage taken)" % [victim.display_name(), hex]
	var mana_percent: float = actor.combat_bonus("mana_on_hit")
	if mana_percent != 0.0:
		var gained_mana: int = actor.restore_mana(ceili(actor.max_mana() * mana_percent / 100.0))
		if gained_mana > 0:
			text += "; %s draws %d mana" % [actor.display_name(), gained_mana]
	var drain: float = actor.combat_bonus("drain")
	if drain != 0.0:
		var drained: int = actor.heal(ceili(dealt * drain / 100.0))
		if drained > 0:
			text += "; %s drains %d HP" % [actor.display_name(), drained]
	var kill_heal: float = actor.combat_bonus("kill_heal")
	if kill_heal != 0.0 and not victim.is_alive():
		var harvested: int = actor.heal(ceili(actor.max_hp() * kill_heal / 100.0))
		if harvested > 0:
			text += "; %s harvests %d HP" % [actor.display_name(), harvested]
	return text


## Thorns: the victim reflects part of the damage it took straight to the attacker's HP.
func _thorns(victim: BattleUnit, attacker: BattleUnit, dealt: int) -> String:
	var reflect: float = victim.combat_bonus("thorns")
	if reflect <= 0.0 or dealt <= 0 or not attacker.is_alive():
		return ""
	var lost: int = attacker.lose_hp(maxi(1, ceili(dealt * reflect / 100.0)))
	var text: String = "; thorns deal %d to %s" % [lost, attacker.display_name()]
	if not attacker.is_alive():
		text += "; %s falls" % attacker.display_name()
	return text


func _cure_all(of: BattleUnit, lead: String) -> String:
	if of.afflictions.is_empty():
		return ""
	var kinds: Array = of.afflictions.keys()
	kinds.sort()
	of.afflictions.clear()
	return lead + ", ".join(PackedStringArray(kinds))


func _find_skill(of: BattleUnit, skill_name: String) -> SkillState:
	var wanted: String = skill_name.strip_edges().to_lower()
	for skill: SkillState in of.skills():
		if skill.name.to_lower() == wanted and not Techniques.skill_move(skill).is_empty():
			return skill
	return null


# ----- turns and rounds -----


func _record(action: String, actor: BattleUnit, target: BattleUnit, amount: int, critical: bool, text: String,
		details: Dictionary = {}) -> Dictionary:
	var event: Dictionary = {
		"round": round_number, "actor": actor.key if actor != null else "", "action": action,
		"target": target.key if target != null else "", "amount": amount, "critical": critical,
		"text": text, "details": details,
	}
	events.append(event)
	event_logged.emit(event)
	return event


## After an action: clear the fallen off the map, then pass the turn on.
func _finish(event: Dictionary) -> ActionResult:
	_end_turn()
	return ActionResult.success(str(event["text"]), {"event": event})


func _clear_fallen() -> void:
	for lasting: LastingSpell in lasting_spells:
		if not lasting.caster.is_active():
			lasting.end()
	_drop_empty_spells()
	_drop_broken_telegraphs()
	for each: BattleUnit in units:
		if not each.is_alive() and map.has_occupant(each.key):
			map.remove(each.key)
			for ally: BattleUnit in allies(each):
				gain_surge(ally, _surge_rule("ALLY_FALLS"))


func _end_turn() -> void:
	last_beat = {"key": order[turn_index].key, "category": this_beat} if not this_beat.is_empty() else {}
	order[turn_index].tick_conditions("end")
	_clear_fallen()
	if turn != null:
		turn.end_turn()
	_check_outcome()
	if is_over():
		return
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
		if order[turn_index].is_active():
			return
	_check_outcome()


## Start the current fighter's turn: guards and defending end, afflictions tick, passives
## restore, and a stunned fighter loses the turn.
func _begin_turn() -> void:
	while not is_over():
		var actor: BattleUnit = order[turn_index]
		actor.defending = false
		actor.guarding = ""
		actor.used_this_turn.clear()
		this_beat = ""
		actor.tick_conditions("start")
		if actor.resource != null:
			actor.resource.on_turn_start()
		if actor.turns_started > 0:
			_tick_true_words(actor)
		actor.turns_started += 1
		_tick_afflictions(actor)
		_clear_fallen()
		if actor.is_active():
			_land_telegraph(actor)
			_clear_fallen()
			_check_outcome()
			if is_over():
				return
		if not actor.is_active():
			_check_outcome()
			if is_over():
				return
			_advance_index()
			continue
		_passive_turn_restore(actor)
		if actor.stunned:
			actor.stunned = false
			last_beat = {}
			BattleAbilities.break_flow(self, actor)
			actor.tick_conditions("end")
			_record("stunned", actor, null, 0, false, "%s is dazed and loses the turn" % actor.display_name())
			_advance_index()
			continue
		turn = HexTurn.begin(actor.key, BattleRules.speed(actor))
		_record("turn", actor, null, 0, false, "%s's turn" % actor.display_name())
		return


## The caster's lasting spells, at the start of its turn: pay their upkeep or lose them, then
## count down a round.
func _tick_true_words(caster: BattleUnit) -> void:
	_drop_empty_spells()
	for lasting: LastingSpell in lasting_spells:
		if lasting.caster != caster:
			continue
		var why: String = ""
		if caster.mana() < lasting.upkeep:
			why = "%s can't pay its upkeep" % caster.display_name()
		else:
			caster.spend_mana(lasting.upkeep)
			if lasting.rounds_left == 1:
				why = "its time is up"
			lasting.rounds_left = maxi(0, lasting.rounds_left - 1)
		if not why.is_empty():
			lasting.end()
			_record("expire", caster, null, 0, false, "\"%s\" ends: %s" % [lasting.phrase, why])
	_drop_empty_spells()


## Each affliction deals its damage straight to HP, then counts down a turn.
func _tick_afflictions(of: BattleUnit) -> void:
	var resist: float = of.combat_bonus("affliction_resist")
	var kinds: Array = of.afflictions.keys()
	kinds.sort()
	for kind: Variant in kinds:
		if not of.is_alive():
			break
		var affliction: Dictionary = of.afflictions[kind] as Dictionary
		var damage: int = int(affliction["damage"])
		if resist != 0.0:
			damage = maxi(1, ceili(damage * (1.0 - resist / 100.0)))
		var taken: int = of.lose_hp(damage)
		affliction["rounds_left"] = int(affliction["rounds_left"]) - 1
		var text: String = "%s suffers %d from %s" % [of.display_name(), taken, kind]
		if not of.is_alive():
			text += "; %s falls" % of.display_name()
		elif int(affliction["rounds_left"]) <= 0:
			text += "; the %s wears off" % kind
		_record("affliction", null, of, taken, false, text, {"kind": kind})
		if int(affliction["rounds_left"]) <= 0:
			of.afflictions.erase(kind)


## Blessed, Wild Resilience, Spirit Tide and Arcane Reservoir restore HP or mana each turn.
func _passive_turn_restore(of: BattleUnit) -> void:
	var hp_percent: float = of.combat_bonus("turn_hp")
	var mana_percent: float = of.combat_bonus("turn_mana")
	if hp_percent == 0.0 and mana_percent == 0.0:
		return
	var hp_gain: int = of.heal(ceili(of.max_hp() * hp_percent / 100.0)) if hp_percent != 0.0 else 0
	var mana_gain: int = of.restore_mana(ceili(of.max_mana() * mana_percent / 100.0)) if mana_percent != 0.0 else 0
	if hp_gain > 0 or mana_gain > 0:
		var parts: PackedStringArray = PackedStringArray()
		if hp_gain > 0:
			parts.append("%d HP" % hp_gain)
		if mana_gain > 0:
			parts.append("%d mana" % mana_gain)
		_record("passive", of, null, hp_gain, false, "%s recovers %s" % [of.display_name(), " and ".join(parts)])


## End of a round: heroes regenerate (HP5/MP5 once per round, fractions carried).
func _end_round() -> void:
	var ticks: float = _data().float_value("rpg/regeneration", "COMBAT_REGEN_TICKS_PER_ROUND")
	for each: BattleUnit in units:
		if not each.is_active() or not each.is_character():
			continue
		var hp_gain: int = _regen(each, "hp", each.character().hp5() * ticks, each.max_hp())
		var mana_gain: int = _regen(each, "mana", each.character().mp5() * ticks, each.max_mana())
		if hp_gain > 0 or mana_gain > 0:
			_record("regenerate", each, null, hp_gain, false, "%s regenerates %d HP, %d mana" % [each.display_name(), hp_gain, mana_gain])
	for each: BattleUnit in units:
		each.reactions_used = 0
		if each.resource != null:
			each.resource.on_round_end()
	_record("round", null, null, 0, false, "Round %d ends" % round_number)
	round_number += 1
	_check_outcome()


func _regen(of: BattleUnit, field: String, gain: float, cap: int) -> int:
	var before: int = int(of.unit.get(field))
	if before >= cap:
		of.regen_carry[field] = 0.0
		return 0
	var total: float = float(of.regen_carry.get(field, 0.0)) + maxf(0.0, gain)
	var whole: int = floori(total + 1e-9)
	of.regen_carry[field] = total - whole
	of.unit.set(field, mini(cap, before + whole))
	return int(of.unit.get(field)) - before


func _check_outcome() -> void:
	if is_over():
		return
	var party_active: bool = false
	var foes_active: bool = false
	var party_fled: bool = false
	for each: BattleUnit in units:
		if each.side == SIDE_PARTY:
			party_active = party_active or each.is_active()
			party_fled = party_fled or (each.fled and each.is_alive())
		else:
			foes_active = foes_active or each.is_active()
	if party_active and not foes_active:
		outcome = OUTCOME_VICTORY
	elif not party_active:
		outcome = OUTCOME_ESCAPED if party_fled else OUTCOME_DEFEAT
	if not is_over():
		return
	turn = null
	if outcome == OUTCOME_VICTORY and award_experience:
		_award_experience()
	if outcome == OUTCOME_VICTORY and award_loot:
		_award_loot()
	_note_injuries()
	_record("end", null, null, 0, false, "The battle ends: %s" % outcome)


# ----- rewards -----


## Party heroes still standing (they take XP and loot).
func _receivers() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for each: BattleUnit in units:
		if each.side == SIDE_PARTY and each.is_active() and each.is_character():
			result.append(each)
	return result


func _defeated_foes() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for each: BattleUnit in units:
		if each.side == SIDE_FOES and not each.is_alive():
			result.append(each)
	return result


## Each defeated foe's XP (by its level and rank, against each hero's level) is shared among
## the heroes still standing; Scholar's gear adds to it.
func _award_experience() -> void:
	var receivers: Array[BattleUnit] = _receivers()
	var defeated: Array[BattleUnit] = _defeated_foes()
	if receivers.is_empty() or defeated.is_empty():
		return
	for hero: BattleUnit in receivers:
		var total: int = 0
		for foe: BattleUnit in defeated:
			total += Progression.enemy_experience(foe.level(), foe.rank() if not foe.rank().is_empty() else "Standard", hero.level())
		var share: int = maxi(1, ceili(float(total) / receivers.size() * (1.0 + hero.gear_value("xp_gain") / 100.0)))
		var result: ActionResult = hero.character().gain_experience(share)
		experience_awards[hero.key] = share
		var text: String = "%s gains %d XP" % [hero.display_name(), share]
		if int(result.details.get("levels_gained", 0)) > 0:
			text += " and reaches level %d" % int(result.details["level"])
		_record("experience", null, hero, share, false, text)


## The defeated foes drop consumables, dealt round-robin to the heroes still standing.
func _award_loot() -> void:
	var receivers: Array[BattleUnit] = _receivers()
	var defeated: Array[BattleUnit] = _defeated_foes()
	if receivers.is_empty() or defeated.is_empty():
		return
	var loot_rng: GameRng = GameRng.from_seed(rng.roll_int(0, 0x7FFFFFFF))
	var foes: Array = []
	for foe: BattleUnit in defeated:
		foes.append(foe.unit)
	var shares: Array[Loot.LootDrop] = Loot.distribute(foes, receivers.size(), loot_rng)
	for index: int in range(receivers.size()):
		var drop: Loot.LootDrop = shares[index]
		if drop.is_empty():
			continue
		Loot.grant(receivers[index].character(), drop)
		loot_awards[receivers[index].key] = drop
		_record("loot", null, receivers[index], 0, false, "%s loots %s" % [receivers[index].display_name(), drop.describe()])


## Heroes left at 0 HP when the battle ends are injured (Champion wounds hook onto this later).
func _note_injuries() -> void:
	for each: BattleUnit in units:
		if each.side == SIDE_PARTY and not each.is_alive():
			injured.append(each.key)
			_record("injury", null, each, 0, false, "%s is injured" % each.display_name())


## The battle's result for the game: outcome, XP, loot descriptions and injuries.
func result() -> Dictionary:
	var loot: Dictionary = {}
	for key: Variant in loot_awards:
		loot[key] = (loot_awards[key] as Loot.LootDrop).describe()
	return {"outcome": outcome, "rounds": round_number, "experience": experience_awards.duplicate(),
		"loot": loot, "injured": injured.duplicate()}
