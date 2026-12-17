class_name BattleUnit
extends RefCounted
## One fighter in a party battle: a [CharacterState] (hero) or an [EnemyState], plus everything
## the battle tracks about it (side, turn order, cooldowns, afflictions...). The battle talks to
## the fighter only through this, so heroes and enemies work the same way.
##
## Ported from the Python battle.py Combatant, with the damage helpers Character and Enemy had.
## True Word spells set barrier and binding ([LastingSpell] says for how long); invisible waits
## for the unique effects.

const BATTLE: String = "rpg/battle"

## Map id and battle id: the character_id or enemy_id (or name), made unique.
var key: String = ""
## The CharacterState or EnemyState.
var unit: Object
## "party" or "foes".
var side: String = ""
var initiative: float = 0.0
## A seeded number that settles a tie in turn order after Agility and Sense.
var tiebreak: float = 0.0
var defending: bool = false
var fled: bool = false
var controlled_by_ai: bool = false
var turns_started: int = 0
## Key of the ally this unit guards until its next turn (it takes the first weapon attack on it).
var guarding: String = ""
## Technique name or "skill:<name>" -> the first round it can be used again.
var cooldowns: Dictionary = {}
## kind -> {"damage": int, "rounds_left": int, "source": key}: bleed, burn or poison.
var afflictions: Dictionary = {}
## Expose Weakness or Hex: takes this much more damage, in percent, through round exposed_until.
var exposed_percent: float = 0.0
var exposed_until: int = 0
## A Boss below half HP (announced once).
var enraged: bool = false
## Loses its next turn (dazed, or a True Word stun later).
var stunned: bool = false
## A True Word barrier that soaks up damage before HP.
var barrier: float = 0.0
## The strength of a True Word binding holding this unit; above 0 it is bound.
var binding: float = 0.0
## True Words hook: opponents can't target an invisible unit.
var invisible: bool = false
## The once-per-battle Last Stand gear perk has fired.
var last_stand_used: bool = false
## Fractions of regenerated HP and mana carried between rounds.
var regen_carry: Dictionary = {"hp": 0.0, "mana": 0.0}
## A standing order ([UnitOrders]): {} for none (you or the AI decide), or {"kind": hold, guard,
## target or kite, ...}.
var order: Dictionary = {}
## Fills during the battle and pays for the Path Ultimate (100) and the Class Ultimate (200).
var surge: float = 0.0
## Reactions used this round.
var reactions_used: int = 0
## The Exotic's resource, or null.
var resource: ExoticResource
## Temporary effects: kind -> {"turns": int, "ends": "end" or "start" of this unit's turn,
## "value": float, "source": key}. See [method add_condition].
var conditions: Dictionary = {}
## Ability id -> times used this battle (ultimates).
var uses: Dictionary = {}
## Abilities used this turn (maneuvers and Presence).
var used_this_turn: PackedStringArray = PackedStringArray()
## The category of this fighter's last action, for Flow.
var last_category: String = ""


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func create(key_: String, unit_: Object, side_: String, ai: bool = false) -> BattleUnit:
	var result: BattleUnit = BattleUnit.new()
	result.key = key_
	result.unit = unit_
	result.side = side_
	result.controlled_by_ai = ai
	if unit_ is CharacterState:
		result.resource = ExoticResource.create((unit_ as CharacterState).class_path.exotic_id())
	return result


# ----- who it is -----


func is_character() -> bool:
	return unit is CharacterState


func character() -> CharacterState:
	return unit as CharacterState


func enemy() -> EnemyState:
	return unit as EnemyState


func display_name() -> String:
	return str(unit.get("name"))


func level() -> int:
	return int(unit.get("level"))


## The class id (heroes only; enemies have none).
func class_id() -> String:
	return character().class_path.class_id() if is_character() else ""


## What to call a hero's class on screen: the class name, or the origin before they have one.
func class_label() -> String:
	return character().class_path.label() if is_character() else ""


## The enemy type (Soldier, Brute...), or "" for a hero.
func enemy_type() -> String:
	return enemy().enemy_type if not is_character() else ""


## The enemy rank (Minion, Standard, Elite, Boss), or "" for a hero.
func rank() -> String:
	return enemy().rank if not is_character() else ""


