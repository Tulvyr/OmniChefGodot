class_name StatFormulas
extends RefCounted
## The stat lists and the shared stat maths, ported from the Python constants.py and character.py.
##
## Every number comes from data/rpg/constants.json, so balance changes need no code. Nothing here
## knows about a particular character: callers pass the stat totals in. Gear perks and other
## modifiers are applied by the caller on top of these results.
##
## There are 11 stats: 5 primary (Strength, Agility, Vitality, Intellect, Will) and 6 secondary
## (Versatility, Resilience, Sense, Luck, Mastery, Leadership). Leadership is for armies; party
## combat doesn't use it.

const CONSTANTS: String = "rpg/constants"
const DAMAGE_TYPES: Array[String] = ["physical", "magical", "hybrid"]


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _num(key: String) -> float:
	return _data().float_value(CONSTANTS, key)


# ----- stat names -----


static func primary_stats() -> PackedStringArray:
	return _data().string_list(CONSTANTS, "PRIMARY_STATS")


static func secondary_stats() -> PackedStringArray:
	return _data().string_list(CONSTANTS, "SECONDARY_STATS")


static func all_stats() -> PackedStringArray:
	return _data().string_list(CONSTANTS, "ALL_STATS")


static func is_primary(stat: String) -> bool:
	return primary_stats().has(stat)


static func is_secondary(stat: String) -> bool:
	return secondary_stats().has(stat)


## The proper spelling of a stat name typed any way ("luck", " LUCK "), or "" if it isn't one.
static func normalize_stat_name(stat: String) -> String:
	var lookup: Dictionary = _data().dict_value(CONSTANTS, "STAT_NAME_LOOKUP")
	return str(lookup.get(stat.strip_edges().to_lower(), ""))


## A dictionary with every stat set to [param value].
static func zero_stats(value: int = 0) -> Dictionary:
	var result: Dictionary = {}
	for stat: String in all_stats():
		result[stat] = value
	return result


## The slots a stat may roll on, or an empty list when it may roll anywhere.
## Leadership only rolls on helmets, necklaces and capes.
static func slots_allowed_for(stat: String) -> PackedStringArray:
	var limits: Dictionary = _data().dict_value(CONSTANTS, "STAT_SLOT_LIMITS")
	var result: PackedStringArray = PackedStringArray()
	for slot: Variant in limits.get(stat, []):
		result.append(str(slot))
	return result


static func normalize_damage_type(damage_type: String) -> String:
	var dtype: String = damage_type.strip_edges().to_lower()
	if dtype.is_empty():
		return "physical"
	if not DAMAGE_TYPES.has(dtype):
		push_error("Unknown damage type \"%s\"; expected physical, magical or hybrid." % damage_type)
		return "physical"
	return dtype


# ----- rounding like Python -----


## Python's round(): halves go to the nearest even number (2.5 -> 2, 3.5 -> 4).
static func round_half_even(value: float) -> int:
	var floor_value: float = floor(value)
	var diff: float = value - floor_value
	if is_equal_approx(diff, 0.5):
		return int(floor_value) if int(floor_value) % 2 == 0 else int(floor_value) + 1
	return int(round(value))


## Python's round(value, digits) for small digit counts.
static func round_to(value: float, digits: int) -> float:
	var scale: float = pow(10.0, digits)
	return float(round_half_even(value * scale)) / scale


# ----- level pacing -----


## Levels 1 to MAX_LEVEL mapped onto 0 to 1.
static func level_fraction(level: int) -> float:
	var max_level: int = _data().int_value(CONSTANTS, "MAX_LEVEL")
	return float(clampi(level, 1, max_level) - 1) / float(max_level - 1)


## Extra durability shared by characters and enemies: 1.0 at level 1, 1.7 at level 100.
static func hp_pacing_multiplier(level: int) -> float:
	return 1.0 + _num("COMBAT_HP_GROWTH_MAX") * level_fraction(level)


## The low-level weapon boost: +80% at level 1, fading to none by level 10.
static func low_level_damage_boost(level: int) -> float:
	var until: int = _data().int_value(CONSTANTS, "LOW_LEVEL_DAMAGE_BOOST_UNTIL_LEVEL")
	var remaining: float = float(maxi(0, until - maxi(1, level))) / float(until - 1)
	return 1.0 + _num("LOW_LEVEL_DAMAGE_BOOST") * remaining


## Equipped-weapon damage pacing: x1.8 at level 1, x0.65 at level 100.
static func weapon_damage_pacing_multiplier(level: int) -> float:
	var f: float = level_fraction(level)
	var curve: float = 1.0 - _num("COMBAT_WEAPON_DAMAGE_REDUCTION_MAX") * pow(f, _num("COMBAT_WEAPON_DAMAGE_CURVE_EXPONENT"))
	return curve * low_level_damage_boost(level)


## Extra enemy durability; Standard enemies get the full curve, other ranks less.
static func enemy_hp_pacing_multiplier(level: int, rank: String = "Standard") -> float:
	var f: float = level_fraction(level)
	if f <= 0.0:
		return 1.0
	var base: float = 1.0 + _num("ENEMY_HP_GROWTH_MAX") * sqrt(f)
	var factors: Dictionary = _data().dict_value(CONSTANTS, "ENEMY_HP_GROWTH_RANK_FACTOR")
	return 1.0 + (base - 1.0) * float(factors.get(rank.capitalize(), 1.0))


