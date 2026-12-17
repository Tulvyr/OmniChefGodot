class_name ActionFighter
extends RefCounted
## One fighter in real-time combat: what it's doing this instant, its stamina and its poise.
## Rules and timing only, moved on by [method tick]; the scene does the moving and drawing, and
## [ActionHits] works out what a weapon that touches it does. Stats, HP and gear are the normal
## game's, through a [BattleUnit]. Every number is in data/action/action_combat.json.
##
## It is always in one state:
## - FREE: may move, sprint, block or start something
## - ATTACK: wind-up, then active (the weapon hurts), then recovery
## - ROLL: can't be hit between two moments of it
## - STAGGER: knocked out of what it was doing
## - DEAD
##
## Asking for an attack or a roll a moment too early is remembered (INPUT_BUFFER) and done as soon
## as it's possible. An action needs some stamina left, but may cost more than is left.

const TABLE: String = "action/action_combat"
const FREE: String = "free"
const ATTACK: String = "attack"
const ROLL: String = "roll"
const STAGGER: String = "stagger"
const DEAD: String = "dead"
const WIND_UP: String = "wind_up"
const ACTIVE: String = "active"
const RECOVERY: String = "recovery"

var unit: BattleUnit
var style: Dictionary = {}
var is_hero: bool = false
var state: String = FREE
## Seconds spent in the current state. An attack's clock runs at [method swing_speed].
var state_time: float = 0.0
## The attack being made, a key of ATTACKS.
var attack: String = ""
var stamina: float = 0.0
## Set by whoever controls it: holding the shield up, and running.
var wants_block: bool = false
var wants_sprint: bool = false
## Those already hit by this swing: one swing hits each fighter once.
var struck: Array[ActionFighter] = []
var _weapon: Dictionary = {}
var _poise: float = 0.0
var _since_hit: float = 0.0
var _since_stagger: float = 1000.0
var _stagger_time: float = 0.0
var _regen_wait: float = 0.0
var _winded: bool = false
var _asked: String = ""
var _asked_left: float = 0.0


static func _rule(table: String, key: String) -> float:
	return float(GameDataStore.shared().dict_value(TABLE, table)[key])


static func attack_rules(id: String) -> Dictionary:
	return GameDataStore.shared().dict_value(TABLE, "ATTACKS").get(id, {}) as Dictionary


## The WEAPONS entry for an item, by its weapon type ("standard" for none or an unlisted one).
static func weapon_rules(item: ItemState) -> Dictionary:
	var kinds: Dictionary = GameDataStore.shared().dict_value(TABLE, "WEAPONS")
	for kind: Variant in kinds:
		if item != null and ((kinds[kind] as Dictionary)["types"] as Array).has(item.weapon_type):
			return kinds[kind] as Dictionary
	return kinds["standard"] as Dictionary


static func create(unit_: BattleUnit, style_name: String, hero: bool = false) -> ActionFighter:
	var made: ActionFighter = ActionFighter.new()
	made.unit = unit_
	made.style = GameDataStore.shared().dict_value(TABLE, "STYLES")[style_name] as Dictionary
	made.is_hero = hero
	made._weapon = weapon_rules(unit_.weapon() if hero else null)
	made.stamina = made.max_stamina()
	made._poise = made.max_poise()
	return made


# ----- what it's doing -----


func is_alive() -> bool:
	return state != DEAD


## In an attack: "wind_up", "active" or "recovery"; otherwise "".
func phase() -> String:
	if state != ATTACK:
		return ""
	var rules: Dictionary = attack_rules(attack)
	if state_time < float(rules["wind_up"]):
		return WIND_UP
	return ACTIVE if state_time < float(rules["wind_up"]) + float(rules["active"]) else RECOVERY


## How far through the current phase of an attack it is, 0 to 1.
func phase_progress() -> float:
	var rules: Dictionary = attack_rules(attack)
	var start: float = 0.0
	for name: String in [WIND_UP, ACTIVE, RECOVERY]:
		if name == phase():
			return clampf((state_time - start) / float(rules[name]), 0.0, 1.0)
		start += float(rules[name])
	return 0.0


## True in the part of a roll in which nothing can hit it.
func is_untouchable() -> bool:
	return state == ROLL and state_time >= _rule("ROLL", "safe_from") and state_time < _rule("ROLL", "safe_until")


func is_blocking() -> bool:
	return wants_block and state == FREE and stamina > 0.0 and (unit.shield() != null or (is_hero and unit.melee_weapon() != null))


func is_sprinting() -> bool:
	return wants_sprint and state == FREE and not is_blocking() and not _winded


# ----- what its stats and weapon change -----


## How fast its attacks go, 1 being the times in ATTACKS: the weapon's speed times Agility's
## bonus, which is capped (lower for enemies).
func swing_speed() -> float:
	var bonus: float = StatFormulas.attack_speed_multiplier(unit.stat("Agility")) - 1.0
	return float(_weapon["speed"]) * (1.0 + minf(bonus, _rule("SPEED_BONUS_CAP", "hero" if is_hero else "enemy")))