# ----- health -----


func hp() -> int:
	return int(unit.get("hp"))


func max_hp() -> int:
	return int(unit.call("max_hp"))


func mana() -> int:
	return int(unit.get("mana"))


func max_mana() -> int:
	return int(unit.call("max_mana"))


func hp_ratio() -> float:
	return float(hp()) / float(maxi(1, max_hp()))


func is_alive() -> bool:
	return hp() > 0


## Still in the fight: alive and not fled.
func is_active() -> bool:
	return is_alive() and not fled


func is_bound() -> bool:
	return binding > 0.0


# ----- temporary effects -----


## Put a temporary effect on this unit for [param turns] of its own turns. It runs out at the end
## of the last one, or with [param ends] "start" as that turn begins (so 1 means "until its next
## turn"). A repeat keeps the longer time and the higher value. Kinds the battle knows:
## root (can't move), slow and swift (speed -/+ value), braced (takes value% less damage),
## feinted (its next hit taken can't be dodged, blocked or parried), silenced (nothing that costs
## mana), undying (can't fall below 1 HP), sure_footed (moving draws no opportunity attacks),
## inspired (deals value% more weapon damage), counter_guard (strikes back for value% of a strike),
## hundred_techniques (every maneuver once a turn).
func add_condition(kind: String, turns: int, value: float = 0.0, ends: String = "end", source: String = "") -> void:
	var old: Dictionary = conditions.get(kind, {}) as Dictionary
	conditions[kind] = {"turns": maxi(turns, int(old.get("turns", 0))), "ends": ends,
		"value": maxf(value, float(old.get("value", 0.0))), "source": source}


func has_condition(kind: String) -> bool:
	return conditions.has(kind)


func condition_value(kind: String) -> float:
	return float((conditions.get(kind, {}) as Dictionary).get("value", 0.0))


func remove_condition(kind: String) -> void:
	conditions.erase(kind)


## Count down the effects that run out at this [param moment] ("start" or "end") of its turn.
func tick_conditions(moment: String) -> void:
	for kind: Variant in conditions.keys():
		var entry: Dictionary = conditions[kind] as Dictionary
		if str(entry["ends"]) != moment:
			continue
		entry["turns"] = int(entry["turns"]) - 1
		if int(entry["turns"]) <= 0:
			conditions.erase(kind)


## Restore up to [param amount] HP (capped at max); returns what was restored.
func heal(amount: int) -> int:
	var before: int = hp()
	unit.set("hp", mini(max_hp(), before + maxi(0, amount)))
	return hp() - before


func restore_mana(amount: int) -> int:
	var before: int = mana()
	unit.set("mana", mini(max_mana(), before + maxi(0, amount)))
	return mana() - before


func spend_mana(amount: int) -> void:
	unit.set("mana", maxi(0, mana() - amount))


## Lose HP straight away, with no mitigation (afflictions, thorns). Returns HP lost. An undying
## unit stops at 1 HP.
func lose_hp(amount: int) -> int:
	var before: int = hp()
	var lowest: int = 1 if has_condition("undying") and before > 0 else 0
	unit.set("hp", maxi(lowest, before - maxi(0, amount)))
	return before - hp()


# ----- stats and gear -----


func stat(stat_name: String) -> int:
	return int(unit.call("total_stat", stat_name))


func worn() -> Array[ItemState]:
	var items: Array[ItemState] = []
	items.assign(unit.call("worn_items") as Array)
	return items


## Class passive plus gear perks for one effect, capped.
func combat_bonus(effect: String) -> float:
	return GearPerks.combat_bonus(worn(), class_id(), effect)


func gear_value(effect: String) -> float:
	return GearPerks.gear_value(worn(), effect)


func passive_value(effect: String) -> float:
	return ClassPathCatalog.passive_value(class_id(), effect)


## The main weapon (two-hander or one-hander), or null.
func weapon() -> ItemState:
	return character().main_weapon() if is_character() else enemy().weapon()


func is_armed() -> bool:
	var main: ItemState = weapon()
	return main != null and main.damage_max > 0


func _equipment() -> Dictionary:
	return character().equipped if is_character() else enemy().equipment


