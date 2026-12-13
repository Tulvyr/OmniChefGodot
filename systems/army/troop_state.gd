class_name TroopState
extends RefCounted
## One regiment in an army: a troop type, its quality, and how many of its soldiers are standing.
##
## The regiment's HP is its soldiers × HP per soldier; damage takes HP, and a soldier counts as
## standing while any of their HP is left, so damage kills a share of the regiment. Soldiers it
## lost are either wounded (they come back by healing in a town) or dead (they need a refill):
## max_soldiers = standing + wounded + dead.

var troop_id: String = ""
## The regiment's own name ("Goblin Rabble"); empty uses the troop type's name.
var name: String = ""
var quality: String = "Common"
var max_soldiers: int = 0
var hp: int = 0
var wounded: int = 0


## A full regiment of [param troop_id]. [param soldiers_percent] scales its size (for enemy
## warbands that are bigger or smaller than usual). Returns null and fills [param errors] if
## the troop type is unknown.
static func create(troop_id_: String, quality_: String = "Common", name_: String = "", soldiers_percent: float = 100.0,
		errors: Array[String] = []) -> TroopState:
	if not TroopCatalog.exists(troop_id_):
		errors.append("There's no troop type called \"%s\"." % troop_id_)
		return null
	var troop: TroopState = TroopState.new()
	troop.troop_id = troop_id_
	troop.name = name_
	troop.quality = Qualities.normalize(quality_)
	troop.max_soldiers = maxi(1, roundi(TroopCatalog.soldiers(troop_id_) * soldiers_percent / 100.0))
	troop.hp = troop.max_hp()
	return troop


func display_name() -> String:
	return name if not name.is_empty() else TroopCatalog.name_of(troop_id)


func combat_type() -> String:
	return TroopCatalog.combat_type(troop_id)


func stats() -> Dictionary:
	return TroopCatalog.combat_stats(troop_id, quality)


func hp_per_soldier() -> int:
	return int(stats()["hp_per_soldier"])


func max_hp() -> int:
	return max_soldiers * hp_per_soldier()


## Soldiers standing: everyone with any HP left.
func soldiers() -> int:
	return ceili(float(hp) / hp_per_soldier()) if hp > 0 else 0


func dead() -> int:
	return maxi(0, max_soldiers - soldiers() - wounded)


func is_destroyed() -> bool:
	return hp <= 0


func hp_ratio() -> float:
	return float(hp) / max_hp() if max_hp() > 0 else 0.0


## Lose up to [param amount] HP. Returns the HP lost.
func take_damage(amount: int) -> int:
	var lost: int = clampi(amount, 0, hp)
	hp -= lost
	return lost


## Gain up to [param amount] HP, never past [param cap] (default: every soldier who isn't wounded
## or dead). Returns the HP gained.
func restore(amount: int, cap: int = -1) -> int:
	var limit: int = cap if cap >= 0 else (max_soldiers - wounded - dead()) * hp_per_soldier()
	limit = mini(limit, max_hp())
	var gained: int = clampi(limit - hp, 0, maxi(0, amount))
	hp += gained
	return gained


## After a battle: of [param lost] soldiers, [param wounded_share] (0-1) are wounded and the rest
## dead. Standing soldiers are topped up to whole soldiers.
func settle_losses(lost: int, wounded_share: float) -> void:
	wounded += clampi(floori(lost * wounded_share + 1e-9), 0, max_soldiers)
	hp = soldiers() * hp_per_soldier()
	wounded = mini(wounded, max_soldiers - soldiers())


## Up to [param count] wounded soldiers get back on their feet. Returns how many did.
func heal_wounded(count: int) -> int:
	var back: int = clampi(count, 0, wounded)
	wounded -= back
	hp = mini(max_hp(), (soldiers() + back) * hp_per_soldier())
	return back


## Replace the dead with new recruits. Returns how many joined.
func refill_dead() -> int:
	var joined: int = dead()
	hp = mini(max_hp(), (soldiers() + joined) * hp_per_soldier())
	return joined


func to_dict() -> Dictionary:
	return {"troop_id": troop_id, "name": name, "quality": quality, "max_soldiers": max_soldiers, "hp": hp, "wounded": wounded}


static func from_dict(data: Dictionary, errors: Array[String] = []) -> TroopState:
	var troop: TroopState = create(str(data.get("troop_id", "")), str(data.get("quality", "Common")), str(data.get("name", "")),
		100.0, errors)
	if troop == null:
		return null
	troop.max_soldiers = maxi(1, int(data.get("max_soldiers", troop.max_soldiers)))
	troop.hp = clampi(int(data.get("hp", troop.max_hp())), 0, troop.max_hp())
	troop.wounded = clampi(int(data.get("wounded", 0)), 0, troop.max_soldiers)
	return troop
