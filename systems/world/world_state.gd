class_name WorldState
extends RefCounted
## One game on the world map: the map, the calendar, fog of war, and everyone walking about
## (your army and party, goblin warbands). The world map screen shows it and passes your clicks
## here; every rule lives in this folder.
##
## A turn is one day. You give your army and party somewhere to go ([method set_destination]):
## they walk there at once with today's points and carry on by themselves on later days. End Turn
## ([method end_turn]) lets the warbands act, moves the calendar on a day and walks everyone's
## paths. When your army ends a step next to a warband (or one reaches yours) the armies meet:
## [member encounter] is set and nothing else moves until you choose Fight or Auto-resolve.

const TABLE: String = "world/world_travel"

var map: WorldMap
var clock: GameClock = GameClock.create()
var fog: WorldFog
var movers: Array[WorldMover] = []
## A meeting waiting for your choice: {"player": id, "enemy": id, "seed", "preview"}; {} if none.
var encounter: Dictionary = {}
## What happened, newest last (the screen shows the last few lines).
var messages: Array[String] = []


static func _data() -> GameDataStore:
	return GameDataStore.shared()


## A new world from [param seed_value] at [param size_name]: your army and party at your home
## town, and goblin warbands at the hostile camps (with some always within reach of home).
static func create(seed_value: int, size_name: String = "", errors: Array = []) -> WorldState:
	var world: WorldState = WorldState.new()
	world.map = WorldGenerator.generate(seed_value, size_name, errors)
	if world.map == null:
		return null
	world.fog = WorldFog.create(world.map)
	var home: Dictionary = world.map.home_town()
	var home_cell: Vector2i = home["cell"]
	var rng: GameRng = GameRng.from_key("world:%d:people" % seed_value)
	var army_errors: Array[String] = []
	var army: ArmyState = TestArmyFight.make_army("player_army", _data().dict_value(TestArmyFight.TABLE, "PLAYER_ARMY"), rng, army_errors)
	if army == null:
		errors.append_array(army_errors)
		return null
	army.home_location_id = str(home["id"])
	world.movers.append(WorldMover.for_army("army_1", army, WorldMover.SIDE_PLAYER, home_cell))
	var party: Array[CharacterState] = []
	for spec: Variant in _data().array_value(TestFight.TABLE, "PARTY"):
		var hero: CharacterState = TestFight.make_hero(spec as Dictionary, rng, army_errors)
		if hero != null:
			party.append(hero)
	var party_cell: Vector2i = world._free_land_near(home_cell)
	var party_mover: WorldMover = WorldMover.for_party("party_1", "Your Party", party, party_cell)
	party_mover.home_cell = home_cell
	world.movers.append(party_mover)
	world._place_warbands(rng)
	world.update_fog()
	world.say("Day 1: your army and party set out from %s." % home["name"])
	return world


func _place_warbands(rng: GameRng) -> void:
	var home_cell: Vector2i = map.home_town()["cell"]
	var range_pair: Array = _data().array_value(TABLE, "WARBAND_HOME_RANGE")
	var near: int = 0
	var spots: Array[Vector2i] = []
	for site: Dictionary in map.sites:
		if site["kind"] == "hostile_camp":
			spots.append(site["cell"])
			var gap: int = HexGrid.distance(site["cell"], home_cell)
			if gap >= int(range_pair[0]) and gap <= int(range_pair[1]):
				near += 1
	# Make sure a few are within reach of home: extra warbands on free land at the right distance.
	var wanted: int = _data().int_value(TABLE, "WARBANDS_NEAR_HOME")
	for _try: int in 2000:
		if near >= wanted:
			break
		var cell: Vector2i = Vector2i(rng.roll_int(0, map.width - 1), rng.roll_int(0, map.height - 1))
		var gap: int = HexGrid.distance(cell, home_cell)
		var index: int = map.index_of(cell)
		if gap < int(range_pair[0]) or gap > int(range_pair[1]) or not map.is_land(index) or map.relief[index] == WorldMap.RELIEF_MOUNTAINS:
			continue
		if not map.town_at(index).is_empty() or spots.has(cell) or WorldTravel.find_path(map, movers[0], cell).is_empty():
			continue
		spots.append(cell)
		near += 1
	var spec: Dictionary = _data().dict_value(TestArmyFight.TABLE, "ENEMY_ARMY")
	for number: int in spots.size():
		var errors: Array[String] = []
		var goblins: ArmyState = TestArmyFight.make_army("warband_%d" % (number + 1), spec, rng, errors)
		if goblins != null:
			movers.append(WorldMover.for_army("warband_%d" % (number + 1), goblins, WorldMover.SIDE_HOSTILE, spots[number]))


