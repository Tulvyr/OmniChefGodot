class_name GearPerks
extends RefCounted
## Gear perks: the extra bonuses an item can roll, such as "Sturdy: +12 max HP".
## Ported from the Python gear_perks.py; the perk list lives in data/rpg/rpg_tables.json
## under "gear_perks".
##
## A perk's value = (base + per_level x item level) x the quality's tier scale x a roll within
## +/- roll_spread. Flat perks round to whole numbers (at least 1). What a unit's worn perks add
## up to is worked out here too; battle-only effects (dodge, thorns...) are read by combat.

const WEAPON_STYLE_PERK: String = "mighty"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func rules() -> Dictionary:
	return _data().dict_value("rpg/rpg_tables", "gear_perks")


static func catalog() -> Dictionary:
	return rules().get("perks", {}) as Dictionary


static func perk(perk_id: String) -> Dictionary:
	return catalog().get(perk_id, {}) as Dictionary


static func effect_of(perk_id: String) -> String:
	return str(perk(perk_id).get("effect", ""))


# ----- checking and showing -----


## A clean copy of an item's perks: known ids and non-negative numbers. Problems go into
## [param errors] and the bad perk is left out.
static func validate(perks: Dictionary, errors: Array[String] = []) -> Dictionary:
	var clean: Dictionary = {}
	var known: Dictionary = catalog()
	for raw_id: Variant in perks:
		var perk_id: String = str(raw_id).strip_edges().to_lower()
		var value: Variant = perks[raw_id]
		if not known.has(perk_id):
			errors.append("\"%s\" isn't a gear perk." % raw_id)
			continue
		if not (value is float or value is int) or is_nan(float(value)) or is_inf(float(value)):
			errors.append("Gear perk %s needs a number." % perk_id)
			continue
		if float(value) < 0.0:
			errors.append("Gear perk %s can't be negative." % perk_id)
			continue
		var number: float = float(value)
		clean[perk_id] = int(number) if bool(known[perk_id].get("flat", false)) and number == floor(number) else number
	return clean


## Display text, such as "Keen: +6.4% critical damage".
static func perk_text(perk_id: String, value: float) -> String:
	var p: Dictionary = perk(perk_id)
	var shown: String = str(int(value)) if bool(p.get("flat", false)) else _short_number(value)
	var body: String = str(p.get("text", "")).replace("{value}", shown)
	var perk_name: String = str(p.get("name", perk_id))
	return body if body.begins_with(perk_name + ":") else "%s: %s" % [perk_name, body]


static func _short_number(value: float) -> String:
	if value == floor(value):
		return str(int(value))
	return str(snappedf(value, 0.1))


static func item_perk_texts(item: ItemState) -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for perk_id: String in item.perks:
		if catalog().has(perk_id):
			texts.append(perk_text(perk_id, float(item.perks[perk_id])))
	return texts


# ----- rolling perks for a new item -----


## The perk slot for an item slot: offhands are "shield" or "focus", every ring is "ring".
static func slot_key(item_slot: String, is_shield: bool = false) -> String:
	var key: String = item_slot.strip_edges().to_lower()
	if key == "ring1" or key == "ring2" or key == "rings":
		return "ring"
	if key == "offhand":
		return "shield" if is_shield else "focus"
	return key


## The lowest and highest value a perk can roll at this quality and item level.
static func value_range(perk_id: String, quality: String, item_level: int) -> Vector2:
	var p: Dictionary = perk(perk_id)
	var tier_scale: float = float((rules().get("tier_scale", {}) as Dictionary).get(quality, 1.0))
	var spread: float = float(rules().get("roll_spread", 0.15))
	var center: float = (float(p.get("base", 0.0)) + float(p.get("per_level", 0.0)) * maxi(0, item_level)) * tier_scale
	var low: float = center * (1.0 - spread)
	var high: float = center * (1.0 + spread)
	if bool(p.get("flat", false)):
		return Vector2(maxi(1, StatFormulas.round_half_even(low)), maxi(1, StatFormulas.round_half_even(high)))
	return Vector2(StatFormulas.round_to(low, 1), StatFormulas.round_to(high, 1))


## Where a roll lands once crafting pushes it: positive toward the top, negative toward the bottom.
static func pushed_fraction(fraction: float, push: float) -> float:
	var p: float = clampf(push, -1.0, 1.0)
	if p >= 0.0:
		return fraction + p * (1.0 - fraction)
	return fraction * (1.0 + p)


