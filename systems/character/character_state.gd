class_name CharacterState
extends RefCounted
## One character: the player, an Adventurer or a Champion. They all share this model [S1].
##
## Ported from the Python character.py: identity, stats, level and XP, free points, noble title,
## money, Renown, HP and mana, advancement skills, inventory and equipment.
##
## Actions return an [ActionResult] instead of crashing, so a screen can show what went wrong.

signal leveled_up(new_level: int)
signal stats_changed

const CONTROLLER_PLAYER: String = "player"
const CONTROLLER_NPC: String = "npc"
const LIFE_ALIVE: String = "alive"
const LIFE_DECEASED: String = "deceased"
const CONSTANTS: String = "rpg/constants"

## A stable id once the game owns this character ("" while it's a loose test character).
var character_id: String = ""
var name: String = "Unnamed"
## "player" or "npc".
var controller: String = CONTROLLER_PLAYER
## "alive" or "deceased".
var life_status: String = LIFE_ALIVE

var level: int = 1
## XP banked toward the next level.
var experience: int = 0
## Points to spend on any stat, Leadership included. One is gained per level.
var free_points: int = 0
## Noble title (Commoner up to King or Queen). Separate from Renown.
var title: String = "Commoner"
## Origin, discipline, class, subclass, Exotic and later choices.
var class_path: ClassPath = ClassPath.new()
## Fame, earned and never spent. Its rank comes from [method renown_title].
var renown: int = 0
var money_copper: int = 0
var crafting_xp: int = 0

## Stat points the character owns, before gear and other bonuses. Every one of the 11 stats.
var base_stats: Dictionary = {}

var hp: int = 0
var mana: int = 0

## Advancement skills. Their stat points are already in [member base_stats].
var skills: Array[SkillState] = []

## Ids of the True Words this character knows. Anyone can cast the ones they know.
var true_words: PackedStringArray = PackedStringArray()

## Carried items. The limit can be passed when unequipping (the extra is flagged as overflow).
var inventory: Array[ItemState] = []
var inventory_limit: int = 10
## Equipment slot -> worn item (or null). Rings sit in ring1 and ring2.
var equipped: Dictionary = {}
## Potions and other consumables: id -> quantity. They take no inventory slot.
var consumables: Dictionary = {}


func _init(name_: String = "Unnamed") -> void:
	name = name_
	for stat: String in StatFormulas.primary_stats():
		base_stats[stat] = 10
	for stat: String in StatFormulas.secondary_stats():
		base_stats[stat] = 0
	inventory_limit = GameDataStore.shared().int_value(CONSTANTS, "DEFAULT_INVENTORY_LIMIT")
	for equip_slot: String in GameDataStore.shared().string_list(CONSTANTS, "EQUIPMENT_SLOTS"):
		equipped[equip_slot] = null


static func _data() -> GameDataStore:
	return GameDataStore.shared()


# ----- creation -----


## Roll each primary stat between PRIMARY_STAT_MIN and PRIMARY_STAT_MAX (1 to 6).
func roll_primary_stats(rng: GameRng) -> void:
	var low: int = _data().int_value(CONSTANTS, "PRIMARY_STAT_MIN")
	var high: int = _data().int_value(CONSTANTS, "PRIMARY_STAT_MAX")
	for stat: String in StatFormulas.primary_stats():
		base_stats[stat] = rng.roll_int(low, high)
	stats_changed.emit()


## Finish a new character: roll stats (unless told not to), hand out starting money for the
## title, and fill HP and mana.
func finalize_new_character(rng: GameRng, roll_stats: bool = true) -> void:
	if roll_stats:
		roll_primary_stats(rng)
	money_copper = Titles.starting_money(title)
	full_heal()


# ----- stats -----


## Stat bonuses from worn gear (the items' own stats, before perks). Every stat is present.
func stat_bonuses() -> Dictionary:
	var totals: Dictionary = StatFormulas.zero_stats()
	for item: ItemState in worn_items():
		for stat: String in item.stats:
			if totals.has(stat):
				totals[stat] = int(totals[stat]) + int(item.stats[stat])
	return totals


## Every stat: base, plus gear, then gear perks.
func total_stats() -> Dictionary:
	var bonuses: Dictionary = stat_bonuses()
	var totals: Dictionary = {}
	for stat: String in StatFormulas.all_stats():
		totals[stat] = int(base_stats.get(stat, 0)) + int(bonuses.get(stat, 0))
	return GearPerks.apply_stat_perks(worn_items(), totals)