func _free_land_near(cell: Vector2i) -> Vector2i:
	for index: int in map.within(map.index_of(cell), 2):
		if map.is_land(index) and map.relief[index] != WorldMap.RELIEF_MOUNTAINS and map.cell_of(index) != cell and mover_at(map.cell_of(index)) == null:
			return map.cell_of(index)
	return cell


# ----- who is where -----


func mover(id: String) -> WorldMover:
	for each: WorldMover in movers:
		if each.id == id:
			return each
	return null


func mover_at(cell: Vector2i) -> WorldMover:
	for each: WorldMover in movers:
		if each.cell == cell:
			return each
	return null


func player_movers() -> Array[WorldMover]:
	var result: Array[WorldMover] = []
	for each: WorldMover in movers:
		if each.is_player():
			result.append(each)
	return result


## Every hero in your armies and parties.
func player_heroes() -> Array[CharacterState]:
	var heroes: Array[CharacterState] = []
	for walker: WorldMover in player_movers():
		if walker.army != null:
			heroes.append_array(walker.army.heroes)
		heroes.append_array(walker.heroes)
	return heroes


## Hostile movers you can see right now (the others are hidden in the fog).
func visible_hostiles() -> Array[WorldMover]:
	var result: Array[WorldMover] = []
	for each: WorldMover in movers:
		if not each.is_player() and fog.is_visible(map, each.cell):
			result.append(each)
	return result


## Hexes others stand on, which [param walker] can't walk through.
func _blocked_for(walker: WorldMover) -> Dictionary:
	var blocked: Dictionary = {}
	for each: WorldMover in movers:
		if each != walker:
			blocked[map.index_of(each.cell)] = true
	return blocked


func day() -> int:
	return clock.day()


func say(text: String) -> void:
	messages.append(text)


# ----- orders -----


## Send [param mover_id] towards [param goal]: plan the cheapest path, then walk it at once with
## today's points; it carries on by itself on later days. A leaderless army may only march home.
func set_destination(mover_id: String, goal: Vector2i) -> ActionResult:
	var walker: WorldMover = mover(mover_id)
	if walker == null or not walker.is_player():
		return ActionResult.failure("That isn't one of yours.")
	if not encounter.is_empty():
		return ActionResult.failure("First choose how the battle goes.")
	if not map.in_bounds(goal):
		return ActionResult.failure("That's off the map.")
	if walker.is_army() and walker.army.can_only_march_home() and goal != walker.home_cell:
		return ActionResult.failure("%s has no hero left to lead it: it can only march home." % walker.name)
	var index: int = map.index_of(goal)
	if WorldTravel.cost(map, walker, index) == WorldTravel.IMPASSABLE:
		return ActionResult.failure("%s can't go onto water." % walker.name)
	var other: WorldMover = mover_at(goal)
	if other != null and other != walker:
		return ActionResult.failure("Someone is already there.")
	var path: Array[Vector2i] = WorldTravel.find_path(map, walker, goal, _blocked_for(walker))
	if path.is_empty():
		return ActionResult.failure("There's no way there over land.")
	var days: int = WorldTravel.days_needed(map, walker, path)
	walker.path = path
	_walk(walker)
	update_fog()
	var text: String = "%s sets off: %d day%s to %s." % [walker.name, days, "" if days == 1 else "s", map.describe(index)]
	if walker.path.is_empty() and walker.cell == goal:
		text = "%s arrives at %s." % [walker.name, map.describe(index)]
	say(text)
	return ActionResult.success(text, {"days": days, "path": path})


## Forget [param mover_id]'s path; it stays where it is.
func stop(mover_id: String) -> void:
	var walker: WorldMover = mover(mover_id)
	if walker != null:
		walker.path.clear()


## Walk as far along the path as today's points allow, stopping if armies meet.
func _walk(walker: WorldMover) -> void:
	for _guard: int in 64:
		if not encounter.is_empty():
			return
		var result: String = WorldTravel.step(map, walker, _blocked_for(walker))
		if result != "moved":
			if result == "blocked":
				say("%s's way is blocked; it stops." % walker.name)
			return
		_check_meeting(walker)


## Armies meet when one ends a step next to a hostile one.
func _check_meeting(walker: WorldMover) -> void:
	if not walker.is_army() or not encounter.is_empty():
		return
	for other: WorldMover in movers:
		if other == walker or not other.is_army() or other.side == walker.side:
			continue
		if HexGrid.distance(other.cell, walker.cell) <= 1:
			var player: WorldMover = walker if walker.is_player() else other
			var enemy: WorldMover = other if walker.is_player() else walker
			_start_encounter(player, enemy)
			return


