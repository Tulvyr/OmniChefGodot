class_name WorldEncounter
extends RefCounted
## When your army meets a hostile army on the world map you choose: Fight (play the 26×26 battle)
## or Auto-resolve. Before you choose, the battle is simulated once on copies of both armies with
## a fixed seed, and the result is shown on the choice panel. Auto-resolve then fights exactly
## that battle (same armies, same seed, same dice) on the real armies, so what you saw is what
## happens. Fight uses the same battlefield, but you play your side.


## The seed for a meeting between two movers on a given day: the same meeting always gets the
## same seed, so the preview and the auto-resolve match.
static func seed_for(world_seed: int, day: int, player_id: String, enemy_id: String) -> int:
	return GameRng.seed_for_key("battle:%d:%d:%s:%s" % [world_seed, day, player_id, enemy_id]) & 0x7FFFFFFF


## Simulate the battle on copies of [param player] and [param enemy] and say what would happen:
## {"outcome", "rounds", "player": [lines], "enemy": [lines], "summary"}. The real armies are
## not touched.
static func preview(player: ArmyState, enemy: ArmyState, seed_value: int) -> Dictionary:
	var player_copy: ArmyState = ArmyState.from_dict(player.to_dict())
	var enemy_copy: ArmyState = ArmyState.from_dict(enemy.to_dict())
	return _report(player_copy, enemy_copy, seed_value)


## Fight the battle for real with the AI on both sides: the result matches [method preview] for
## the same armies and seed. Returns the same report.
static func auto_resolve(player: ArmyState, enemy: ArmyState, seed_value: int) -> Dictionary:
	return _report(player, enemy, seed_value)


static func _report(player: ArmyState, enemy: ArmyState, seed_value: int) -> Dictionary:
	var before: Dictionary = {}
	for army: ArmyState in [player, enemy]:
		for troop: TroopState in army.troops:
			before[troop] = [troop.soldiers(), troop.wounded, troop.dead()]
	var errors: Array[String] = []
	var battle: ArmyBattle = TestArmyFight.auto_resolve(player, enemy, seed_value, errors)
	if battle == null:
		return {"outcome": "error", "summary": "; ".join(errors), "player": [], "enemy": [], "rounds": 0}
	var lines: Dictionary = {ArmyBattle.SIDE_A: [], ArmyBattle.SIDE_B: []}
	for fighter: ArmyFighter in battle.units:
		(lines[fighter.side] as Array).append(describe_losses(fighter, before))
	var result: Dictionary = battle.result()
	return {
		"outcome": battle.outcome, "rounds": battle.round_number, "player": lines[ArmyBattle.SIDE_A],
		"enemy": lines[ArmyBattle.SIDE_B], "summary": outcome_text(battle.outcome),
		"experience": result.get("experience", {}),
	}


## One line for one regiment or hero, e.g. "Swordsman: 12 dead, 8 wounded (60 left)" or
## "Hero: falls".
static func describe_losses(fighter: ArmyFighter, before: Dictionary) -> String:
	if fighter.is_hero():
		if not ArmyState.is_standing(fighter.character()):
			return "%s: falls" % fighter.display_name()
		return "%s: %d/%d HP" % [fighter.display_name(), fighter.hp(), fighter.max_hp()]
	var troop: TroopState = fighter.troop
	var start: Array = before.get(troop, [troop.soldiers(), troop.wounded, troop.dead()]) as Array
	var dead: int = troop.dead() - int(start[2])
	var wounded: int = troop.wounded - int(start[1])
	var text: String = "%s: " % fighter.display_name()
	if dead == 0 and wounded == 0:
		text += "no losses"
	else:
		text += "%d dead, %d wounded" % [dead, wounded]
	if troop.soldiers() == 0:
		text += " (wiped out)"
	else:
		text += " (%d left)" % troop.soldiers()
	if fighter.fled:
		text += ", fled"
	return text


static func outcome_text(outcome: String) -> String:
	match outcome:
		ArmyBattle.OUTCOME_VICTORY:
			return "You win"
		ArmyBattle.OUTCOME_DEFEAT:
			return "You lose"
		ArmyBattle.OUTCOME_RETREATED:
			return "Retreat"
		ArmyBattle.OUTCOME_STALEMATE:
			return "Stalemate"
	return outcome
