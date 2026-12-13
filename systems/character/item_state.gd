class_name ItemState
extends RefCounted
## One item: a weapon, a piece of armour, a shield or focus, jewellery, or a stack of a material.
## Ported from the Python Item class, with the same rules:
## - offhand items are either shields (armour, no damage) or focuses (magical damage bonus,
##   no armour);
## - back items may only be cloth or leather;
## - a damage stat or weapon type only goes on a damaging weapon or focus;
## - only material stacks have a quantity above 1, and they can't be equipped.
##
## Build one with [method create], which checks every rule and returns null with the reasons.

const CONSTANTS: String = "rpg/constants"

var name: String = ""
## An equipment slot, "ring" for any ring, or "none".
var slot: String = "none"
var quality: String = "Common"
## Stat name -> bonus.
var stats: Dictionary = {}
var armor: int = 0
var damage_min: int = 0
var damage_max: int = 0
## "physical", "magical" or "hybrid"; "" for items that deal no damage.
var damage_type: String = ""
## "cloth", "leather", "mail" or "plate"; "" for none.
var armor_type: String = ""
var is_shield: bool = false
## Requirement -> value: "level", "class", or a stat name.
var requirements: Dictionary = {}
var value_copper: int = 0
var unique_effects: Array[String] = []
var description: String = ""
var item_level: int = 0
## A primary stat that replaces the normal damage stat, or "".
var damage_stat: String = ""
## A weapon type from the item names (for example "Longbow"), or "".
var weapon_type: String = ""
## Gear perk id -> rolled value.
var perks: Dictionary = {}
## For a material stack: the city resource id. "" for normal items.
var resource_id: String = ""
var quantity: int = 1


static func _data() -> GameDataStore:
	return GameDataStore.shared()


## The proper slot for a slot name or alias ("cape" -> "back", "rings" -> "ring").
static func normalize_slot(raw_slot: String) -> String:
	var s: String = raw_slot.to_lower().replace(" ", "").replace("-", "").replace("_", "")
	if s.is_empty():
		return "none"
	if s == "ring" or s == "rings":
		return "ring"
	return str(_data().dict_value(CONSTANTS, "SLOT_ALIASES").get(s, s))


## The proper weapon type and its slot ("onehand"/"twohand"), or [] if unknown.
static func resolve_weapon_type(raw: String) -> Array:
	var names: Dictionary = _data().dict_value("rpg/rpg_tables", "item_names")
	for weapon_slot: String in ["onehand", "twohand"]:
		for weapon: Variant in names.get(weapon_slot, []):
			if str(weapon).to_lower() == raw.strip_edges().to_lower():
				return [str(weapon), weapon_slot]
	return []


