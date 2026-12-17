class_name ItemGenerator
extends RefCounted
## Random gear: weapons, armour, shields, focuses and jewellery, and enemy drops.
## Ported from the Python items.py generate_item and generate_drop. Every roll uses the
## [GameRng] passed in, so the same seed makes the same item.
##
## Stats on an item are spread by the class's stat weights. Leadership only rolls on helmets,
## necklaces and capes (STAT_SLOT_LIMITS in data/rpg/constants.json).

const ITEMS: String = "rpg/items"
const CONSTANTS: String = "rpg/constants"
const TABLES: String = "rpg/rpg_tables"


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func _items(key: String) -> Variant:
	return _data().value(ITEMS, key)


static func _table(key: String) -> Dictionary:
	return _data().dict_value(TABLES, key)


## The row of a "low-high" level-band table ("1-5": {...}) that holds [param item_level], or {}.
static func _band_row(table: Dictionary, item_level: int) -> Dictionary:
	for band: String in table:
		var parts: PackedStringArray = band.split("-")
		if parts.size() == 2 and int(parts[0]) <= item_level and item_level <= int(parts[1]):
			return table[band] as Dictionary
	return {}


# ----- the pieces -----


## The item level: [param item_level] if given (clamped 1 to 100), else a roll between min and max.
static func resolve_item_level(rng: GameRng, item_level: int = -1, min_level: int = 1, max_level: int = 100) -> int:
	var cap: int = _data().int_value(CONSTANTS, "MAX_ITEM_LEVEL")
	if item_level >= 0:
		return clampi(item_level, 1, cap)
	var low: int = clampi(mini(min_level, max_level), 1, cap)
	var high: int = clampi(maxi(min_level, max_level), 1, cap)
	return rng.roll_int(low, high)


## The item-level range that suits a character: 3 below to 5 above their level.
static func item_level_range_for(character: CharacterState) -> Vector2i:
	var cap: int = _data().int_value(CONSTANTS, "MAX_ITEM_LEVEL")
	return Vector2i(maxi(1, character.level - 3), mini(cap, character.level + 5))


## Gear is usable from 10 levels below its item level.
static func requirements_for_item_level(item_level: int) -> Dictionary:
	return {"level": maxi(1, item_level - 10)}


## The lowest and highest stat budget for this item level and quality (Common has none).
static func budget_range(item_level: int, quality: String) -> Vector2i:
	if quality == "Common":
		return Vector2i.ZERO
	var row: Dictionary = _band_row(_table("base_stat_budget"), item_level)
	var pair: Array = row.get(quality, [0, 1]) as Array
	return Vector2i(int(pair[0]), int(pair[1]))


## Spread [param total_points] over 1 to 4 stats picked by weight. Every stat stays possible
## (weights below 0.01 count as 0.01), except stats not allowed on [param slot] (Leadership
## off helmets, necklaces and capes).
static func distribute_stats(total_points: int, weights: Dictionary, rng: GameRng, slot: String = "") -> Dictionary:
	if total_points <= 0:
		return {}
	var pool: Dictionary = {}
	for stat: String in StatFormulas.all_stats():
		var allowed: PackedStringArray = StatFormulas.slots_allowed_for(stat)
		if not slot.is_empty() and not allowed.is_empty() and not allowed.has(slot):
			continue
		pool[stat] = maxf(0.01, float(weights.get(stat, 1.0)))
	var count: int = 1 if total_points == 1 else rng.roll_int(1, mini(4, total_points))
	var chosen: Dictionary = {}
	for i: int in count:
		if pool.is_empty():
			break
		var stat: String = str(rng.pick_weighted(pool))
		chosen[stat] = pool[stat]
		pool.erase(stat)
	var result: Dictionary = {}
	for i: int in total_points:
		var stat: String = str(rng.pick_weighted(chosen))
		result[stat] = int(result.get(stat, 0)) + 1
	return result


## Weapon damage range for an item level and quality; two-handers deal 1.5x.
static func weapon_damage(item_level: int, quality: String, twohanded: bool = false) -> Vector2i:
	var factors: Array = (_items("DAMAGE_FACTORS") as Dictionary).get(quality, [0.5, 0.85]) as Array
	var dmin: int = int(3 + item_level * float(factors[0]) * 1.1)
	var dmax: int = maxi(dmin, int(5 + item_level * float(factors[1]) * 1.15))
	if twohanded:
		var mult: float = float(_items("TWO_HAND_DAMAGE_MULT"))
		dmin = int(dmin * mult)
		dmax = int(dmax * mult)
	return Vector2i(maxi(1, dmin), maxi(1, dmax))


