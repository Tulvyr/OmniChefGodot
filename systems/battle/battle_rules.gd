class_name BattleRules
extends RefCounted
## The chance and turn-order formulas of a party battle, as plain functions of the fighters.
## Ported from the Python battle.py (dodge, block, parry, crits, daze, flee), except turn order:
## that is no longer a d20 roll but a weighted mix of Sense and Agility (your step 3 choice).
##
## Numbers come from data/rpg/battle.json and data/battle/battle_grid.json.

const BATTLE: String = "rpg/battle"
const GRID: String = "battle/battle_grid"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _num(key: String) -> float:
	return _data().float_value(BATTLE, key)


static func _perk_cap(effect: String) -> float:
	return float((GearPerks.rules().get("caps", {}) as Dictionary).get(effect, 100.0))


## Turn order score: INITIATIVE_WEIGHTS (0.6 × Sense + 0.4 × Agility) plus any initiative from
## the class passive or gear (Oracle's Foresight). Higher goes first.
static func initiative(fighter: BattleUnit) -> float:
	var total: float = 0.0
	var weights: Dictionary = _data().dict_value(GRID, "INITIATIVE_WEIGHTS")
	for stat_name: Variant in weights:
		total += float(weights[stat_name]) * fighter.stat(str(stat_name))
	return total + fighter.combat_bonus("initiative")


## True if [param a] acts before [param b]: higher initiative, then higher Agility, then
## higher Sense, then the seeded tiebreak.
static func acts_before(a: BattleUnit, b: BattleUnit) -> bool:
	if not is_equal_approx(a.initiative, b.initiative):
		return a.initiative > b.initiative
	if a.stat("Agility") != b.stat("Agility"):
		return a.stat("Agility") > b.stat("Agility")
	if a.stat("Sense") != b.stat("Sense"):
		return a.stat("Sense") > b.stat("Sense")
	return a.tiebreak > b.tiebreak


## Movement points per turn (UNIT_SPEED; troops keep the hex grid default in step 4). A bound
## or rooted unit can't move; slow and swift change it.
static func speed(fighter: BattleUnit) -> int:
	if fighter.is_bound() or fighter.has_condition("root"):
		return 0
	return maxi(1, _data().int_value(GRID, "UNIT_SPEED") + int(fighter.condition_value("swift")) - int(fighter.condition_value("slow")))


## The most Surge a fighter can hold: 100, or 200 once its Class Ultimate's level is reached.
static func surge_cap(fighter: BattleUnit) -> float:
	var rules: Dictionary = _data().dict_value("battle/combat_core", "SURGE")
	var legendary: bool = fighter.level() >= ClassPathCatalog.tier_level("class_ultimate")
	return float(rules["LEGENDARY_CAP" if legendary else "BASE_CAP"])


## Percent chance that [param defender] dodges a weapon attack from [param attacker]: 5% at equal
## Agility, shifted by the Agility difference, plus Rogue/Skirmisher bonuses and dodge perks,
## at most 30% (perks lift that cap). A bound unit can't dodge.
static func dodge_chance(defender: BattleUnit, attacker: BattleUnit) -> float:
	if defender.is_bound():
		return 0.0
	var defense: float = float(defender.stat("Agility"))
	var offense: float = float(attacker.stat("Agility"))
	var chance: float = _num("DODGE_BASE_CHANCE_PERCENT") + _num("DODGE_AGILITY_SPREAD_PERCENT") * (defense - offense) / (
		defense + offense + _num("DODGE_AGILITY_SMOOTHING"))
	chance += float(_data().dict_value(BATTLE, "ENEMY_TYPE_DODGE_BONUS_PERCENT").get(defender.enemy_type(), 0.0))
	var evasion: float = defender.combat_bonus("dodge")
	return maxf(0.0, minf(minf(_perk_cap("dodge"), _num("MAX_DODGE_CHANCE_PERCENT") + evasion), chance + evasion))


