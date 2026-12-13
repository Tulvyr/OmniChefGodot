class_name EnemyState
extends RefCounted
## One enemy: its type (how it fights), rank, level, stats, gear and HP/mana.
## Ported from the Python enemies.py Enemy. Make random ones with [EnemyGenerator].
##
## Enemies use the same stat formulas as characters, plus their own multipliers: rank and type
## change HP, mana, armour and damage. Their Leadership is always 0 (only commanders use it).
## The True Words effects on incoming damage come with True Words magic (step 3b).

const ENEMIES: String = "rpg/enemies"

var enemy_id: String = ""
var name: String = "Enemy"
## Brute, Skirmisher, Soldier, Tank, Caster, Healer, Controller or Rogue.
var enemy_type: String = "Soldier"
## Minion, Standard, Elite or Boss.
var rank: String = "Standard"
var level: int = 1
## What it is (humanoid, beast, undead...); decides beast-part drops.
var creature_kind: String = "humanoid"
## All 11 stats before gear.
var base_stats: Dictionary = {}
## Slot -> item. "armor_set" is the one statless item that stands for a whole armour set in
## "simplified" mode.
var equipment: Dictionary = {}
## "none", "simplified" or "full".
var equipment_mode: String = "simplified"
var equipment_quality: String = "Rare"
var hp_multiplier: float = 1.0
var mana_multiplier: float = 1.0
var armor_multiplier: float = 1.0
var hp: int = 0
var mana: int = 0
var notes: String = ""
var tags: PackedStringArray = PackedStringArray()
## Whether the Last Stand perk has fired since the last battle started (not saved).
var last_stand_used: bool = false


static func _data() -> GameDataStore:
	return GameDataStore.shared()


static func types() -> PackedStringArray:
	return _data().string_list(ENEMIES, "ENEMY_TYPES")


static func ranks() -> PackedStringArray:
	return _data().string_list(ENEMIES, "ENEMY_RANKS")


static func equipment_modes() -> PackedStringArray:
	return _data().string_list(ENEMIES, "ENEMY_EQUIPMENT_MODES")


static func _match(value: String, options: PackedStringArray) -> String:
	for option: String in options:
		if option.to_lower() == value.strip_edges().to_lower():
			return option
	return ""


## The proper spelling of an enemy type ("brute" -> "Brute"), or "" if it isn't one.
static func normalize_type(value: String) -> String:
	return _match(value, types())


static func normalize_rank(value: String) -> String:
	return _match(value, ranks())


static func normalize_equipment_mode(value: String) -> String:
	return _match(value, equipment_modes())


## A new enemy from [param fields] (the same keys as [method to_dict]); missing HP and mana start
## full. Returns null with [param errors] filled when something is invalid.
static func create(fields: Dictionary, errors: Array[String] = []) -> EnemyState:
	var start_errors: int = errors.size()
	var e: EnemyState = EnemyState.new()
	e.name = str(fields.get("name", "Enemy"))
	e.enemy_id = str(fields.get("enemy_id", ""))
	e.enemy_type = normalize_type(str(fields.get("enemy_type", "Soldier")))
	if e.enemy_type.is_empty():
		errors.append("\"%s\" isn't an enemy type." % fields.get("enemy_type"))
	e.rank = normalize_rank(str(fields.get("rank", "Standard")))
	if e.rank.is_empty():
		errors.append("\"%s\" isn't an enemy rank." % fields.get("rank"))
	e.creature_kind = Creatures.normalize(str(fields.get("creature_kind", Creatures.default_kind())))
	if e.creature_kind.is_empty():
		errors.append("\"%s\" isn't a creature kind." % fields.get("creature_kind"))
	e.level = clampi(int(fields.get("level", 1)), 1, Progression.max_level())
	e.equipment_mode = normalize_equipment_mode(str(fields.get("equipment_mode", "simplified")))
	if e.equipment_mode.is_empty():
		errors.append("\"%s\" isn't an equipment mode." % fields.get("equipment_mode"))
	e.equipment_quality = Qualities.normalize(str(fields.get("equipment_quality", "Rare")), true)
	if e.equipment_quality.is_empty():
		errors.append("\"%s\" isn't a quality." % fields.get("equipment_quality"))
	e.hp_multiplier = float(fields.get("hp_multiplier", 1.0))
	e.mana_multiplier = float(fields.get("mana_multiplier", 1.0))
	e.armor_multiplier = float(fields.get("armor_multiplier", 1.0))
	for multiplier: float in [e.hp_multiplier, e.mana_multiplier, e.armor_multiplier]:
		if is_nan(multiplier) or is_inf(multiplier) or multiplier < 0.0:
			errors.append("Enemy multipliers must be finite and not negative.")
			break
	var stats: Dictionary = fields.get("base_stats", {}) as Dictionary
	for stat: String in StatFormulas.all_stats():
		e.base_stats[stat] = maxi(0, int(stats.get(stat, 0)))
	var gear: Dictionary = fields.get("equipment", {}) as Dictionary
	for slot: Variant in gear:
		var item: ItemState = gear[slot] as ItemState if gear[slot] is ItemState else ItemState.from_dict(gear[slot] as Dictionary)
		if item != null:
			e.equipment[str(slot)] = item
	e.notes = str(fields.get("notes", ""))
	for tag: Variant in fields.get("tags", []):
		e.tags.append(str(tag))
	if errors.size() > start_errors:
		return null
	e.hp = e.max_hp() if not fields.has("hp") or fields["hp"] == null else clampi(int(fields["hp"]), 0, e.max_hp())
	e.mana = e.max_mana() if not fields.has("mana") or fields["mana"] == null else clampi(int(fields["mana"]), 0, e.max_mana())
	return e