func total_stat(stat: String) -> int:
	return int(total_stats().get(stat, 0))


## Armour from worn gear, with perks.
func total_armor() -> int:
	var raw: int = 0
	for item: ItemState in worn_items():
		raw += item.armor
	return GearPerks.apply_armor(worn_items(), raw)


func max_hp() -> int:
	return GearPerks.apply_max_hp(worn_items(), StatFormulas.max_hp(total_stat("Vitality"), level))


func max_mana() -> int:
	return GearPerks.apply_max_mana(worn_items(), StatFormulas.max_mana(total_stat("Intellect")))


func physical_dr() -> float:
	return GearPerks.damage_reduction(worn_items(), StatFormulas.physical_dr(total_armor()))


func magic_dr() -> float:
	return GearPerks.damage_reduction(worn_items(), StatFormulas.magic_dr(total_stat("Resilience")), "magical")


func versatility_in() -> float:
	return StatFormulas.versatility_in(total_stat("Versatility"))


func hp5() -> float:
	return StatFormulas.hp5(total_stat("Will"))


func mp5() -> float:
	return StatFormulas.mp5(total_stat("Will"))


func attack_speed_multiplier() -> float:
	return StatFormulas.attack_speed_multiplier(total_stat("Agility"))


func clamp_resources() -> void:
	hp = clampi(hp, 0, max_hp())
	mana = clampi(mana, 0, max_mana())


func full_heal() -> void:
	hp = max_hp()
	mana = max_mana()


# ----- life and control -----


func is_alive() -> bool:
	return life_status == LIFE_ALIVE


func is_player_controlled() -> bool:
	return controller == CONTROLLER_PLAYER


func set_controller(new_controller: String) -> ActionResult:
	if new_controller != CONTROLLER_PLAYER and new_controller != CONTROLLER_NPC:
		return ActionResult.failure("Unknown controller \"%s\"; use player or npc." % new_controller)
	controller = new_controller
	return ActionResult.success()


func mark_deceased() -> void:
	life_status = LIFE_DECEASED


func mark_alive() -> void:
	life_status = LIFE_ALIVE


# ----- levels and XP -----


## Gain up to [param times] levels. Each level gives 1 free point; stats don't rise on their own.
## Stops early at the level cap or, when the skill rule is on, when skills are missing.
func level_up(times: int = 1) -> ActionResult:
	if times < 0:
		return ActionResult.failure("Can't gain a negative number of levels.")
	var gained: int = 0
	var blocked: String = ""
	var cap: int = Progression.max_level()
	var needs_skills: bool = bool(_data().value(CONSTANTS, "LEVEL_UP_REQUIRES_ADVANCEMENT_SKILLS"))
	for i: int in times:
		if level >= cap:
			blocked = "%s is already at the level cap (%d)." % [name, cap]
			break
		var need: int = Progression.skills_required_for_level(level + 1) if needs_skills else 0
		if advancement_skill_count() < need:
			blocked = "%s needs %d advancement skills to reach level %d." % [name, need, level + 1]
			break
		level += 1
		free_points += 1
		gained += 1
	if times > 0:
		clamp_resources()
	if gained > 0:
		leveled_up.emit(level)
		stats_changed.emit()
	var details: Dictionary = {"gained": gained, "level": level, "free_points": free_points, "blocked": blocked}
	if gained == 0 and not blocked.is_empty():
		return ActionResult.failure(blocked, details)
	return ActionResult.success("%s is now level %d." % [name, level], details)


## How many advancement skills the character has.
func advancement_skill_count() -> int:
	return skills.size()


func experience_to_next_level() -> int:
	return Progression.experience_to_next_level(level)


## Bank [param amount] XP and gain every level it pays for. If a level is blocked, the XP stays
## banked until a later call. At the level cap no XP is banked.
func gain_experience(amount: int) -> ActionResult:
	if amount < 0:
		return ActionResult.failure("Can't gain negative XP.")
	var start_level: int = level
	var cap: int = Progression.max_level()
	if level < cap:
		experience += amount
	var blocked: String = ""
	while level < cap and experience >= Progression.experience_to_next_level(level):
		var cost: int = Progression.experience_to_next_level(level)
		var result: ActionResult = level_up(1)
		if not result.ok:
			blocked = result.message
			break
		experience -= cost
	if level >= cap:
		experience = 0
	return ActionResult.success("", {
		"gained": amount,
		"levels_gained": level - start_level,
		"level": level,
		"experience": experience,
		"to_next_level": Progression.experience_to_next_level(level),
		"blocked": blocked,
	})