## How much its blows multiply the damage, impact (with Strength) or stamina cost of an attack.
func blow_factor(of: String) -> float:
	var factor: float = float(_weapon[of])
	if of == "impact":
		factor *= 1.0 + unit.stat("Strength") * GameDataStore.shared().float_value(TABLE, "IMPACT_PER_STRENGTH")
	return factor


## Stamina that blocking a blow of [param impact] costs: less with more Strength.
func block_cost(impact: float) -> float:
	var ease: float = 1.0 + unit.stat("Strength") * GameDataStore.shared().float_value(TABLE, "BLOCK_EASE_PER_STRENGTH")
	return impact * _rule("STAMINA", "BLOCK_PER_IMPACT") / ease


## Stamina regained a second, once it starts coming back.
func stamina_regen() -> float:
	return _rule("STAMINA", "REGEN") + _rule("STAMINA", "REGEN_PER_AGILITY") * unit.stat("Agility")


## The length of its blade, in metres.
func weapon_length() -> float:
	return float(_weapon["length"])


## How fast it may walk right now (0 while attacking, rolling or staggered).
func speed() -> float:
	if state != FREE:
		return 0.0
	if is_blocking():
		return float(style.get("blocking", style["walk"]))
	return float(style.get("sprint", style["walk"])) if is_sprinting() else float(style["walk"])


# ----- stamina and poise -----


func max_stamina() -> float:
	return _rule("STAMINA", "BASE") + _rule("STAMINA", "PER_VITALITY") * unit.stat("Vitality")


func max_poise() -> float:
	return float(style["poise"])


func spend_stamina(amount: float) -> void:
	if amount > 0.0:
		stamina = maxf(0.0, stamina - amount)
		_regen_wait = _rule("STAMINA", "REGEN_DELAY")


func _tick_stamina(delta: float) -> void:
	if is_sprinting():
		spend_stamina(_rule("STAMINA", "SPRINT_PER_SECOND") * delta)
		if stamina <= 0.0:
			_winded = true
		return
	if state == ATTACK or state == ROLL:
		return
	if _regen_wait > 0.0:
		_regen_wait -= delta
		return
	stamina = minf(max_stamina(), stamina + stamina_regen() * delta * (_rule("STAMINA", "REGEN_WHILE_BLOCKING") if is_blocking() else 1.0))
	if stamina >= _rule("STAMINA", "SPRINT_AGAIN_AT"):
		_winded = false


## Wear down its poise; at nothing left it's staggered. Returns whether it was.
func take_impact(impact: float) -> bool:
	_since_hit = 0.0
	_poise -= impact
	if _poise > 0.0 or _since_stagger < _rule("STAGGER", "grace"):
		return false
	stagger(_rule("STAGGER", "time"))
	return true


func stagger(seconds: float) -> void:
	_stagger_time = seconds
	_poise = max_poise()
	_asked = ""
	_enter(STAGGER)


func die() -> void:
	_enter(DEAD)


# ----- acting -----


## Ask for "light", "heavy", "roll" or an attack's name. It happens now or within INPUT_BUFFER.
func ask(action: String) -> void:
	_asked = action
	_asked_left = GameDataStore.shared().float_value(TABLE, "INPUT_BUFFER")


func tick(delta: float) -> void:
	if state == DEAD:
		return
	state_time += delta * (swing_speed() if state == ATTACK else 1.0)
	_since_hit += delta
	if state != STAGGER:
		_since_stagger += delta
	if _since_hit >= _rule("STAGGER", "poise_back_after"):
		_poise = max_poise()
	_finish_state()
	_tick_stamina(delta)
	_do_what_was_asked()
	_asked_left -= delta
	if _asked_left <= 0.0:
		_asked = ""


func _finish_state() -> void:
	match state:
		ATTACK:
			var rules: Dictionary = attack_rules(attack)
			var total: float = float(rules["wind_up"]) + float(rules["active"]) + float(rules["recovery"])
			if rules.has("then") and _can_chain():
				_start_attack(str(rules["then"]))
			elif state_time >= total:
				_enter(FREE)
		ROLL:
			if state_time >= _rule("ROLL", "time"):
				_enter(FREE)
		STAGGER:
			if state_time >= _stagger_time:
				_since_stagger = 0.0
				_enter(FREE)


## Late enough in an attack's recovery to roll out of it or go on to the next swing.
func _can_chain() -> bool:
	var rules: Dictionary = attack_rules(attack)
	return state == ATTACK and rules.has("chain_from") \
		and state_time >= float(rules["wind_up"]) + float(rules["active"]) + float(rules["chain_from"])


func _do_what_was_asked() -> void:
	if _asked.is_empty() or stamina <= 0.0 or not (state == FREE or _can_chain()):
		return
	var action: String = _asked
	_asked = ""
	if action == "roll":
		spend_stamina(_rule("STAMINA", "ROLL"))
		_enter(ROLL)
	elif action == "light":
		_start_attack(str(attack_rules(attack).get("next", "light_1")) if state == ATTACK else "light_1")
	else:
		_start_attack(action)


func _start_attack(id: String) -> void:
	attack = id
	struck.clear()
	spend_stamina(float(attack_rules(id)["stamina"]) * blow_factor("stamina"))
	_enter(ATTACK)


func _enter(next: String) -> void:
	state = next
	state_time = 0.0
	if next != ATTACK:
		attack = ""