static func _finish(perk_id: String, value: float) -> float:
	var p: Dictionary = perk(perk_id)
	if float(p.get("base", 0.0)) <= 0.0:
		return 0.0
	if bool(p.get("flat", false)):
		return float(maxi(1, StatFormulas.round_half_even(value)))
	return StatFormulas.round_to(maxf(0.1, value), 1)


static func roll_value(perk_id: String, quality: String, item_level: int, rng: GameRng, push: float = 0.0) -> float:
	if float(perk(perk_id).get("base", 0.0)) <= 0.0:
		return 0.0
	var bounds: Vector2 = value_range(perk_id, quality, item_level)
	var fraction: float = rng.next_float()
	if push != 0.0:
		fraction = pushed_fraction(fraction, push)
	return _finish(perk_id, bounds.x + (bounds.y - bounds.x) * fraction)


## Perk ids that can roll on this slot and quality, sorted (capstones fit any slot).
static func eligible(slot: String, quality: String, capstone: bool = false) -> PackedStringArray:
	var result: PackedStringArray = PackedStringArray()
	var quality_index: int = Qualities.index_of(quality)
	for perk_id: String in catalog():
		var p: Dictionary = catalog()[perk_id]
		if perk_id == WEAPON_STYLE_PERK or bool(p.get("capstone", false)) != capstone:
			continue
		if not capstone and not (p.get("slots", []) as Array).has(slot):
			continue
		if quality_index < Qualities.index_of(str(p.get("min_quality", "Common"))):
			continue
		result.append(perk_id)
	result.sort()
	return result


## [param count] different perks from [param pool], picked by weight (weight 0 is never picked).
## Without weights every perk is equally likely.
static func _pick(pool: PackedStringArray, count: int, weights: Dictionary, rng: GameRng) -> PackedStringArray:
	var remaining: Dictionary = {}
	for perk_id: String in pool:
		var weight: float = float(weights.get(perk_id, 1.0))
		if weight > 0.0:
			remaining[perk_id] = weight
	var chosen: PackedStringArray = PackedStringArray()
	while not remaining.is_empty() and chosen.size() < count:
		var picked: String = str(rng.pick_weighted(remaining))
		chosen.append(picked)
		remaining.erase(picked)
	return chosen


## Roll the perks of one new item. Crafting passes catalyst [param weights] (perk id ->
## multiplier) and a [param push] toward the top of each value range.
static func roll_item_perks(quality: String, slot: String, item_level: int, rng: GameRng,
		weights: Dictionary = {}, push: float = 0.0) -> Dictionary:
	var counts: Dictionary = (rules().get("count_by_quality", {}) as Dictionary).get(quality, {}) as Dictionary
	var count: int = int(counts.get("base", 0))
	var extra: float = float(counts.get("extra_chance", 0.0))
	if extra > 0.0 and rng.chance(extra):
		count += 1
	var result: Dictionary = {}
	for perk_id: String in _pick(eligible(slot, quality), count, weights, rng):
		result[perk_id] = roll_value(perk_id, quality, item_level, rng, push)
	for perk_id: String in _pick(eligible(slot, quality, true), int(counts.get("capstones", 0)), weights, rng):
		result[perk_id] = roll_value(perk_id, quality, item_level, rng, push)
	return result


## Chance that a one- or two-handed weapon rolls a weapon style (always from Rare up).
static func weapon_style_chance(quality: String) -> float:
	return float((rules().get("weapon_style_chance", {}) as Dictionary).get(quality, 1.0))


## Perk weight multipliers from crafting catalyst tags (perks not named keep 1; a block wins).
static func catalyst_weights(tags: Array) -> Dictionary:
	var table: Dictionary = rules().get("catalyst_tags", {}) as Dictionary
	var boost: float = float(rules().get("catalyst_boost", 5.0))
	var result: Dictionary = {}
	var blocked: Array[String] = []
	for tag: Variant in tags:
		var row: Dictionary = table.get(str(tag), {}) as Dictionary
		for perk_id: Variant in row.get("boost", []):
			result[str(perk_id)] = float(result.get(str(perk_id), 1.0)) * boost
		for perk_id: Variant in row.get("block", []):
			blocked.append(str(perk_id))
	for perk_id: String in blocked:
		result[perk_id] = 0.0
	return result


# ----- what worn perks add up to -----


## The summed value of every perk with [param effect] on the given worn items.
static func gear_value(worn: Array[ItemState], effect: String) -> float:
	var total: float = 0.0
	for item: ItemState in worn:
		for perk_id: String in item.perks:
			if effect_of(perk_id) == effect:
				total += float(item.perks[perk_id])
	return total