# ----- stats -----


func worn_items() -> Array[ItemState]:
	var result: Array[ItemState] = []
	for slot: String in equipment:
		result.append(equipment[slot] as ItemState)
	return result


func stat_bonuses() -> Dictionary:
	var totals: Dictionary = StatFormulas.zero_stats()
	for item: ItemState in worn_items():
		for stat: String in item.stats:
			if totals.has(stat):
				totals[stat] = int(totals[stat]) + int(item.stats[stat])
	return totals


## All 11 stats with gear and stat perks.
func total_stats() -> Dictionary:
	var gear: Dictionary = stat_bonuses()
	var result: Dictionary = {}
	for stat: String in StatFormulas.all_stats():
		result[stat] = int(base_stats.get(stat, 0)) + int(gear.get(stat, 0))
	return GearPerks.apply_stat_perks(worn_items(), result)


func total_stat(stat: String) -> int:
	return int(total_stats().get(stat, 0))


func total_armor() -> int:
	var raw: int = 0
	for item: ItemState in worn_items():
		raw += maxi(0, item.armor)
	return GearPerks.apply_armor(worn_items(), maxi(0, StatFormulas.round_half_even(raw * maxf(0.0, armor_multiplier))))


func max_hp() -> int:
	var base_hp: float = _data().float_value("rpg/constants", "BASE_HP")
	var value: int = maxi(1, StatFormulas.round_half_even((base_hp + total_stat("Vitality") * 10) * maxf(0.05, hp_multiplier)
		* StatFormulas.hp_pacing_multiplier(level) * StatFormulas.enemy_hp_pacing_multiplier(level, rank)))
	return GearPerks.apply_max_hp(worn_items(), value)


func max_mana() -> int:
	var value: int = 0
	if mana_multiplier > 0.0:
		var base_mana: float = _data().float_value("rpg/constants", "BASE_MANA")
		value = maxi(0, StatFormulas.round_half_even((base_mana + total_stat("Intellect") * 15) * mana_multiplier))
	return GearPerks.apply_max_mana(worn_items(), value)


func physical_dr() -> float:
	return GearPerks.damage_reduction(worn_items(), StatFormulas.physical_dr(total_armor()))


func magic_dr() -> float:
	return GearPerks.damage_reduction(worn_items(), StatFormulas.magic_dr(total_stat("Resilience")), "magical")


func versatility_in() -> float:
	return StatFormulas.versatility_in(total_stat("Versatility"))


# ----- HP and mana -----


func is_alive() -> bool:
	return hp > 0


## Take a hit. With [param mitigate], armour, Resilience and Versatility reduce it first.
## Returns the HP actually lost.
func take_damage(amount: float, damage_type: String = "physical", mitigate: bool = true) -> int:
	var damage: int
	if mitigate:
		var reduced: float = StatFormulas.mitigated_amount(maxf(0.0, amount), damage_type, physical_dr(), magic_dr(), versatility_in())
		damage = maxi(0, StatFormulas.round_half_even(reduced))
		var allowed: int = GearPerks.last_stand_damage(worn_items(), hp, damage, last_stand_used)
		if allowed < damage:
			last_stand_used = true
		damage = allowed
	else:
		damage = maxi(0, StatFormulas.round_half_even(amount))
	var before: int = hp
	hp = maxi(0, hp - damage)
	return before - hp


func heal(amount: float) -> int:
	var before: int = hp
	hp = mini(max_hp(), hp + maxi(0, StatFormulas.round_half_even(amount)))
	return hp - before


func spend_mana(amount: float) -> int:
	var spent: int = mini(mana, maxi(0, StatFormulas.round_half_even(amount)))
	mana -= spent
	return spent


func restore_mana(amount: float) -> int:
	var before: int = mana
	mana = mini(max_mana(), mana + maxi(0, StatFormulas.round_half_even(amount)))
	return mana - before


func full_restore() -> void:
	hp = max_hp()
	mana = max_mana()


func clamp_resources() -> void:
	hp = clampi(hp, 0, max_hp())
	mana = clampi(mana, 0, max_mana())


# ----- damage dealt -----


func weapon() -> ItemState:
	if equipment.get("twohand") != null:
		return equipment["twohand"] as ItemState
	return equipment.get("onehand") as ItemState