## Percent chance to block a weapon attack with a shield: 15%, +15% while defending, +10% for
## Tanks, plus the Steadfast perk, at most 40% (the perk lifts that). 0 without a shield or bound.
static func block_chance(defender: BattleUnit) -> float:
	if defender.shield() == null or defender.is_bound():
		return 0.0
	var chance: float = _num("BLOCK_BASE_CHANCE_PERCENT")
	if defender.defending:
		chance += _num("BLOCK_DEFENDING_BONUS_PERCENT")
	chance += float(_data().dict_value(BATTLE, "ENEMY_TYPE_BLOCK_BONUS_PERCENT").get(defender.enemy_type(), 0.0))
	var steadfast: float = defender.gear_value("block")
	return minf(minf(_perk_cap("block"), _num("MAX_BLOCK_CHANCE_PERCENT") + steadfast), chance + steadfast)


## Percent chance to parry a weapon attack: 5% plus the Parrying perk, with a melee weapon in hand.
static func parry_chance(defender: BattleUnit) -> float:
	if defender.is_bound() or defender.melee_weapon() == null:
		return 0.0
	return minf(_perk_cap("parry"), _num("PARRY_BASE_CHANCE_PERCENT") + defender.gear_value("parry"))


## Percent chance of a critical hit: 5% + 0.5% per Luck, plus [param crit_bonus] (Lucky Strike)
## and crit perks/passives, at most 50% (a bonus lifts that cap).
static func crit_chance(attacker: BattleUnit, crit_bonus: float = 0.0) -> float:
	var chance: float = _num("BASE_CRIT_CHANCE_PERCENT") + _num("CRIT_CHANCE_PER_LUCK") * attacker.stat("Luck")
	var bonus: float = crit_bonus + attacker.combat_bonus("crit_chance")
	var cap: float = minf(_perk_cap("crit_chance"), _num("MAX_CRIT_CHANCE_PERCENT") + maxf(0.0, bonus))
	return maxf(0.0, minf(cap, chance + bonus))


## How much a critical hit multiplies damage: ×1.5, plus Volatile Power, times the Keen perk.
static func crit_multiplier(attacker: BattleUnit) -> float:
	var base: float = _num("CRIT_DAMAGE_MULTIPLIER") + attacker.passive_value("crit_damage")
	var keen: float = attacker.gear_value("crit_damage_pct")
	return base * (1.0 + keen / 100.0) if keen != 0.0 else base


## Unflinching: the share of a critical hit the defender takes (removes part of the extra).
static func critical_taken_factor(attacker: BattleUnit, defender: BattleUnit) -> float:
	var reduction: float = defender.combat_bonus("crit_damage_taken")
	var multiplier: float = crit_multiplier(attacker)
	if reduction <= 0.0 or multiplier <= 1.0:
		return 1.0
	return (1.0 + (multiplier - 1.0) * (1.0 - reduction / 100.0)) / multiplier


## Percent chance that a daze lands: the caster's [param power_stat] (Intellect for a daze,
## Strength for a Shield Bash) against the target's Will, 15-60%.
static func daze_chance(caster: BattleUnit, target: BattleUnit, power_stat: String = "Intellect") -> float:
	var power: float = float(caster.stat(power_stat))
	var will: float = float(target.stat("Will"))
	var chance: float = _num("DAZE_BASE_CHANCE_PERCENT") + 25.0 * (power - will) / (power + will + 10.0)
	return clampf(chance, _num("DAZE_MIN_CHANCE_PERCENT"), _num("DAZE_MAX_CHANCE_PERCENT"))


## Percent chance to escape: 50% plus your Agility minus the fastest opponent's, 10-90%.
static func flee_chance(fighter: BattleUnit, fastest_opponent_agility: int) -> float:
	var chance: float = _num("FLEE_BASE_CHANCE_PERCENT") + fighter.stat("Agility") - fastest_opponent_agility
	return clampf(chance, _num("FLEE_MIN_CHANCE_PERCENT"), _num("FLEE_MAX_CHANCE_PERCENT"))


## Mana a technique costs: its percent of max mana, rounded up (at least 1), or 0.
static func technique_cost(fighter: BattleUnit, technique: String) -> int:
	var percent: float = Techniques.technique_mana_percent(technique)
	if percent <= 0.0:
		return 0
	return maxi(1, ceili(fighter.max_mana() * percent / 100.0))