## The shield in the offhand slot, or null.
func shield() -> ItemState:
	var item: ItemState = _equipment().get("offhand") as ItemState
	return item if item != null and item.is_shield else null


static func is_ranged_weapon(item: ItemState) -> bool:
	return item != null and _data().string_list(BATTLE, "RANGED_WEAPON_TYPES").has(item.weapon_type)


## A damaging weapon in hand that is not a bow or crossbow (needed to parry), or null.
func melee_weapon() -> ItemState:
	for weapon_slot: String in ["twohand", "onehand"]:
		var item: ItemState = _equipment().get(weapon_slot) as ItemState
		if item != null and item.damage_max > 0 and not is_ranged_weapon(item):
			return item
	return null


## "ranged" with a bow or crossbow, otherwise "melee" ([HexReach] attack kinds).
func attack_kind() -> String:
	return HexReach.RANGED if is_ranged_weapon(weapon()) else HexReach.MELEE


func consumables() -> Dictionary:
	return character().consumables if is_character() else {}


func skills() -> Array[SkillState]:
	var result: Array[SkillState] = []
	if is_character():
		result.assign(character().skills)
	return result


# ----- damage dealt -----


## A hit's force before the target's defences: Strength (physical) or Intellect (magical), or
## [param damage_stat] for both, plus Mastery on skills and Versatility. Enemies also get their
## rank's damage multiplier.
func outgoing_damage(base_damage: float, damage_type: String, is_skill: bool, damage_stat: String = "") -> float:
	if not is_character():
		return enemy().compute_outgoing_damage(base_damage, damage_type, is_skill)
	var physical: float = float(stat("Strength"))
	var magical: float = float(stat("Intellect"))
	if not damage_stat.is_empty():
		var chosen: String = StatFormulas.normalize_stat_name(damage_stat)
		if StatFormulas.is_primary(chosen):
			physical = float(stat(chosen))
			magical = physical
	var mastery: float = GearPerks.perk_mastery(worn(), float(stat("Mastery")), is_skill)
	return StatFormulas.outgoing_damage(base_damage, damage_type, physical, magical, mastery,
		float(stat("Versatility")), is_skill)


## The equipped weapon's base damage range for an attack of [param damage_type] (a hero's focus
## adds its damage to magical attacks).
func weapon_range(damage_type: String) -> Vector2i:
	if not is_character():
		return enemy().weapon_damage_range()
	var main: ItemState = weapon()
	var low: int = main.damage_min if main != null and main.damage_max > 0 else 0
	var high: int = main.damage_max if main != null and main.damage_max > 0 else 0
	if StatFormulas.normalize_damage_type(damage_type) == "magical":
		var focus: ItemState = character().equipped_focus()
		if focus != null:
			low += focus.damage_min
			high += focus.damage_max
	return Vector2i(maxi(0, low), maxi(0, high))


## Roll one weapon strike's damage before defences: [amount (float), damage type]. Unarmed
## units hit for UNARMED_DAMAGE. [param damage_type] overrides the weapon's type.
func roll_strike(rng: GameRng, damage_type: String = "", is_skill: bool = false, damage_stat: String = "") -> Array:
	var main: ItemState = weapon()
	var armed: bool = is_armed()
	var dtype: String = damage_type
	if dtype.is_empty() and armed and not main.damage_type.is_empty():
		dtype = main.damage_type
	dtype = StatFormulas.normalize_damage_type(dtype if not dtype.is_empty() else "physical")
	var amount: float
	if armed and is_character():
		var span: Vector2i = weapon_range(dtype)
		var base: int = rng.roll_int(span.x, span.y) if span.y > 0 else 0
		var stat_used: String = damage_stat
		if stat_used.is_empty():
			stat_used = main.damage_stat
			if stat_used.is_empty() and dtype == "magical" and character().equipped_focus() != null:
				stat_used = character().equipped_focus().damage_stat
		amount = outgoing_damage(base, dtype, is_skill, stat_used) * StatFormulas.weapon_damage_pacing_multiplier(level())
	elif armed:
		amount = float(enemy().roll_weapon_damage(rng, is_skill))
	else:
		var unarmed: Array = _data().array_value(BATTLE, "UNARMED_DAMAGE")
		amount = outgoing_damage(rng.roll_int(int(unarmed[0]), int(unarmed[1])), dtype, is_skill, damage_stat)
	return [amount, dtype]