## Spend free points: [param allocations] maps stat names (any spelling) to points. Nothing is
## spent unless the whole request is valid and affordable.
func spend_free_points(allocations: Dictionary) -> ActionResult:
	var total: int = 0
	var normalized: Dictionary = {}
	for raw_stat: Variant in allocations:
		var points: int = int(allocations[raw_stat])
		if points < 0:
			return ActionResult.failure("Can't spend a negative number of points.")
		if points == 0:
			continue
		var stat: String = StatFormulas.normalize_stat_name(str(raw_stat))
		if stat.is_empty():
			return ActionResult.failure("\"%s\" isn't a stat." % raw_stat)
		normalized[stat] = int(normalized.get(stat, 0)) + points
		total += points
	if total > free_points:
		return ActionResult.failure("Not enough free points: you have %d, need %d." % [free_points, total])
	for stat: String in normalized:
		base_stats[stat] = int(base_stats.get(stat, 0)) + int(normalized[stat])
	free_points -= total
	clamp_resources()
	if total > 0:
		stats_changed.emit()
	return ActionResult.success("Spent %d point(s)." % total, {"spent": total, "free_points": free_points})


# ----- skills -----


func find_skill(skill_name: String) -> SkillState:
	for skill: SkillState in skills:
		if skill.name.to_lower() == skill_name.strip_edges().to_lower():
			return skill
	return null


## Learn a new advancement skill at rank 1. Its stat gains the rank 1 points (4) at once.
func gain_skill(skill_name: String, stat: String, description: String = "", quality: String = "Common",
		damage_stat: String = "") -> ActionResult:
	var errors: Array[String] = []
	var skill: SkillState = SkillState.create(skill_name, stat, description, 1, quality, damage_stat, errors)
	if skill == null:
		return ActionResult.failure(" ".join(errors))
	return add_skill(skill)


## Add a skill at its current rank, applying every point its ranks give.
func add_skill(skill: SkillState) -> ActionResult:
	if find_skill(skill.name) != null:
		return ActionResult.failure("%s already knows %s." % [name, skill.name])
	var points: int = skill.points_granted()
	_add_stat_points(skill.associated_stat, points)
	skills.append(skill)
	return ActionResult.success("%s learned %s." % [name, skill.name], {"skill": skill, "points": points})


## Raise a skill one rank; its stat gains that rank's points (7, 10, 13 or 16).
func rank_up_skill(skill_name: String) -> ActionResult:
	var skill: SkillState = find_skill(skill_name)
	if skill == null:
		return ActionResult.failure("%s doesn't know %s." % [name, skill_name])
	var max_rank: int = _data().int_value(CONSTANTS, "SKILL_MAX_RANK")
	if skill.rank >= max_rank:
		return ActionResult.failure("%s is already at the top rank (%d)." % [skill.name, max_rank])
	skill.rank += 1
	var points: int = SkillState.points_for_rank(skill.rank)
	_add_stat_points(skill.associated_stat, points)
	return ActionResult.success("%s is now rank %d." % [skill.name, skill.rank], {"skill": skill, "points": points})


## Retrain: remove a skill and take back every point it gave. The level stays, but further
## levels may be blocked until the skill count is met again (when that rule is on).
func remove_skill(skill_name: String) -> ActionResult:
	var skill: SkillState = find_skill(skill_name)
	if skill == null:
		return ActionResult.failure("%s doesn't know %s." % [name, skill_name])
	var points: int = skill.points_granted()
	_add_stat_points(skill.associated_stat, -points)
	skills.erase(skill)
	return ActionResult.success("%s forgot %s." % [name, skill.name], {"skill": skill, "points": points})


func _add_stat_points(stat: String, points: int) -> void:
	base_stats[stat] = int(base_stats.get(stat, 0)) + points
	clamp_resources()
	stats_changed.emit()


# ----- True Words -----


## Learn a True Word by id or word. (Skill books, and the limit on lineages, come later.)
func learn_true_word(word: String) -> ActionResult:
	var id: String = TrueWords.find_id(word)
	if id.is_empty():
		return ActionResult.failure("\"%s\" isn't a True Word." % word)
	if true_words.has(id):
		return ActionResult.failure("%s already knows %s." % [name, TrueWords.word_of(id)])
	true_words.append(id)
	return ActionResult.success("%s learned %s." % [name, TrueWords.word_of(id)], {"id": id})