## An item from a dictionary of fields (the same keys as [method to_dict]), or null with the
## reasons added to [param errors].
static func create(fields: Dictionary, errors: Array[String] = []) -> ItemState:
	var start_errors: int = errors.size()
	var item: ItemState = ItemState.new()
	item.name = str(fields.get("name", "")).strip_edges()
	if item.name.is_empty():
		errors.append("An item needs a name.")
	item.slot = normalize_slot(str(fields.get("slot", "none")))
	var valid_slots: PackedStringArray = _data().string_list(CONSTANTS, "EQUIPMENT_SLOTS")
	valid_slots.append_array(PackedStringArray(["ring", "none"]))
	if item.slot == "ring1" or item.slot == "ring2":
		item.slot = "ring"
	if not valid_slots.has(item.slot):
		errors.append("\"%s\" isn't an item slot." % fields.get("slot"))
	item.quality = Qualities.normalize(str(fields.get("quality", "Common")), true)
	if item.quality.is_empty():
		errors.append("\"%s\" isn't a quality." % fields.get("quality"))
	var raw_stats: Dictionary = fields.get("stats", {}) as Dictionary
	for raw_stat: Variant in raw_stats:
		var stat: String = StatFormulas.normalize_stat_name(str(raw_stat))
		if stat.is_empty():
			errors.append("\"%s\" isn't a stat." % raw_stat)
			continue
		item.stats[stat] = int(item.stats.get(stat, 0)) + int(raw_stats[raw_stat])
	item.armor = int(fields.get("armor", 0))
	item.damage_min = int(fields.get("damage_min", 0))
	item.damage_max = int(fields.get("damage_max", 0))
	if item.armor < 0:
		errors.append("Armour can't be negative.")
	if item.damage_min < 0 or item.damage_max < 0:
		errors.append("Damage can't be negative.")
	if item.damage_min > item.damage_max:
		errors.append("Minimum damage can't be above maximum damage.")
	item.is_shield = bool(fields.get("is_shield", false))
	if item.damage_max <= 0:
		item.damage_type = ""
	elif item.slot == "offhand" and not item.is_shield:
		item.damage_type = "magical"  # a focus is always a magical bonus
	else:
		item.damage_type = StatFormulas.normalize_damage_type(str(fields.get("damage_type", "physical")))
	var raw_armor_type: Variant = fields.get("armor_type")
	if raw_armor_type != null and not str(raw_armor_type).is_empty():
		item.armor_type = str(raw_armor_type).strip_edges().to_lower()
		if not _data().string_list(CONSTANTS, "ARMOR_TYPES").has(item.armor_type):
			errors.append("\"%s\" isn't an armour type." % raw_armor_type)
	if item.is_shield and item.slot != "offhand":
		errors.append("Shields go in the offhand slot.")
	if item.is_shield and item.damage_max > 0:
		errors.append("Shields can't deal damage.")
	if item.slot == "offhand" and not item.is_shield and item.armor > 0:
		errors.append("A focus can't give armour.")
	if not item.armor_type.is_empty():
		var armor_slots: PackedStringArray = _data().string_list(CONSTANTS, "ARMOR_SLOTS")
		if item.slot == "back" and item.armor_type != "cloth" and item.armor_type != "leather":
			errors.append("Back items can only be cloth or leather.")
		if not armor_slots.has(item.slot) and item.slot != "offhand" and item.slot != "none":
			errors.append("A %s item can't have an armour type." % item.slot)
		if item.slot == "offhand" and not item.is_shield:
			errors.append("A focus can't have an armour type.")
	var raw_requirements: Dictionary = fields.get("requirements", {}) as Dictionary
	for key: Variant in raw_requirements:
		var need: Variant = raw_requirements[key]
		# JSON brings every number back as a float; requirements are whole numbers or a class name.
		item.requirements[str(key)] = int(need) if need is float else need
	item.value_copper = int(fields.get("value_copper", 0))
	if item.value_copper < 0:
		errors.append("Value can't be negative.")
	var effects: Array = []
	if fields.get("unique_effects") is Array:
		effects = fields["unique_effects"] as Array
	elif not str(fields.get("unique_effect", "")).strip_edges().is_empty():
		effects = [str(fields["unique_effect"])]
	for effect: Variant in effects:
		var text: String = str(effect).strip_edges()
		if not text.is_empty() and not item.unique_effects.any(func(e: String) -> bool: return e.to_lower() == text.to_lower()):
			item.unique_effects.append(text)
	item.description = str(fields.get("description", ""))
	item.item_level = int(fields.get("item_level", 0))
	var max_item_level: int = _data().int_value(CONSTANTS, "MAX_ITEM_LEVEL")
	if item.item_level < 0 or item.item_level > max_item_level:
		errors.append("Item level must be 0 to %d." % max_item_level)
	var damaging: bool = item.damage_max > 0 and ["onehand", "twohand", "offhand"].has(item.slot) and not item.is_shield
	var raw_damage_stat: String = str(fields.get("damage_stat", "")) if fields.get("damage_stat") != null else ""
	if not raw_damage_stat.is_empty():
		item.damage_stat = StatFormulas.normalize_stat_name(raw_damage_stat)
		if not StatFormulas.is_primary(item.damage_stat):
			errors.append("A damage stat must be a primary stat.")
		elif not damaging:
			errors.append("Only a damaging weapon or focus can have a damage stat.")
	var raw_weapon_type: String = str(fields.get("weapon_type", "")) if fields.get("weapon_type") != null else ""
	if not raw_weapon_type.is_empty():
		var resolved: Array = resolve_weapon_type(raw_weapon_type)
		if resolved.is_empty():
			errors.append("\"%s\" isn't a weapon type." % raw_weapon_type)
		elif str(resolved[1]) != item.slot:
			errors.append("A %s goes in the %s slot." % [resolved[0], resolved[1]])
		elif item.damage_max <= 0:
			errors.append("Only a damaging weapon can have a weapon type.")
		else:
			item.weapon_type = str(resolved[0])
	var perk_errors: Array[String] = []
	item.perks = GearPerks.validate(fields.get("perks", {}) as Dictionary, perk_errors)
	errors.append_array(perk_errors)
	var raw_resource: String = str(fields.get("resource_id", "")) if fields.get("resource_id") != null else ""
	item.quantity = int(fields.get("quantity", 1))
	if item.quantity < 1:
		errors.append("Quantity must be at least 1.")
	if not raw_resource.strip_edges().is_empty():
		item.resource_id = raw_resource.strip_edges().to_lower()
		if item.slot != "none":
			errors.append("A material stack can't be equipped.")
	elif item.quantity != 1:
		errors.append("Only material stacks can have a quantity above 1.")
	return item if errors.size() == start_errors else null