## Armour for a piece: (24 + 2.6 per item level) x quality x armour type x slot x a 0.92-1.08
## roll; shields get 1.15x more.
static func armor_rating(item_level: int, quality: String, armor_type: String, rng: GameRng,
		is_shield: bool = false, slot: String = "chest") -> int:
	var ilvl: int = clampi(item_level, 1, _data().int_value(CONSTANTS, "MAX_ITEM_LEVEL"))
	var slot_key: String = "offhand" if is_shield else slot
	var value: float = (24.0 + ilvl * 2.6) \
		* float((_items("ARMOR_QUALITY_MULT") as Dictionary).get(quality, 1.0)) \
		* float((_items("ARMOR_TYPE_ARMOR_MULT") as Dictionary).get(armor_type, 1.0)) \
		* float((_items("ARMOR_SLOT_MULT") as Dictionary).get(slot_key, 1.0)) \
		* rng.roll_float(0.92, 1.08)
	if is_shield:
		value *= float(_items("SHIELD_ARMOR_MULT"))
	return maxi(1, StatFormulas.round_half_even(value))


## Price in copper: a silver roll from the price band, times the slot's price multiplier.
static func price_copper(item_level: int, quality: String, slot: String, rng: GameRng) -> int:
	var row: Dictionary = _band_row(_table("price_bands_silver"), item_level)
	var band: Array = row.get(quality, [50, 150]) as Array
	var silver: int = rng.roll_int(int(band[0]), int(band[1]))
	var mult: float = float((_items("SLOT_PRICE_MULT") as Dictionary).get(slot, 1.0))
	return maxi(1, int(silver * mult)) * Money.COPPER_PER_SILVER


## Roll a quality from a drop table ("normal", "poi", "elite" or "boss"; rare spawns use boss).
## With [param level], a tier that level may not drop becomes the best one it may.
static func roll_rarity(table_name: String, rng: GameRng, level: int = -1) -> String:
	var key: String = table_name.to_lower()
	if key == "rare" or key == "rarespawn" or key == "rare_spawn":
		key = "boss"
	var tables: Dictionary = _table("rarity_weights")
	var weights: Dictionary = tables.get(key, tables["normal"]) as Dictionary
	var quality: String = str(rng.pick_weighted(weights))
	return quality if level < 0 else Qualities.cap_for_level(quality, level)


## A slot: [param slot] if given (rings become "ring"), else a random one.
static func choose_slot(rng: GameRng, slot: String = "") -> String:
	var slots: PackedStringArray = _data().string_list(CONSTANTS, "CHEF_SLOTS")
	if slot.is_empty():
		return str(rng.pick(Array(slots)))
	var s: String = ItemState.normalize_slot(slot)
	if s == "ring1" or s == "ring2":
		s = "ring"
	return s if slots.has(s) else ""


## An armour type for a slot: back items are cloth or leather, other armour slots any type,
## everything else none.
static func choose_armor_type(slot: String, rng: GameRng, armor_type: String = "") -> String:
	var armor_slots: PackedStringArray = _data().string_list(CONSTANTS, "ARMOR_SLOTS")
	if not armor_slots.has(slot) and slot != "offhand":
		return ""
	if not armor_type.is_empty():
		return armor_type.to_lower()
	if slot == "back":
		return str(rng.pick(["cloth", "leather"]))
	if armor_slots.has(slot):
		return str(rng.pick(Array(_data().string_list(CONSTANTS, "ARMOR_TYPES"))))
	return ""


static func item_name(quality: String, slot: String, armor_type: String, is_shield: bool, rng: GameRng) -> String:
	var prefixes: Array = (_items("PREFIXES") as Dictionary).get(quality, ["Strange"]) as Array
	var prefix: String = str(rng.pick(prefixes))
	var pool: Array
	if slot == "offhand":
		pool = _items("SHIELD_NAMES") as Array if is_shield else _items("FOCUS_NAMES") as Array
	else:
		pool = _table("item_names").get(slot, [slot.capitalize()]) as Array
	var base: String = str(rng.pick(pool))
	if not armor_type.is_empty() and _data().string_list(CONSTANTS, "ARMOR_SLOTS").has(slot):
		return "%s %s %s" % [prefix, armor_type.capitalize(), base]
	return "%s %s" % [prefix, base]


# ----- whole items -----