# ----- damage taken -----


## Take a hit of [param amount] through armour, Resilience and Versatility, rounded. A Last
## Stand perk can leave the unit at 1 HP once per battle. Returns HP lost.
func receive_damage(amount: float, damage_type: String) -> int:
	var dr_physical: float = float(unit.call("physical_dr"))
	var dr_magic: float = float(unit.call("magic_dr"))
	var vers_in: float = float(unit.call("versatility_in"))
	var reduced: float = StatFormulas.mitigated_amount(maxf(0.0, amount), damage_type, dr_physical, dr_magic, vers_in)
	var damage: int = maxi(0, StatFormulas.round_half_even(reduced))
	var allowed: int = GearPerks.last_stand_damage(worn(), hp(), damage, last_stand_used)
	if allowed < damage:
		last_stand_used = true
	return lose_hp(allowed)


# ----- saving -----


func to_dict() -> Dictionary:
	return {
		"key": key, "side": side, "initiative": initiative, "tiebreak": tiebreak, "defending": defending,
		"fled": fled, "controlled_by_ai": controlled_by_ai, "turns_started": turns_started,
		"guarding": guarding, "cooldowns": cooldowns.duplicate(), "afflictions": afflictions.duplicate(true),
		"exposed_percent": exposed_percent, "exposed_until": exposed_until, "enraged": enraged,
		"stunned": stunned, "barrier": barrier, "binding": binding, "invisible": invisible,
		"last_stand_used": last_stand_used, "regen_carry": regen_carry.duplicate(),
		"surge": surge, "reactions_used": reactions_used, "conditions": conditions.duplicate(true), "uses": uses.duplicate(),
		"used_this_turn": used_this_turn.duplicate(), "last_category": last_category,
		"resource": resource.to_dict() if resource != null else {},
	}


## Rebuild the battle's notes about [param unit_] from [method to_dict] (missing keys keep their
## starting values).
static func from_dict(data: Dictionary, unit_: Object) -> BattleUnit:
	var result: BattleUnit = create(str(data.get("key", "")), unit_, str(data.get("side", "party")),
		bool(data.get("controlled_by_ai", false)))
	result.initiative = float(data.get("initiative", 0.0))
	result.tiebreak = float(data.get("tiebreak", 0.0))
	result.defending = bool(data.get("defending", false))
	result.fled = bool(data.get("fled", false))
	result.turns_started = int(data.get("turns_started", 0))
	result.guarding = str(data.get("guarding", ""))
	result.cooldowns = (data.get("cooldowns", {}) as Dictionary).duplicate()
	result.afflictions = (data.get("afflictions", {}) as Dictionary).duplicate(true)
	result.exposed_percent = float(data.get("exposed_percent", 0.0))
	result.exposed_until = int(data.get("exposed_until", 0))
	result.enraged = bool(data.get("enraged", false))
	result.stunned = bool(data.get("stunned", false))
	result.barrier = float(data.get("barrier", 0.0))
	result.binding = float(data.get("binding", 0.0))
	result.invisible = bool(data.get("invisible", false))
	result.last_stand_used = bool(data.get("last_stand_used", false))
	var carry: Dictionary = data.get("regen_carry", {}) as Dictionary
	result.regen_carry = {"hp": float(carry.get("hp", 0.0)), "mana": float(carry.get("mana", 0.0))}
	result.surge = float(data.get("surge", 0.0))
	result.reactions_used = int(data.get("reactions_used", 0))
	result.conditions = (data.get("conditions", {}) as Dictionary).duplicate(true)
	result.uses = (data.get("uses", {}) as Dictionary).duplicate()
	result.used_this_turn = PackedStringArray(data.get("used_this_turn", PackedStringArray()))
	result.last_category = str(data.get("last_category", ""))
	if data.has("resource") and result.resource != null:
		var saved: ExoticResource = ExoticResource.from_dict(data["resource"] as Dictionary)
		if saved != null and saved.exotic_id == result.resource.exotic_id:
			result.resource = saved
	return result