func forget_true_word(word: String) -> ActionResult:
	var index: int = true_words.find(TrueWords.find_id(word))
	if index < 0:
		return ActionResult.failure("%s doesn't know %s." % [name, word])
	true_words.remove_at(index)
	return ActionResult.success("%s forgot %s." % [name, word])


# ----- inventory and equipment -----


## The items currently worn.
func worn_items() -> Array[ItemState]:
	var worn: Array[ItemState] = []
	for equip_slot: String in equipped:
		if equipped[equip_slot] != null:
			worn.append(equipped[equip_slot] as ItemState)
	return worn


## Put an item in the bag. With [param allow_overflow] false, a full bag refuses it.
func add_item(item: ItemState, allow_overflow: bool = true) -> ActionResult:
	if not allow_overflow and inventory.size() >= inventory_limit:
		return ActionResult.failure("%s's bag is full (%d items)." % [name, inventory_limit])
	inventory.append(item)
	return ActionResult.success("%s got %s." % [name, item.name], {"overflow": inventory.size() > inventory_limit})


func find_inventory_item(item_name: String) -> ItemState:
	for item: ItemState in inventory:
		if item.name.to_lower() == item_name.strip_edges().to_lower():
			return item
	return null


## Take an item out of the bag by name; null if there's none.
func remove_item_by_name(item_name: String) -> ItemState:
	var item: ItemState = find_inventory_item(item_name)
	if item != null:
		inventory.erase(item)
	return item


## Whether the character may use an item: level, class and stat requirements.
## Returns "" when allowed, otherwise the reason.
func requirement_problem(item: ItemState) -> String:
	var stats: Dictionary = total_stats()
	for raw_key: Variant in item.requirements:
		var key: String = str(raw_key).strip_edges().to_lower()
		var need: Variant = item.requirements[raw_key]
		if key == "class":
			var needed: String = ClassPathCatalog.find_id("classes", str(need))
			if needed.is_empty() or class_path.class_id() != needed:
				return "Requires class %s" % need
		elif key == "level":
			if level < int(need):
				return "Requires level %d" % int(need)
		else:
			var stat: String = StatFormulas.normalize_stat_name(str(raw_key))
			if stat.is_empty():
				return "Unknown requirement %s" % raw_key
			if int(stats.get(stat, 0)) < int(need):
				return "Requires %s %d" % [stat, int(need)]
	return ""


## Wear an item from the bag. A two-hander takes off the one-hander and offhand (and the other
## way round); whatever was in the way goes back in the bag. A ring goes in the first free ring
## slot, or replaces ring1.
func equip(item_name: String) -> ActionResult:
	var item: ItemState = find_inventory_item(item_name)
	if item == null:
		return ActionResult.failure("%s isn't carrying %s." % [name, item_name])
	var target: String = item.slot
	if target == "ring":
		target = "ring1" if equipped.get("ring1") == null else ("ring2" if equipped.get("ring2") == null else "ring1")
	if not equipped.has(target):
		return ActionResult.failure("%s can't be worn." % item.name)
	var problem: String = requirement_problem(item)
	if not problem.is_empty():
		return ActionResult.failure("%s: %s." % [item.name, problem])
	var clear: Array[String] = [target]
	if target == "twohand":
		clear = ["twohand", "onehand", "offhand"]
	elif target == "onehand" or target == "offhand":
		clear = [target, "twohand"]
	var moved_back: Array[String] = []
	for equip_slot: String in clear:
		var old: ItemState = equipped.get(equip_slot) as ItemState
		if old != null:
			equipped[equip_slot] = null
			inventory.append(old)
			moved_back.append(old.name)
	inventory.erase(item)
	equipped[target] = item
	clamp_resources()
	stats_changed.emit()
	return ActionResult.success("%s equipped %s." % [name, item.name], {"slot": target, "moved_back": moved_back})