## One random item. Every option may be left out:
## - "item_level", or "min_level"/"max_level", or "character" (suits their level);
## - "quality" (otherwise rolled from the normal drop table, capped by item level);
## - "slot", "armor_type", "is_shield", "damage_type", "damage_stat";
## - "class_id" (or the character's class) for stat weights;
## - "perk_weights" and "roll_push" for crafting.
## Returns null with [param errors] filled when an option is invalid.
static func generate_item(rng: GameRng, options: Dictionary = {}, errors: Array[String] = []) -> ItemState:
	var character: CharacterState = options.get("character") as CharacterState
	var item_level: int
	if not options.has("item_level") and not options.has("min_level") and not options.has("max_level") and character != null:
		var span: Vector2i = item_level_range_for(character)
		item_level = resolve_item_level(rng, -1, span.x, span.y)
	else:
		item_level = resolve_item_level(rng, int(options.get("item_level", -1)), int(options.get("min_level", 1)), int(options.get("max_level", 100)))
	var quality: String
	if options.has("quality"):
		quality = Qualities.normalize(str(options["quality"]), true)
		if quality.is_empty():
			errors.append("\"%s\" isn't a quality." % options["quality"])
			return null
	else:
		quality = roll_rarity("normal", rng, item_level)
	var slot: String = choose_slot(rng, str(options.get("slot", "")))
	if slot.is_empty():
		errors.append("\"%s\" isn't an item slot." % options.get("slot"))
		return null
	var shield: bool = false
	if slot == "offhand":
		shield = bool(options["is_shield"]) if options.has("is_shield") else rng.chance(0.5)
	var requested_damage: String = str(options.get("damage_type", "")).strip_edges().to_lower()
	if not requested_damage.is_empty() and not ["physical", "magical", "hybrid"].has(requested_damage):
		errors.append("\"%s\" isn't a damage type (physical, magical or hybrid)." % requested_damage)
		return null
	var requested_armor: String = str(options.get("armor_type", "")).strip_edges().to_lower()
	if slot == "offhand" and not shield and not requested_armor.is_empty():
		errors.append("A focus can't have an armour type.")
		return null
	if not requested_armor.is_empty():
		var armor_slots: PackedStringArray = _data().string_list(CONSTANTS, "ARMOR_SLOTS")
		if not armor_slots.has(slot) and slot != "offhand":
			errors.append("A %s item can't have an armour type." % slot)
			return null
		if not _data().string_list(CONSTANTS, "ARMOR_TYPES").has(requested_armor):
			errors.append("\"%s\" isn't an armour type." % requested_armor)
			return null
		if slot == "back" and requested_armor != "cloth" and requested_armor != "leather":
			errors.append("Back items may only be cloth or leather.")
			return null
	var armor_type: String = choose_armor_type(slot, rng, requested_armor)
	if slot == "back" and armor_type != "cloth" and armor_type != "leather":
		armor_type = str(rng.pick(["cloth", "leather"]))
	if shield and armor_type.is_empty():
		armor_type = str(rng.pick(Array(_data().string_list(CONSTANTS, "ARMOR_TYPES"))))

	# Stats
	var stats: Dictionary = {}
	if quality != "Common":
		var budget: Vector2i = budget_range(item_level, quality)
		var base: int = rng.roll_int(budget.x, budget.y) if budget.y > 0 or budget.x > 0 else 0
		var mult: float = float((_items("SLOT_STAT_MULT") as Dictionary).get(slot, 1.0))
		if _data().string_list(CONSTANTS, "ARMOR_SLOTS").has(slot) and not armor_type.is_empty():
			mult *= float((_items("ARMOR_TYPE_STAT_MULT") as Dictionary).get(armor_type, 1.0))
		var total: int = maxi(0, StatFormulas.round_half_even(base * mult))
		if total > 0:
			var class_id: String = str(options.get("class_id", character.class_path.class_id() if character != null else ""))
			stats = distribute_stats(total, ClassPathCatalog.stat_weights(class_id), rng, slot)

	# Damage or armour
	var dmin: int = 0
	var dmax: int = 0
	var armor: int = 0
	var damage_type: String = ""
	if slot == "onehand" or slot == "twohand":
		var dmg: Vector2i = weapon_damage(item_level, quality, slot == "twohand")
		dmin = dmg.x
		dmax = dmg.y
		damage_type = StatFormulas.normalize_damage_type(requested_damage)
	elif slot == "offhand":
		if not shield:
			var focus_mult: float = float(_items("FOCUS_DAMAGE_MULT"))
			var fdmg: Vector2i = weapon_damage(item_level, quality, false)
			dmin = maxi(1, StatFormulas.round_half_even(fdmg.x * focus_mult))
			dmax = maxi(dmin, StatFormulas.round_half_even(fdmg.y * focus_mult))
			damage_type = "magical"
		else:
			armor = armor_rating(item_level, quality, armor_type if not armor_type.is_empty() else "plate", rng, true, "offhand")
	elif _data().string_list(CONSTANTS, "ARMOR_SLOTS").has(slot):
		armor = armor_rating(item_level, quality, armor_type if not armor_type.is_empty() else "cloth", rng, false, slot)

	# Weapon style, damage stat and perks
	var damage_stat: String = ""
	var unique: String = ""
	var perks: Dictionary = {}
	var push: float = float(options.get("roll_push", 0.0))
	var unique_effects: Dictionary = _items("WEAPON_DAMAGE_STAT_UNIQUE_EFFECTS") as Dictionary
	var damaging: bool = dmax > 0 and ["onehand", "twohand", "offhand"].has(slot) and not shield
	var requested_stat: String = str(options.get("damage_stat", ""))
	if not requested_stat.is_empty():
		var key: String = StatFormulas.normalize_stat_name(requested_stat)
		if not StatFormulas.is_primary(key):
			errors.append("A damage stat must be a primary stat.")
			return null
		if not damaging:
			errors.append("Only a damaging weapon or focus can have a damage stat.")
			return null
		damage_stat = key
		if key == "Strength":
			if slot == "onehand" or slot == "twohand":
				perks[GearPerks.WEAPON_STYLE_PERK] = GearPerks.roll_value(GearPerks.WEAPON_STYLE_PERK, quality, item_level, rng, push)
		else:
			unique = str(unique_effects.get(key, ""))
	elif (slot == "onehand" or slot == "twohand") and rng.chance(GearPerks.weapon_style_chance(quality)):
		var style: String = str(rng.pick(_items("WEAPON_STYLES") as Array))
		if style == GearPerks.WEAPON_STYLE_PERK:
			perks[GearPerks.WEAPON_STYLE_PERK] = GearPerks.roll_value(GearPerks.WEAPON_STYLE_PERK, quality, item_level, rng, push)
		else:
			damage_stat = str((_items("WEAPON_STYLE_DAMAGE_STATS") as Dictionary)[style])
			unique = str(unique_effects.get(damage_stat, ""))
	perks.merge(GearPerks.roll_item_perks(quality, GearPerks.slot_key(slot, shield), item_level, rng,
		options.get("perk_weights", {}) as Dictionary, push), true)

	var value: int = price_copper(item_level, quality, slot, rng)
	var fields: Dictionary = {
		"name": item_name(quality, slot, armor_type, shield, rng), "slot": slot, "quality": quality,
		"stats": stats, "armor": armor, "damage_min": dmin, "damage_max": dmax, "damage_type": damage_type,
		"armor_type": armor_type, "is_shield": shield, "requirements": requirements_for_item_level(item_level),
		"value_copper": value, "unique_effect": unique, "item_level": item_level, "damage_stat": damage_stat,
		"perks": perks,
	}
	return ItemState.create(fields, errors)


