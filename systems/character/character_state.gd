class_name CharacterState
extends RefCounted
## One character: the player, an Adventurer or a Champion. They all share this model [S1].
##
## Ported from the Python character.py. This piece holds identity, stats, level and XP, free
## points, noble title, money, Renown, HP and mana. Skills, equipment, inventory and
## consumables are added by the pieces that port them, and hook in through
## [method stat_bonuses].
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
## "" until a class is chosen.
var class_id: String = ""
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


func _init(name_: String = "Unnamed") -> void:
	name = name_
	for stat: String in StatFormulas.primary_stats():
		base_stats[stat] = 10
	for stat: String in StatFormulas.secondary_stats():
		base_stats[stat] = 0


static func _data() -> GameDataStore:
	return GameDataStore.shared()


# ----- creation -----


## Roll each primary stat between PRIMARY_STAT_MIN and PRIMARY_STAT_MAX (1 to 6).
func roll_primary_stats(rng: GameRng) -> void:
	var low: int = _data().int_value(CONSTANTS, "PRIMARY_STAT_MIN")
	var high: int = _data().int_value(CONSTANTS, "PRIMARY_STAT_MAX")
	for stat: String in StatFormulas.primary_stats():
		base_stats[stat] = rng.randi_range(low, high)
	stats_changed.emit()


## Finish a new character: roll stats (unless told not to), hand out starting money for the
## title, and fill HP and mana.
func finalize_new_character(rng: GameRng, roll_stats: bool = true) -> void:
	if roll_stats:
		roll_primary_stats(rng)
	money_copper = Titles.starting_money(title)
	full_heal()


# ----- stats -----


## Bonuses on top of base stats, from gear and other sources. Every stat is present.
## (Equipment adds to this once items are ported.)
func stat_bonuses() -> Dictionary:
	return StatFormulas.zero_stats()


## Every stat including bonuses.
func total_stats() -> Dictionary:
	var bonuses: Dictionary = stat_bonuses()
	var totals: Dictionary = {}
	for stat: String in StatFormulas.all_stats():
		totals[stat] = int(base_stats.get(stat, 0)) + int(bonuses.get(stat, 0))
	return totals


func total_stat(stat: String) -> int:
	return int(total_stats().get(stat, 0))


func max_hp() -> int:
	return StatFormulas.max_hp(total_stat("Vitality"), level)


func max_mana() -> int:
	return StatFormulas.max_mana(total_stat("Intellect"))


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


func set_class(new_class: String) -> ActionResult:
	for known: String in _data().string_list(CONSTANTS, "CLASSES"):
		if known.to_lower() == new_class.strip_edges().to_lower():
			class_id = known
			return ActionResult.success("%s is now a %s." % [name, known])
	return ActionResult.failure("\"%s\" isn't a class." % new_class)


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
		"class_id": class_id,
		"renown": renown,
		"money_copper": money_copper,
		"crafting_xp": crafting_xp,
		"base_stats": base_stats.duplicate(),
		"hp": hp,
		"mana": mana,
		"skills": skills.map(func(skill: SkillState) -> Dictionary: return skill.to_dict()),
	}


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
	c.class_id = str(data.get("class_id", ""))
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
	c.hp = int(data.get("hp", 0))
	c.mana = int(data.get("mana", 0))
	c.clamp_resources()
	return c