## Take off an item, by slot ("ring" means the first worn ring) or by item name.
func unequip(slot_or_name: String) -> ActionResult:
	var key: String = ItemState.normalize_slot(slot_or_name)
	if key == "ring":
		key = "ring1" if equipped.get("ring1") != null else "ring2"
	var found_slot: String = ""
	if equipped.has(key) and equipped[key] != null:
		found_slot = key
	else:
		for equip_slot: String in equipped:
			var worn: ItemState = equipped[equip_slot] as ItemState
			if worn != null and worn.name.to_lower() == slot_or_name.strip_edges().to_lower():
				found_slot = equip_slot
				break
	if found_slot.is_empty():
		return ActionResult.failure("Nothing to take off for \"%s\"." % slot_or_name)
	var item: ItemState = equipped[found_slot] as ItemState
	equipped[found_slot] = null
	inventory.append(item)
	clamp_resources()
	stats_changed.emit()
	return ActionResult.success("%s took off %s." % [name, item.name],
		{"slot": found_slot, "overflow": inventory.size() > inventory_limit})


## The weapon used for the main attack: the two-hander, else the one-hander (or null).
func main_weapon() -> ItemState:
	var twohand: ItemState = equipped.get("twohand") as ItemState
	return twohand if twohand != null else equipped.get("onehand") as ItemState


## The worn focus (a damaging offhand that isn't a shield), or null.
func equipped_focus() -> ItemState:
	var offhand: ItemState = equipped.get("offhand") as ItemState
	return offhand if offhand != null and offhand.is_focus() else null


# ----- title, class and Renown -----


## Change the noble title. A promotion pays 5x the minimum stipend of every newly reached rank,
## unless [param pay_promotion] is false. A demotion pays nothing.
func set_title(new_title: String, pay_promotion: bool = true) -> ActionResult:
	var proper: String = Titles.normalize(new_title)
	if proper.is_empty():
		return ActionResult.failure("\"%s\" isn't a title. Titles: %s." % [new_title, ", ".join(Titles.ladder())])
	var old: String = title
	var grant: int = Titles.promotion_grant(old, proper) if pay_promotion else 0
	money_copper += grant
	title = proper
	return ActionResult.success("%s is now %s." % [name, proper], {
		"old": old, "new": proper, "grant_copper": grant, "demotion": Titles.rank(proper) < Titles.rank(old),
	})


## Make the choice of a class path tier ("discipline", "class", "subclass", "exotic"), by id or
## name. Refused below the tier's level, or when that tier is already chosen.
func choose_path(tier: String, choice: String) -> ActionResult:
	return class_path.choose(tier, choice, level)


## Give a class outright, at any level. For DM tools, test fights and trained captains; a player
## picks one with [method choose_path].
func grant_class(new_class: String) -> ActionResult:
	return class_path.grant_class(new_class)


## Add Renown (never spent, so it only goes up). Returns the new rank if it changed, else "".
func add_renown(amount: int) -> String:
	var before: String = renown_title()
	renown = maxi(0, renown + maxi(0, amount))
	var after: String = renown_title()
	return after if after != before else ""


func renown_title() -> String:
	return Progression.renown_title(renown)


# ----- money -----


func add_money(copper: int) -> ActionResult:
	if copper < 0:
		return ActionResult.failure("Can't add a negative amount.")
	money_copper += copper
	return ActionResult.success("", {"money_copper": money_copper})


func spend_money(copper: int) -> ActionResult:
	if copper < 0:
		return ActionResult.failure("Can't spend a negative amount.")
	if copper > money_copper:
		return ActionResult.failure("Not enough money: have %d copper, need %d." % [money_copper, copper])
	money_copper -= copper
	return ActionResult.success("", {"money_copper": money_copper})


# ----- consumables -----


## Add [param quantity] of a consumable to the stock. The details hold the new "count".
func add_consumable(consumable_id: String, quantity: int = 1) -> ActionResult:
	if not Consumables.exists(consumable_id):
		return ActionResult.failure("There's no consumable called \"%s\"." % consumable_id)
	if quantity < 1:
		return ActionResult.failure("Add at least one.")
	consumables[consumable_id] = int(consumables.get(consumable_id, 0)) + quantity
	return ActionResult.success("", {"count": consumables[consumable_id]})


## Take [param quantity] of a consumable out of the stock. The details hold the new "count".
func remove_consumable(consumable_id: String, quantity: int = 1) -> ActionResult:
	if not Consumables.exists(consumable_id):
		return ActionResult.failure("There's no consumable called \"%s\"." % consumable_id)
	var have: int = int(consumables.get(consumable_id, 0))
	if quantity < 1 or quantity > have:
		return ActionResult.failure("%s has %d %s." % [name, have, Consumables.name_of(consumable_id)])
	if have == quantity:
		consumables.erase(consumable_id)
		return ActionResult.success("", {"count": 0})
	consumables[consumable_id] = have - quantity
	return ActionResult.success("", {"count": consumables[consumable_id]})