## Items an enemy drops, by drop table:
## - "normal": two tries, each 3 in 8;
## - "poi": two tries, each 2 in 5;
## - "elite": one item, plus a 50% chance of a second;
## - "boss" (and rare spawns): 2 to 4 items.
## Each item's quality is limited by its item level (the creature's level).
static func generate_drop(table_name: String, rng: GameRng, item_level: int = -1, min_level: int = 1, max_level: int = 100) -> Array[ItemState]:
	var key: String = table_name.to_lower()
	if key == "rare" or key == "rarespawn" or key == "rare_spawn":
		key = "boss"
	var count: int = 0
	match key:
		"normal":
			for i: int in 2:
				if rng.roll_int(1, 8) - 6 > 0:
					count += 1
		"poi":
			for i: int in 2:
				if rng.roll_int(1, 5) - 3 > 0:
					count += 1
		"elite":
			count = 1 + (1 if rng.chance(0.5) else 0)
		"boss":
			count = rng.roll_int(1, 3) + 1
	var drops: Array[ItemState] = []
	for i: int in count:
		var level: int = resolve_item_level(rng, item_level, min_level, max_level)
		var item: ItemState = generate_item(rng, {"item_level": level, "quality": roll_rarity(key, rng, level)})
		if item != null:
			drops.append(item)
	return drops