static func enemy_rank_damage_multiplier(rank: String = "Standard") -> float:
	var table: Dictionary = _data().dict_value(CONSTANTS, "ENEMY_RANK_DAMAGE_MULTIPLIER")
	return float(table.get(rank.capitalize(), 1.0))


static func spell_power_level_multiplier(level: int) -> float:
	return 1.0 + _num("SPELL_POWER_GROWTH") * level_fraction(level)


static func spell_cost_level_multiplier(level: int) -> float:
	return 1.0 + _num("SPELL_COST_GROWTH") * level_fraction(level)


# ----- resources -----


## Max HP before gear perks: (50 + 10 per Vitality) x level pacing, at least 1.
static func max_hp(vitality: int, level: int) -> int:
	var base: float = _num("BASE_HP") + vitality * 10.0
	return maxi(1, round_half_even(base * hp_pacing_multiplier(level)))


## Max mana before gear perks: 30 + 15 per Intellect, at least 0.
static func max_mana(intellect: int) -> int:
	return maxi(0, int(_num("BASE_MANA")) + intellect * 15)


## HP regained per 5 seconds: 5 + 0.3 per Will.
static func hp5(will: int) -> float:
	return maxf(0.0, round_to(5.0 + will * 0.3, 1))


## Mana regained per 5 seconds: 5 + 0.5 per Will.
static func mp5(will: int) -> float:
	return maxf(0.0, round_to(5.0 + will * 0.5, 1))


## Attack speed from Agility: +1% per 2 points, half as fast past x1.75, never below x0.1.
static func attack_speed_multiplier(agility: int) -> float:
	var mult: float = 1.0 + agility / _num("AGI_SPEED_DIVISOR")
	if mult > 1.75:
		mult = 1.75 + (mult - 1.75) * 0.5
	return maxf(0.1, round_to(mult, 4))


# ----- damage and mitigation -----


## Physical damage reduction from armour: armour / (armour + 1500).
static func physical_dr(armor: float) -> float:
	var a: float = maxf(0.0, armor)
	return a / (a + _num("K_ARMOR")) if a > 0.0 else 0.0


## Magic damage reduction from Resilience: R / (R + 200).
static func magic_dr(resilience: float) -> float:
	var r: float = maxf(0.0, resilience)
	return r / (r + _num("K_RESILIENCE")) if r > 0.0 else 0.0


## Outgoing damage bonus from Versatility: 1% per point.
static func versatility_out(versatility: float) -> float:
	return maxf(0.0, versatility) / (_num("VERSATILITY_OUT_DIVISOR") * 2.0)


## Incoming damage reduction from Versatility: V / (V + 400).
static func versatility_in(versatility: float) -> float:
	var v: float = maxf(0.0, versatility)
	return v / (v + _num("K_VERSATILITY_IN")) if v > 0.0 else 0.0


## Skill and spell bonus from Mastery: 1% per point; plain attacks get none.
static func mastery_bonus(mastery: float, is_skill: bool = true) -> float:
	if not is_skill:
		return 0.0
	return maxf(0.0, mastery) / (_num("MASTERY_DIVISOR") * 2.0)


## The shared damage formula before rank or special modifiers. Physical uses
## [param physical_power] (normally Strength), magical uses [param magical_power] (normally
## Intellect), hybrid uses half of each.
static func outgoing_damage(base_damage: float, damage_type: String, physical_power: float, magical_power: float,
		mastery: float, versatility: float, is_skill: bool) -> float:
	var base: float = maxf(0.0, base_damage)
	var dtype: String = normalize_damage_type(damage_type)
	var divisor: float = _num("STAT_DAMAGE_DIVISOR")
	var physical_mult: float = 1.0 + physical_power / divisor
	var magical_mult: float = 1.0 + magical_power / divisor
	var raw: float
	match dtype:
		"physical":
			raw = base * physical_mult
		"magical":
			raw = base * magical_mult
		_:
			raw = base / 2.0 * physical_mult + base / 2.0 * magical_mult
	var secondary_mult: float = 1.0 + mastery_bonus(mastery, is_skill) + versatility_out(versatility)
	return maxf(0.0, raw * secondary_mult)


## Damage left after the target's reductions, before rounding.
static func mitigated_amount(amount: float, damage_type: String, phys_dr: float, mag_dr: float, vers_in: float) -> float:
	var raw: float = maxf(0.0, amount)
	var p: float = clampf(phys_dr, 0.0, 1.0)
	var m: float = clampf(mag_dr, 0.0, 1.0)
	var v: float = clampf(vers_in, 0.0, 1.0)
	var mitigated: float
	match normalize_damage_type(damage_type):
		"physical":
			mitigated = raw * (1.0 - p)
		"magical":
			mitigated = raw * (1.0 - m)
		_:
			mitigated = raw / 2.0 * (1.0 - p) + raw / 2.0 * (1.0 - m)
	return mitigated * (1.0 - v)
