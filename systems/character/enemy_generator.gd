class_name EnemyGenerator
extends RefCounted
## Random enemies scaled to a level, rank and type. Ported from the Python enemies.py
## generate_enemy and its helpers; the templates are in data/rpg/enemies.json and the rank
## profiles in data/rpg/rpg_tables.json (enemy_rank_profiles).
##
## An enemy's stat budget follows the same progression a character has (expected 1d6 creation
## stats, one free point a level and the minimum skill gates), times its rank's stat
## multiplier, spread by its type's stat weights. Leadership has weight 0 for every enemy type,
## so enemies never get any.

const ENEMIES: String = "rpg/enemies"
const CORE_ARMOR_SLOTS: Array[String] = ["helmet", "chest", "gloves", "belt", "pants", "shoes"]
const MAGIC_TYPES: Array[String] = ["Caster", "Healer", "Controller"]


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func template(enemy_type: String) -> Dictionary:
	return _data().dict_value(ENEMIES, "ENEMY_TEMPLATES").get(EnemyState.normalize_type(enemy_type), {}) as Dictionary


static func rank_profile(rank: String) -> Dictionary:
	return _data().dict_value("rpg/rpg_tables", "enemy_rank_profiles").get(EnemyState.normalize_rank(rank), {}) as Dictionary


## The stats a type can have: every stat its template gives a weight above 0 (so not Leadership).
static func _stat_keys(weights: Dictionary) -> PackedStringArray:
	var keys: PackedStringArray = PackedStringArray()
	for stat: String in StatFormulas.all_stats():
		if float(weights.get(stat, 1.0)) > 0.0:
			keys.append(stat)
	return keys


## The 5-level band holding [param level]: 1-5, 6-10, ...
static func level_band(level: int) -> Vector2i:
	var cap: int = Progression.max_level()
	var start: int = ((clampi(level, 1, cap) - 1) / 5) * 5 + 1
	return Vector2i(start, mini(cap, start + 4))


## The stat budget a character of this level would have: 17.5 expected creation points, one
## free point per level after 1, and 4 points for each required advancement skill.
static func progression_budget(level: int) -> int:
	var lv: int = clampi(level, 1, Progression.max_level())
	var skill_points: int = Progression.skills_required_for_level(lv) * SkillState.points_for_rank(1)
	return maxi(5, StatFormulas.round_half_even(17.5 + (lv - 1) + skill_points))


