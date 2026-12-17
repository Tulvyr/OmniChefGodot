class_name GoblinBrain
extends RefCounted
## How a goblin fights in real time: close in, circle just out of reach, then step in and attack
## when its pause is over and few enough others are attacking. It can't change its mind once an
## attack has started, which is what gives you time to answer it.

var fighter: ActionFighter
## Stepping in to attack or attacking: counts towards ATTACKERS_AT_ONCE.
var committed: bool = false
var _rng: GameRng
var _pause: float = 0.0
var _side: float = 1.0
var _next_attack: String = ""
var _attacking: bool = false


static func create(fighter_: ActionFighter, rng: GameRng) -> GoblinBrain:
	var made: GoblinBrain = GoblinBrain.new()
	made.fighter = fighter_
	made._rng = rng
	made._plan()
	return made


## Choose the next attack, how long to wait before it and which way to circle.
func _plan() -> void:
	var attacks: Array = fighter.style["attacks"] as Array
	var pause: Array = fighter.style["pause"] as Array
	_next_attack = str(attacks[_rng.roll_int(0, attacks.size() - 1)])
	_pause = lerpf(float(pause[0]), float(pause[1]), _rng.next_float())
	_side = 1.0 if _rng.next_float() < 0.5 else -1.0
	committed = false


## Decide what to do this instant, [param distance] metres from its target. Asks the fighter to
## attack when it's time. Returns where to walk: x sideways, y towards the target (negative is away).
func think(delta: float, distance: float, may_attack: bool) -> Vector2:
	if fighter.state != ActionFighter.FREE:
		return Vector2.ZERO
	if _attacking:  # the attack is over, or it was staggered out of it
		_attacking = false
		committed = false
	var circle: float = float(fighter.style["circle"])
	if committed and _pause < -3.0:
		_plan()  # it couldn't get there; try something else
	_pause -= delta
	if distance > circle * 1.6:
		return Vector2(0.0, 1.0)
	if _pause > 0.0 or not (may_attack or committed):
		return Vector2(_side * 0.55, clampf(distance - circle, -0.8, 0.8))
	committed = true
	var rules: Dictionary = ActionFighter.attack_rules(_next_attack)
	if distance <= float(rules["reach"]):
		fighter.ask(_next_attack)
		_plan()
		_attacking = true
		committed = true
		return Vector2.ZERO
	return Vector2(0.0, 1.0)
