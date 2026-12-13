class_name SkillState
extends RefCounted
## An advancement skill: tied to one stat, ranked 1 to 5. Each rank adds points to that stat
## (4, 7, 10, 13, 16 from SKILL_RANK_POINTS), and in battle the skill is a move chosen by
## its stat (see [Techniques]). Ported from the Python Skill class.

var name: String = ""
var associated_stat: String = ""
var description: String = ""
var rank: int = 1
var quality: String = "Common"
## A primary stat that replaces the normal damage stat for this skill, or "".
var damage_stat: String = ""


## A skill, or null when something is invalid; the reasons are added to [param errors].
static func create(name_: String, stat: String, description_: String = "", rank_: int = 1,
		quality_: String = "Common", damage_stat_: String = "", errors: Array[String] = []) -> SkillState:
	var skill: SkillState = SkillState.new()
	skill.name = name_.strip_edges()
	if skill.name.is_empty():
		errors.append("A skill needs a name.")
	skill.associated_stat = StatFormulas.normalize_stat_name(stat)
	if skill.associated_stat.is_empty():
		errors.append("\"%s\" isn't a stat." % stat)
	var max_rank: int = GameDataStore.shared().int_value("rpg/constants", "SKILL_MAX_RANK")
	if rank_ < 1 or rank_ > max_rank:
		errors.append("Skill rank must be 1 to %d." % max_rank)
	skill.rank = clampi(rank_, 1, max_rank)
	skill.quality = Qualities.normalize(quality_, true)
	if skill.quality.is_empty():
		errors.append("\"%s\" isn't a quality." % quality_)
	if not damage_stat_.is_empty():
		skill.damage_stat = StatFormulas.normalize_stat_name(damage_stat_)
		if not StatFormulas.is_primary(skill.damage_stat):
			errors.append("A skill's damage stat must be a primary stat.")
	skill.description = description_
	return skill if errors.is_empty() else null


static func points_for_rank(r: int) -> int:
	return int(GameDataStore.shared().dict_value("rpg/constants", "SKILL_RANK_POINTS").get(str(r), 0))


## Points this skill gives its stat across ranks 1 to its rank.
func points_granted() -> int:
	var total: int = 0
	for r: int in range(1, rank + 1):
		total += points_for_rank(r)
	return total


func to_dict() -> Dictionary:
	var data: Dictionary = {"name": name, "associated_stat": associated_stat, "description": description,
		"rank": rank, "quality": quality}
	if not damage_stat.is_empty():
		data["damage_stat"] = damage_stat
	return data


static func from_dict(data: Dictionary) -> SkillState:
	return create(str(data.get("name", "Unknown Skill")), str(data.get("associated_stat", "Strength")),
		str(data.get("description", "")), int(data.get("rank", 1)), str(data.get("quality", "Common")),
		str(data.get("damage_stat", "")))