func is_material_stack() -> bool:
	return not resource_id.is_empty()


## A focus: an offhand that adds magical damage.
func is_focus() -> bool:
	return slot == "offhand" and not is_shield and damage_max > 0


## What a merchant pays: 40% of the value (per unit, times the quantity).
func sell_value_copper() -> int:
	return int(value_copper * quantity * _data().float_value("rpg/items", "SELL_VALUE_FRACTION"))


## One line describing the item's bonuses, like the Python bonus_text.
func bonus_text() -> String:
	var bits: PackedStringArray = PackedStringArray()
	for stat: String in stats:
		if int(stats[stat]) != 0:
			bits.append("%s %+d" % [stat, int(stats[stat])])
	if not armor_type.is_empty():
		bits.append(armor_type)
	if is_shield:
		bits.append("shield")
	if armor > 0:
		bits.append("Armor %d" % armor)
	if damage_max > 0:
		var label: String = "Focus bonus" if is_focus() else "Dmg"
		bits.append("%s %d-%d (%s)" % [label, damage_min, damage_max, damage_type])
	if not unique_effects.is_empty():
		bits.append(" | ".join(unique_effects))
	bits.append_array(GearPerks.item_perk_texts(self))
	return ", ".join(bits)


func to_dict() -> Dictionary:
	var data: Dictionary = {
		"name": name, "slot": slot, "quality": quality, "stats": stats.duplicate(),
		"armor": armor, "damage_min": damage_min, "damage_max": damage_max, "damage_type": damage_type,
		"armor_type": armor_type, "is_shield": is_shield, "requirements": requirements.duplicate(true),
		"value_copper": value_copper, "unique_effects": unique_effects.duplicate(),
		"description": description, "item_level": item_level,
	}
	if not damage_stat.is_empty():
		data["damage_stat"] = damage_stat
	if not weapon_type.is_empty():
		data["weapon_type"] = weapon_type
	if not perks.is_empty():
		data["perks"] = perks.duplicate()
	if is_material_stack():
		data["resource_id"] = resource_id
		data["quantity"] = quantity
	return data


static func from_dict(data: Dictionary) -> ItemState:
	return create(data)


func duplicate_item() -> ItemState:
	return create(to_dict())