func _start_encounter(player: WorldMover, enemy: WorldMover) -> void:
	player.path.clear()
	enemy.path.clear()
	var seed_value: int = WorldEncounter.seed_for(map.seed_value, day(), player.id, enemy.id)
	encounter = {
		"player": player.id, "enemy": enemy.id, "seed": seed_value,
		"preview": WorldEncounter.preview(player.army, enemy.army, seed_value),
	}
	say("%s meets %s!" % [player.name, enemy.name])


# ----- the day -----


## End the day: warbands act, the calendar moves on a day, everyone gets fresh movement points,
## your armies and parties carry on along their paths, your army heals if it's at home, and the
## fog is redrawn. Refused while a battle choice is waiting.
func end_turn() -> ActionResult:
	if not encounter.is_empty():
		return ActionResult.failure("First choose how the battle goes.")
	_warbands_act()
	if not encounter.is_empty():
		update_fog()
		return ActionResult.success("A warband attacks!")
	clock.advance(1)
	for each: WorldMover in movers:
		WorldTravel.start_day(each)
	for each: WorldMover in player_movers():
		if not each.path.is_empty():
			_walk(each)
			if each.path.is_empty() and encounter.is_empty():
				say("%s arrives at %s." % [each.name, map.describe(map.index_of(each.cell))])
		if not encounter.is_empty():
			break
	for each: WorldMover in player_movers():
		if each.is_army() and each.cell == each.home_cell:
			ArmyLogistics.heal_in_town(each.army, 1.0)
	update_fog()
	return ActionResult.success("Day %d." % day())


## A warband that can see your army within AGGRO_RANGE marches at it; otherwise it goes back to
## its camp.
func _warbands_act() -> void:
	var aggro: int = _data().int_value(TABLE, "AGGRO_RANGE")
	for each: WorldMover in movers:
		if each.is_player() or not each.is_army() or not encounter.is_empty():
			continue
		var target: WorldMover = null
		for mine: WorldMover in player_movers():
			if mine.is_army() and HexGrid.distance(mine.cell, each.cell) <= aggro:
				target = mine
		if target != null:
			var path: Array[Vector2i] = WorldTravel.find_path(map, each, target.cell, _blocked_for(each))
			if not path.is_empty():
				path.pop_back()  # stop next to it
				each.path = path
				if path.is_empty():
					_check_meeting(each)
		elif each.cell != each.home_cell:
			each.path = WorldTravel.find_path(map, each, each.home_cell, _blocked_for(each))
		if not each.path.is_empty():
			_walk(each)


func update_fog() -> void:
	var eyes: Array = []
	for each: WorldMover in player_movers():
		eyes.append([each.cell, WorldFog.vision(each.kind)])
	for town: Dictionary in map.towns:
		if str(town["faction"]) == "player":
			eyes.append([town["cell"], WorldFog.vision("town")])
	fog.update(map, eyes)


# ----- battles -----


## Auto-resolve the waiting battle: exactly the battle the preview showed is fought.
func auto_resolve() -> ActionResult:
	if encounter.is_empty():
		return ActionResult.failure("No battle is waiting.")
	var player: WorldMover = mover(str(encounter["player"]))
	var enemy: WorldMover = mover(str(encounter["enemy"]))
	var report: Dictionary = WorldEncounter.auto_resolve(player.army, enemy.army, int(encounter["seed"]))
	return after_battle(str(report["outcome"]), report)


## Settle a finished battle (auto-resolved, or played on the battle screen): the beaten side
## leaves the map if nothing of it can fight; a beaten or retreating army of yours falls back a
## hex; a beaten warband is gone.
func after_battle(outcome: String, report: Dictionary = {}) -> ActionResult:
	var player: WorldMover = mover(str(encounter.get("player", "")))
	var enemy: WorldMover = mover(str(encounter.get("enemy", "")))
	encounter = {}
	if player == null or enemy == null:
		return ActionResult.failure("That battle's armies are gone.")
	var text: String = "%s against %s: %s." % [player.name, enemy.name, WorldEncounter.outcome_text(outcome).to_lower()]
	if outcome == ArmyBattle.OUTCOME_VICTORY or not enemy.can_fight():
		movers.erase(enemy)
		text += " The warband is destroyed."
	if not player.can_fight():
		movers.erase(player)
		text += " Your army is lost."
	elif outcome != ArmyBattle.OUTCOME_VICTORY:
		player.cell = player.previous_cell if mover_at(player.previous_cell) == null else player.cell
		text += " Your army falls back."
	if player.army != null and player.army.can_only_march_home():
		text += " With no hero left, it can only march home."
	say(text)
	update_fog()
	return ActionResult.success(text, {"outcome": outcome, "report": report})