## The weapon's damage range; a magical weapon adds a focus in the offhand.
func weapon_damage_range() -> Vector2i:
	var main: ItemState = weapon()
	if main == null:
		return Vector2i.ZERO
	var low: int = main.damage_min
	var high: int = main.damage_max
	if main.damage_type == "magical":
		var focus: ItemState = equipment.get("offhand") as ItemState
		if focus != null and not focus.is_shield and focus.damage_max > 0:
			low += focus.damage_min
			high += focus.damage_max
	return Vector2i(low, high)


func roll_weapon_base_damage(rng: GameRng) -> int:
	var span: Vector2i = weapon_damage_range()
	if span.y <= 0:
		return 0
	return rng.roll_int(maxi(0, span.x), maxi(span.x, span.y))


## The same Strength/Intellect plus Mastery/Versatility model as characters, times the rank's
## damage multiplier.
func compute_outgoing_damage(base_damage: float, damage_type: String = "physical", is_skill: bool = false) -> float:
	var stats: Dictionary = total_stats()
	var mastery: float = GearPerks.perk_mastery(worn_items(), float(stats["Mastery"]), is_skill)
	var raw: float = StatFormulas.outgoing_damage(base_damage, damage_type, float(stats["Strength"]),
		float(stats["Intellect"]), mastery, float(stats["Versatility"]), is_skill)
	return raw * StatFormulas.enemy_rank_damage_multiplier(rank)


func roll_weapon_damage(rng: GameRng, is_skill: bool = false) -> int:
	var main: ItemState = weapon()
	if main == null:
		return 0
	var damage: float = compute_outgoing_damage(roll_weapon_base_damage(rng), main.damage_type if not main.damage_type.is_empty() else "physical", is_skill)
	return StatFormulas.round_half_even(damage * StatFormulas.weapon_damage_pacing_multiplier(level))


# ----- display and saving -----


func status_block(compact: bool = false) -> String:
	var top_hp: int = max_hp()
	var top_mana: int = max_mana()
	if compact:
		var state: String = "DEAD" if not is_alive() else "%d/%d HP" % [hp, top_hp]
		var mana_text: String = " | %d/%d Mana" % [mana, top_mana] if top_mana > 0 else ""
		return "%s %s — L%d %s %s — %s%s" % [enemy_id if not enemy_id.is_empty() else "-", name, level, rank, enemy_type, state, mana_text]
	var stats: Dictionary = total_stats()
	var armor: int = total_armor()
	var primaries: PackedStringArray = PackedStringArray()
	for stat: String in StatFormulas.primary_stats():
		primaries.append("%s %d" % [stat, int(stats[stat])])
	var secondaries: PackedStringArray = PackedStringArray()
	for stat: String in StatFormulas.secondary_stats():
		secondaries.append("%s %d" % [stat, int(stats[stat])])
	var lines: PackedStringArray = PackedStringArray([
		"=== %s (%s) ===" % [name, enemy_id if not enemy_id.is_empty() else "untracked"],
		"Level %d | %s %s" % [level, rank, enemy_type],
		"HP %d/%d | Mana %d/%d" % [hp, top_hp, mana, top_mana],
		"Primary: " + ", ".join(primaries),
		"Secondary: " + ", ".join(secondaries),
		"Armor %d | Physical DR %.1f%% | Magic DR %.1f%%" % [armor, StatFormulas.physical_dr(armor) * 100.0,
			StatFormulas.magic_dr(int(stats["Resilience"])) * 100.0],
		"Equipment mode: %s | Quality: %s" % [equipment_mode, equipment_quality],
		"Equipment:",
	])
	if equipment.is_empty():
		lines.append("  (none)")
	for slot: String in equipment:
		var item: ItemState = equipment[slot] as ItemState
		var bonus: String = item.bonus_text()
		lines.append("  %s: [%s] %s — %s" % [slot, item.quality, item.name, bonus if not bonus.is_empty() else "no bonus"])
	if not notes.is_empty():
		lines.append("Notes:")
		lines.append(notes)
	return "\n".join(lines)


func to_dict() -> Dictionary:
	var gear: Dictionary = {}
	for slot: String in equipment:
		gear[slot] = (equipment[slot] as ItemState).to_dict()
	return {
		"enemy_id": enemy_id, "name": name, "enemy_type": enemy_type, "rank": rank, "level": level,
		"creature_kind": creature_kind, "base_stats": base_stats.duplicate(), "equipment": gear,
		"equipment_mode": equipment_mode, "equipment_quality": equipment_quality,
		"hp_multiplier": hp_multiplier, "mana_multiplier": mana_multiplier, "armor_multiplier": armor_multiplier,
		"hp": hp, "mana": mana, "notes": notes, "tags": Array(tags),
	}


## Rebuild an enemy from [method to_dict]; null if the save is invalid.
static func from_dict(data: Dictionary, errors: Array[String] = []) -> EnemyState:
	return create(data, errors)