## A value capped by the perk caps (for example dodge at most 50).
static func cap_value(effect: String, value: float) -> float:
	var caps: Dictionary = rules().get("caps", {}) as Dictionary
	return minf(float(caps[effect]), value) if caps.has(effect) else value


## A class passive plus worn perks for one effect, capped.
static func combat_bonus(worn: Array[ItemState], class_id: String, effect: String) -> float:
	return cap_value(effect, ClassPathCatalog.passive_value(class_id, effect) + gear_value(worn, effect))


static func _boost_highest(stats: Dictionary, order: PackedStringArray, multiplier: float) -> void:
	var best: String = ""
	for stat: String in order:
		if stats.has(stat) and (best.is_empty() or int(stats[stat]) > int(stats[best])):
			best = stat
	if not best.is_empty() and int(stats[best]) > 0:
		stats[best] = StatFormulas.round_half_even(int(stats[best]) * multiplier)


## Apply stat perks to [param stats] (all 11): flat "+N stat" perks, Fortified on Resilience,
## Primacy on the highest primary and Versatile/Ascendancy on the highest secondary.
static func apply_stat_perks(worn: Array[ItemState], stats: Dictionary) -> Dictionary:
	var result: Dictionary = stats.duplicate()
	for stat: String in StatFormulas.all_stats():
		var bonus: float = gear_value(worn, "stat:" + stat)
		if bonus != 0.0:
			result[stat] = int(result.get(stat, 0)) + int(bonus)
	var primacy: float = gear_value(worn, "highest_primary_pct")
	if primacy != 0.0:
		_boost_highest(result, StatFormulas.primary_stats(), 1.0 + primacy / 100.0)
	var fortified: float = gear_value(worn, "armor_pct")
	if fortified != 0.0 and result.has("Resilience"):
		result["Resilience"] = StatFormulas.round_half_even(int(result["Resilience"]) * (1.0 + fortified / 100.0))
	var highest: float = gear_value(worn, "highest_secondary_pct")
	if highest != 0.0:
		_boost_highest(result, StatFormulas.secondary_stats(), 1.0 + highest / 100.0)
	return result


## Fortified: +% armour.
static func apply_armor(worn: Array[ItemState], armor: int) -> int:
	var fortified: float = gear_value(worn, "armor_pct")
	return StatFormulas.round_half_even(armor * (1.0 + fortified / 100.0)) if fortified != 0.0 else armor


## Sturdy (+flat max HP), then Hale (+% max HP).
static func apply_max_hp(worn: Array[ItemState], max_hp: int) -> int:
	var flat: float = gear_value(worn, "max_hp")
	var percent: float = gear_value(worn, "max_hp_pct")
	if flat == 0.0 and percent == 0.0:
		return max_hp
	return maxi(1, StatFormulas.round_half_even((max_hp + flat) * (1.0 + percent / 100.0)))


## Deep Well: +flat max mana (only for a unit that has mana at all).
static func apply_max_mana(worn: Array[ItemState], max_mana: int) -> int:
	var flat: float = gear_value(worn, "max_mana")
	return max_mana + int(flat) if flat != 0.0 and max_mana > 0 else max_mana


## Adept: skills gain +% Mastery effectiveness.
static func perk_mastery(worn: Array[ItemState], mastery: float, is_skill: bool) -> float:
	var adept: float = gear_value(worn, "mastery_pct")
	return mastery * (1.0 + adept / 100.0) if is_skill and adept != 0.0 else mastery


## Warded adds percentage points to magic damage reduction, capped below 100%.
static func damage_reduction(worn: Array[ItemState], reduction: float, kind: String = "physical") -> float:
	if kind == "magical":
		var warded: float = gear_value(worn, "magic_dr")
		if warded != 0.0:
			var cap: float = float(_data().value("rpg/gear_perks", "MAX_DAMAGE_REDUCTION"))
			return minf(cap, maxf(reduction, reduction + warded / 100.0))
	return reduction


## True if any worn item carries [param perk_id].
static func has_perk(worn: Array[ItemState], perk_id: String) -> bool:
	for item: ItemState in worn:
		if item.perks.has(perk_id):
			return true
	return false


## Last Stand: once per combat a lethal hit leaves the wearer at 1 HP. Returns the damage to
## apply; [param already_used] says whether it has fired since the last battle started (the
## caller keeps that flag and sets it when the returned damage is smaller than asked).
static func last_stand_damage(worn: Array[ItemState], hp_before: int, damage: int, already_used: bool) -> int:
	if damage >= hp_before and hp_before > 0 and not already_used and has_perk(worn, "last_stand"):
		return hp_before - 1
	return damage