## Out of battle: spend one and restore HP or mana (cures only matter in battle).
func use_consumable(consumable_id: String) -> ActionResult:
	var removed: ActionResult = remove_consumable(consumable_id)
	if not removed.ok:
		return removed
	return Consumables.apply(consumable_id, self)


# ----- saving -----


func to_dict() -> Dictionary:
	return {
		"character_id": character_id,
		"name": name,
		"controller": controller,
		"life_status": life_status,
		"level": level,
		"experience": experience,
		"free_points": free_points,
		"title": title,
		"class_path": class_path.to_dict(),
		"renown": renown,
		"money_copper": money_copper,
		"crafting_xp": crafting_xp,
		"base_stats": base_stats.duplicate(),
		"hp": hp,
		"mana": mana,
		"skills": skills.map(func(skill: SkillState) -> Dictionary: return skill.to_dict()),
		"true_words": Array(true_words),
		"inventory_limit": inventory_limit,
		"inventory": inventory.map(func(item: ItemState) -> Dictionary: return item.to_dict()),
		"equipped": _equipped_to_dict(),
		"consumables": consumables.duplicate(),
	}


func _equipped_to_dict() -> Dictionary:
	var result: Dictionary = {}
	for equip_slot: String in equipped:
		var item: ItemState = equipped[equip_slot] as ItemState
		result[equip_slot] = item.to_dict() if item != null else null
	return result


## Rebuild a character from [method to_dict]. Stats missing from an older save start at their
## defaults (10 for primaries, 0 for secondaries), so adding a stat never breaks old saves.
static func from_dict(data: Dictionary) -> CharacterState:
	var c: CharacterState = CharacterState.new(str(data.get("name", "Unnamed")))
	c.character_id = str(data.get("character_id", ""))
	c.controller = str(data.get("controller", CONTROLLER_PLAYER))
	c.life_status = str(data.get("life_status", LIFE_ALIVE))
	c.level = clampi(int(data.get("level", 1)), 1, Progression.max_level())
	c.experience = maxi(0, int(data.get("experience", 0)))
	c.free_points = maxi(0, int(data.get("free_points", 0)))
	var saved_title: String = Titles.normalize(str(data.get("title", "Commoner")))
	c.title = saved_title if not saved_title.is_empty() else "Commoner"
	c.class_path = ClassPath.from_dict(data.get("class_path", {}) as Dictionary)
	c.renown = maxi(0, int(data.get("renown", 0)))
	c.money_copper = maxi(0, int(data.get("money_copper", 0)))
	c.crafting_xp = maxi(0, int(data.get("crafting_xp", 0)))
	var saved_stats: Dictionary = data.get("base_stats", {}) as Dictionary
	for stat: String in StatFormulas.all_stats():
		if saved_stats.has(stat):
			c.base_stats[stat] = int(saved_stats[stat])
	for entry: Variant in data.get("skills", []):
		var skill: SkillState = SkillState.from_dict(entry as Dictionary)
		if skill != null:
			c.skills.append(skill)
	for id: Variant in data.get("true_words", []):
		if not TrueWords.entry(str(id)).is_empty() and not c.true_words.has(str(id)):
			c.true_words.append(str(id))
	c.inventory_limit = maxi(0, int(data.get("inventory_limit", c.inventory_limit)))
	for entry: Variant in data.get("inventory", []):
		var item: ItemState = ItemState.from_dict(entry as Dictionary)
		if item != null:
			c.inventory.append(item)
	var saved_equipped: Dictionary = data.get("equipped", {}) as Dictionary
	for equip_slot: String in c.equipped:
		if saved_equipped.get(equip_slot) is Dictionary:
			c.equipped[equip_slot] = ItemState.from_dict(saved_equipped[equip_slot] as Dictionary)
	var saved_consumables: Dictionary = data.get("consumables", {}) as Dictionary
	for consumable_id: Variant in saved_consumables:
		if Consumables.exists(str(consumable_id)) and int(saved_consumables[consumable_id]) > 0:
			c.consumables[str(consumable_id)] = int(saved_consumables[consumable_id])
	c.hp = int(data.get("hp", 0))
	c.mana = int(data.get("mana", 0))
	c.clamp_resources()
	return c