## Split [param total] over [param keys] in proportion to [param weights], after giving each
## stat its minimum. Leftover points go to the largest remainders (ties: heavier weight, then
## list order), like the Python version.
static func weighted_distribution(total: int, weights: Dictionary, keys: PackedStringArray, minimums: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {}
	var used: int = 0
	for key: String in keys:
		result[key] = maxi(0, int(minimums.get(key, 0)))
		used += int(result[key])
	var remaining: int = maxi(0, total - used)
	if remaining <= 0:
		return result
	var positive: Dictionary = {}
	var weight_sum: float = 0.0
	for key: String in keys:
		positive[key] = maxf(0.0001, float(weights.get(key, 1.0)))
		weight_sum += float(positive[key])
	var raw: Dictionary = {}
	var floors_total: int = 0
	for key: String in keys:
		raw[key] = remaining * float(positive[key]) / weight_sum
		var whole: int = floori(float(raw[key]))
		result[key] = int(result[key]) + whole
		floors_total += whole
	var leftover: int = remaining - floors_total
	if leftover > 0:
		var order: Array = range(keys.size())
		order.sort_custom(func(a: int, b: int) -> bool:
			var fa: float = float(raw[keys[a]]) - floorf(float(raw[keys[a]]))
			var fb: float = float(raw[keys[b]]) - floorf(float(raw[keys[b]]))
			if fa != fb:
				return fa > fb
			if float(positive[keys[a]]) != float(positive[keys[b]]):
				return float(positive[keys[a]]) > float(positive[keys[b]])
			return a < b)
		for i: int in leftover:
			var key: String = keys[int(order[i])]
			result[key] = int(result[key]) + 1
	return result


static func _primary_minimums() -> Dictionary:
	var result: Dictionary = {}
	for stat: String in StatFormulas.primary_stats():
		result[stat] = 1
	return result


## The (low, high) range each stat rolls in for this type and rank in the level's band.
## Every stat is listed; Leadership is always (0, 0).
static func stat_ranges(enemy_type: String, level: int, rank: String = "Standard") -> Dictionary:
	var weights: Dictionary = template(enemy_type).get("stat_weights", {}) as Dictionary
	var keys: PackedStringArray = _stat_keys(weights)
	var band: Vector2i = level_band(level)
	var mult: float = float(rank_profile(rank).get("stat_multiplier", 1.0))
	var low_total: int = maxi(5, StatFormulas.round_half_even(progression_budget(band.x) * mult * 0.94))
	var high_total: int = maxi(low_total, StatFormulas.round_half_even(progression_budget(band.y) * mult * 1.06))
	var low: Dictionary = weighted_distribution(low_total, weights, keys, _primary_minimums())
	var high: Dictionary = weighted_distribution(high_total, weights, keys, _primary_minimums())
	var result: Dictionary = {}
	for stat: String in StatFormulas.all_stats():
		var a: int = int(low.get(stat, 0))
		var b: int = int(high.get(stat, 0))
		var floor_min: int = 1 if StatFormulas.is_primary(stat) and keys.has(stat) else 0
		var lo: int = maxi(floor_min, floori(mini(a, b) * 0.82))
		result[stat] = Vector2i(lo, maxi(lo, ceili(maxi(a, b) * 1.18)))
	return result


## What to expect from an enemy in this level's band.
static func band_profile(enemy_type: String, level: int, rank: String = "Standard") -> Dictionary:
	var band: Vector2i = level_band(level)
	return {
		"enemy_type": EnemyState.normalize_type(enemy_type), "rank": EnemyState.normalize_rank(rank),
		"level_min": band.x, "level_max": band.y, "stat_ranges": stat_ranges(enemy_type, level, rank),
		"foundation_budget_min": progression_budget(band.x), "foundation_budget_max": progression_budget(band.y),
	}


## The rarity of an enemy's own gear. Unlike drops there's no level limit: Boss gear is part of
## what makes a Boss dangerous.
static func roll_gear_quality(rank: String, rng: GameRng) -> String:
	return str(rng.pick_weighted(rank_profile(rank).get("quality_weights", {}) as Dictionary))


## Base stats for one enemy: a budget rolled inside the band, times the rank multiplier, spread
## by the type's weights with a small random wobble (0.9 to 1.1) per stat.
static func roll_base_stats(enemy_type: String, level: int, rank: String, rng: GameRng) -> Dictionary:
	var weights: Dictionary = template(enemy_type).get("stat_weights", {}) as Dictionary
	var keys: PackedStringArray = _stat_keys(weights)
	var band: Vector2i = level_band(level)
	var low_total: int = progression_budget(band.x)
	var target: int = rng.roll_int(low_total, maxi(low_total, progression_budget(band.y)))
	target = maxi(5, StatFormulas.round_half_even(target * float(rank_profile(rank).get("stat_multiplier", 1.0))))
	var jittered: Dictionary = {}
	for stat: String in keys:
		jittered[stat] = maxf(0.05, float(weights.get(stat, 1.0)) * rng.roll_float(0.90, 1.10))
	var alloc: Dictionary = weighted_distribution(target, jittered, keys, _primary_minimums())
	var result: Dictionary = StatFormulas.zero_stats()
	for stat: String in alloc:
		result[stat] = int(alloc[stat])
	return result


## The armour a full six-piece set of this quality and type would give.
static func armor_set_rating(level: int, quality: String, armor_type: String, rng: GameRng) -> int:
	var total: int = 0
	for slot: String in CORE_ARMOR_SLOTS:
		total += ItemGenerator.armor_rating(level, quality, armor_type, rng, false, slot)
	return maxi(0, total)


## An enemy's gear: a weapon (and shield or focus) from its type's loadouts, and armour as
## either one statless "armor_set" (simplified) or six real pieces (full).
static func generate_equipment(enemy_type: String, level: int, quality: String, mode: String, rng: GameRng) -> Dictionary:
	if mode == "none":
		return {}
	var tmpl: Dictionary = template(enemy_type)
	var armor_type: String = str(rng.pick(tmpl.get("armor_types", ["leather"]) as Array))
	var loadout: Array = rng.pick(tmpl.get("loadouts", [["onehand", "none"]]) as Array) as Array
	var weapon_slot: String = str(loadout[0])
	var offhand_kind: String = str(loadout[1])
	var equipment: Dictionary = {}
	var magical: bool = MAGIC_TYPES.has(str(tmpl.get("name", "")))
	equipment[weapon_slot] = ItemGenerator.generate_item(rng, {"item_level": level, "quality": quality,
		"slot": weapon_slot, "damage_type": "magical" if magical else "physical"})
	if offhand_kind == "shield":
		equipment["offhand"] = ItemGenerator.generate_item(rng, {"item_level": level, "quality": quality,
			"slot": "offhand", "armor_type": armor_type, "is_shield": true})
	elif offhand_kind == "focus":
		equipment["offhand"] = ItemGenerator.generate_item(rng, {"item_level": level, "quality": quality,
			"slot": "offhand", "is_shield": false, "damage_type": "magical"})
	if mode == "simplified":
		equipment["armor_set"] = ItemState.create({
			"name": "%s %s Armor Set" % [quality, armor_type.capitalize()], "slot": "none", "quality": quality,
			"armor": armor_set_rating(level, quality, armor_type, rng), "armor_type": armor_type, "item_level": level,
			"description": "Simplified enemy armor representing helmet/chest/gloves/belt/pants/shoes."})
		return equipment
	for slot: String in CORE_ARMOR_SLOTS:
		equipment[slot] = ItemGenerator.generate_item(rng, {"item_level": level, "quality": quality,
			"slot": slot, "armor_type": armor_type})
	return equipment


## One random enemy. Options (all optional): "name", "equipment_mode" ("simplified"),
## "quality" (otherwise rolled by rank) and "creature_kind" ("humanoid").
## Returns null with [param errors] filled for an unknown type, rank, mode, quality or kind.
static func generate_enemy(enemy_type: String, level: int, rank: String, rng: GameRng,
		options: Dictionary = {}, errors: Array[String] = []) -> EnemyState:
	var type_n: String = EnemyState.normalize_type(enemy_type)
	var rank_n: String = EnemyState.normalize_rank(rank)
	var mode: String = EnemyState.normalize_equipment_mode(str(options.get("equipment_mode", "simplified")))
	var quality: String = ""
	if options.has("quality"):
		quality = Qualities.normalize(str(options["quality"]), true)
		if quality.is_empty():
			errors.append("\"%s\" isn't a quality." % options["quality"])
	if type_n.is_empty():
		errors.append("\"%s\" isn't an enemy type." % enemy_type)
	if rank_n.is_empty():
		errors.append("\"%s\" isn't an enemy rank." % rank)
	if mode.is_empty():
		errors.append("\"%s\" isn't an equipment mode." % options.get("equipment_mode"))
	if not errors.is_empty():
		return null
	var lv: int = clampi(level, 1, Progression.max_level())
	var tmpl: Dictionary = template(type_n)
	var profile: Dictionary = rank_profile(rank_n)
	var stats: Dictionary = roll_base_stats(type_n, lv, rank_n, rng)
	if quality.is_empty():
		quality = roll_gear_quality(rank_n, rng)
	var equipment: Dictionary = generate_equipment(type_n, lv, quality, mode, rng)
	var hp_mult: float = float(tmpl.get("hp_multiplier", 1.0)) * float(profile.get("hp_multiplier", 1.0)) * rng.roll_float(0.95, 1.05)
	var mana_mult: float = float(tmpl.get("mana_multiplier", 0.25)) * float(profile.get("mana_multiplier", 1.0))
	if mana_mult > 0.0:
		mana_mult *= rng.roll_float(0.95, 1.05)
	return EnemyState.create({
		"name": str(options.get("name", "%s L%d" % [type_n, lv])), "enemy_type": type_n, "rank": rank_n, "level": lv,
		"base_stats": stats, "equipment": equipment, "equipment_mode": mode, "equipment_quality": quality,
		"hp_multiplier": hp_mult, "mana_multiplier": mana_mult,
		"armor_multiplier": float(profile.get("armor_multiplier", 1.0)),
		"creature_kind": str(options.get("creature_kind", Creatures.default_kind())),
	}, errors)


## [param count] enemies of one type named "Soldier 1", "Soldier 2", ... Each enemy gets its own
## dice stream from [param rng], so the same seed makes the same group.
static func generate_group(enemy_type: String, level: int, count: int, rank: String, rng: GameRng,
		options: Dictionary = {}) -> EnemyGroup:
	var type_n: String = EnemyState.normalize_type(enemy_type)
	var group: EnemyGroup = EnemyGroup.new(str(options.get("group_name", "%ss" % type_n)))
	var prefix: String = str(options.get("name_prefix", type_n))
	for index: int in range(1, maxi(0, count) + 1):
		var child: GameRng = GameRng.from_seed(rng.roll_int(0, 0x7FFFFFFF))
		var enemy_options: Dictionary = options.duplicate()
		enemy_options["name"] = "%s %d" % [prefix, index]
		var enemy: EnemyState = generate_enemy(type_n, level, rank, child, enemy_options)
		if enemy != null:
			group.enemies.append(enemy)
	return group
