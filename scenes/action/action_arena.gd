extends Node3D
## The real-time combat test (Dark Souls style): you control one Fighter in a small arena against
## three goblins. The controls are on screen and in docs/EDITOR_GUIDE.md.
##
## Who does what: [ActionFighter] times everything, [ActionHits] works out a hit, [GoblinBrain]
## plays the goblins, [ActionBody] moves and shows a fighter. This scene builds the arena, reads
## your controls and passes hits on. The numbers are in data/action/action_combat.json.

const MENU_SCENE: String = "res://scenes/battle/battle_menu.tscn"
const RADIUS: float = 13.0
const PILLARS: Array[Vector3] = [Vector3(-6.0, 0.0, -2.5), Vector3(6.5, 0.0, -1.0), Vector3(-4.0, 0.0, 6.0), Vector3(3.0, 0.0, -8.0)]
const STARTS: Array[Vector3] = [Vector3(-3.5, 0.0, -7.0), Vector3(3.0, 0.0, -5.0), Vector3(0.0, 0.0, -9.5)]
const HERO_START: Vector3 = Vector3(0.0, 0.0, 7.5)
const LOCK_RANGE: float = 18.0
const PERSONAL_SPACE: float = 1.5
const END_PANEL_AFTER: float = 1.4

var hero: ActionBody
var enemies: Array[ActionBody] = []
## The enemy you're locked on to, or null.
var locked: ActionBody
var camera: ActionCamera
var hud: ActionHud
## "", "victory" or "defeat".
var outcome: String = ""
var paused: bool = false
## Shows the testing panel while paused; only ever on when the game runs from the editor.
var testing_tools: bool = ActionStatTester.available()
var _tester: ActionStatTester
## The testing panel's choices, kept for the next fight: {} for the hero as it comes.
var _wanted_stats: Dictionary = {}
var _test_weapon: int = 0
var _seed: int = 0
var _brains: Dictionary = {}  # ActionBody -> GoblinBrain
var _rng: GameRng
var _freeze: float = 0.0
var _since_end: float = 0.0


func _ready() -> void:
	_build_arena()
	camera = ActionCamera.new()
	add_child(camera)
	camera.view.make_current()
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	hud = ActionHud.new()
	hud.arena = self
	hud.resume_pressed.connect(func() -> void: set_paused(false))
	hud.restart_pressed.connect(func() -> void: start(randi() % 100000))
	hud.menu_pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	layer.add_child(hud)
	if testing_tools:
		_tester = ActionStatTester.new()
		_tester.position = Vector2(30.0, 90.0)
		_tester.changed.connect(_change_hero)
		layer.add_child(_tester)
	start(int(Time.get_unix_time_from_system()) % 100000)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ----- setting up -----


## Start a new fight. The same seed makes the same fighters.
func start(new_seed: int) -> void:
	for body: ActionBody in _everyone():
		body.queue_free()
	hero = null
	enemies.clear()
	_brains.clear()
	locked = null
	outcome = ""
	_freeze = 0.0
	_since_end = 0.0
	_seed = new_seed
	_rng = GameRng.from_seed(new_seed)
	var data: GameDataStore = GameDataStore.shared()
	var errors: Array[String] = []
	_add_hero(HERO_START, 0.0)
	if hero == null:
		return
	for spec: Variant in data.array_value(ActionFighter.TABLE, "ENEMIES"):
		var number: int = enemies.size()
		var goblin: EnemyState = TestFight.make_goblin(spec as Dictionary, _rng, number + 1, errors, data.int_value(ActionFighter.TABLE, "ENEMY_LEVEL"))
		if goblin == null:
			push_error("The combat test couldn't make a goblin: " + " ".join(errors))
			return
		var body: ActionBody = _add_body(BattleUnit.create(goblin.enemy_id, goblin, "foes"), str((spec as Dictionary)["style"]),
			Color(0.55, 0.22, 0.2), STARTS[number % STARTS.size()])
		body.rotation.y = PI
		enemies.append(body)
		_brains[body] = GoblinBrain.create(body.fighter, _rng)
	camera.reset(HERO_START)
	hud.clear()
	set_paused(false)


## Make the hero, with the testing panel's stats and weapon if any were picked.
func _add_hero(at: Vector3, turned: float) -> void:
	var spec: Dictionary = GameDataStore.shared().dict_value(ActionFighter.TABLE, "HERO").duplicate(true)
	if testing_tools and _test_weapon > 0:
		spec["weapon"] = ActionStatTester.test_weapons()[_test_weapon]
		spec["shield"] = str((spec["weapon"] as Dictionary)["slot"]) != "twohand"
	var errors: Array[String] = []
	var character: CharacterState = TestFight.make_hero(spec, GameRng.from_seed(_seed), errors)
	if character != null and testing_tools and not _wanted_stats.is_empty():
		var extra: Dictionary = {}
		for stat: String in _wanted_stats:
			extra[stat] = int(_wanted_stats[stat]) - character.total_stat(stat)
		spec["stats"] = extra
		character = TestFight.make_hero(spec, GameRng.from_seed(_seed), errors)
	if character == null:
		push_error("The combat test couldn't make its hero: " + " ".join(errors))
		return
	hero = _add_body(BattleUnit.create("hero", character, "party"), "hero", Color(0.26, 0.42, 0.75), at)
	hero.rotation.y = turned


## The testing panel changed something: swap in the new hero where the old one stands, healed.
func _change_hero(stats: Dictionary, weapon: int) -> void:
	if not testing_tools or hero == null:
		return
	_wanted_stats = stats
	_test_weapon = weapon
	var old: ActionBody = hero
	hero = null
	_add_hero(old.global_position, old.rotation.y)
	old.queue_free()
	_tester.show_fighter(hero.fighter)


func _add_body(unit: BattleUnit, style: String, color: Color, at: Vector3) -> ActionBody:
	var body: ActionBody = ActionBody.create(ActionFighter.create(unit, style, style == "hero"), color)
	body.position = at
	add_child(body)
	return body


func _everyone() -> Array[ActionBody]:
	var result: Array[ActionBody] = enemies.duplicate()
	if hero != null:
		result.push_front(hero)
	return result


func _build_arena() -> void:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	var world: WorldEnvironment = WorldEnvironment.new()
	var air: Environment = Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(0.32, 0.37, 0.45)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.7, 0.78, 0.95)
	air.ambient_light_energy = 0.55
	air.ssao_enabled = true
	world.environment = air
	add_child(world)
	_add_mesh(_cylinder(RADIUS + 1.0, RADIUS + 1.0, 0.2), Color(0.42, 0.39, 0.34), Vector3(0.0, -0.1, 0.0))
	# Rings on the floor, so you can judge distance and speed.
	for ring: int in range(1, 5):
		var line: TorusMesh = TorusMesh.new()
		line.inner_radius = ring * 3.0 - 0.04
		line.outer_radius = ring * 3.0 + 0.04
		_add_mesh(line, Color(0.33, 0.3, 0.26), Vector3(0.0, -0.02, 0.0))
	for i: int in 28:
		var angle: float = TAU * i / 28.0
		var height: float = 2.2 + 0.5 * (i % 3)
		var size: Vector3 = Vector3(3.3, height, 1.0)
		var at: Vector3 = Vector3(sin(angle), 0.0, cos(angle)) * (RADIUS + 0.6) + Vector3.UP * height / 2.0
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = size
		_add_mesh(mesh, Color(0.36, 0.35, 0.37).darkened(0.05 * (i % 2)), at, angle)
		var box: BoxShape3D = BoxShape3D.new()
		box.size = size
		_add_solid(box, at, angle)
	for pillar: Vector3 in PILLARS:
		_add_mesh(_cylinder(0.6, 0.72, 4.0), Color(0.52, 0.5, 0.48), pillar + Vector3.UP * 2.0)
		var column: CylinderShape3D = CylinderShape3D.new()
		column.radius = 0.7
		column.height = 4.0
		_add_solid(column, pillar + Vector3.UP * 2.0)


func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	return mesh


func _add_mesh(mesh: Mesh, color: Color, at: Vector3, turned: float = 0.0) -> void:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.95
	part.material_override = paint
	part.position = at
	part.rotation.y = turned
	add_child(part)


func _add_solid(form: Shape3D, at: Vector3, turned: float = 0.0) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = form
	body.add_child(shape)
	body.position = at
	body.rotation.y = turned
	add_child(body)


# ----- your controls -----


func set_paused(pause: bool) -> void:
	paused = pause
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if pause else Input.MOUSE_MODE_CAPTURED
	_show_tester(pause)
	if pause:
		hud.show_panel("Paused", true)
	else:
		hud.hide_panel()


func _show_tester(shown: bool) -> void:
	if _tester != null:
		_tester.visible = shown
		if shown and hero != null:
			_tester.show_fighter(hero.fighter)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and hud != null and outcome.is_empty() and not paused:
		set_paused(true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.is_pressed() and not event.is_echo():
			_press_key((event as InputEventKey).physical_keycode)
		return
	if paused or not outcome.is_empty():
		return
	if event is InputEventMouseMotion:
		camera.turn((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and event.is_pressed():
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				hero.fighter.ask("heavy" if Input.is_physical_key_pressed(KEY_SHIFT) else "light")
			MOUSE_BUTTON_WHEEL_UP:
				switch_target(1)
			MOUSE_BUTTON_WHEEL_DOWN:
				switch_target(-1)


func _press_key(key: Key) -> void:
	if not outcome.is_empty():
		return
	if key == KEY_ESCAPE:
		set_paused(not paused)
	elif paused:
		return
	elif key == KEY_SPACE:
		hero.fighter.ask("roll")
	elif key == KEY_E:
		hero.fighter.ask("heavy")
	elif key == KEY_Q:
		toggle_lock()


## Held controls: walking, sprinting and blocking.
func _read_held_controls() -> void:
	var walk: Vector2 = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))).limit_length(1.0)
	hero.intent = camera.flat_direction(walk)
	hero.fighter.wants_sprint = Input.is_physical_key_pressed(KEY_SHIFT) and walk.length() > 0.1
	hero.fighter.wants_block = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


# ----- locking on -----


func _can_lock(enemy: ActionBody) -> bool:
	return enemy.fighter.is_alive() and enemy.global_position.distance_to(hero.global_position) <= LOCK_RANGE


## The enemies you could lock on to, from left to right of where the camera looks.
func _lockable() -> Array[ActionBody]:
	var result: Array[ActionBody] = enemies.filter(_can_lock)
	result.sort_custom(func(a: ActionBody, b: ActionBody) -> bool: return _off_centre(a) < _off_centre(b))
	return result


## How far right (or left, negative) of the camera's middle an enemy is, in radians.
func _off_centre(enemy: ActionBody) -> float:
	var away: Vector3 = enemy.global_position - hero.global_position
	return angle_difference(atan2(-away.x, -away.z), deg_to_rad(camera.turned))


## Lock on to the enemy nearest the middle of the view, or let go.
func toggle_lock() -> void:
	if locked != null:
		locked = null
		return
	for enemy: ActionBody in _lockable():
		if locked == null or absf(_off_centre(enemy)) < absf(_off_centre(locked)):
			locked = enemy


## The next target to the right (1) or left (-1).
func switch_target(step: int) -> void:
	var choices: Array[ActionBody] = _lockable()
	if locked != null and choices.size() > 1:
		locked = choices[posmod(choices.find(locked) + step, choices.size())]


## Let go of a target out of range; after a kill, go on to the next enemy.
func _check_lock() -> void:
	if locked == null or _can_lock(locked):
		return
	var fell: bool = not locked.fighter.is_alive()
	locked = null
	if fell:
		toggle_lock()


# ----- the fight -----


func _physics_process(delta: float) -> void:
	if paused or hero == null:
		return
	# A blow that lands stops everything for a moment, which makes it feel heavy.
	if _freeze > 0.0:
		_freeze -= delta
		return
	if outcome.is_empty():
		_read_held_controls()
		_think(delta)
	else:
		_wind_down(delta)
	_check_lock()
	_face_hero()
	for body: ActionBody in _everyone():
		body.step(delta)
	for body: ActionBody in _everyone():
		_land_hits(body)


func _process(delta: float) -> void:
	if not paused and hero != null:
		camera.follow(delta, hero.global_position, locked)


## Face the locked target, or else the way you walk.
func _face_hero() -> void:
	if locked != null and not hero.fighter.is_sprinting():
		hero.look = locked.global_position - hero.global_position
	else:
		hero.look = hero.intent if hero.intent.length() > 0.1 else hero.forward()


func _think(delta: float) -> void:
	var most: int = GameDataStore.shared().int_value(ActionFighter.TABLE, "ATTACKERS_AT_ONCE")
	for enemy: ActionBody in enemies:
		if not enemy.fighter.is_alive():
			continue
		var attacking: int = enemies.filter(func(other: ActionBody) -> bool:
			return other.fighter.is_alive() and (_brains[other] as GoblinBrain).committed).size()
		var toward: Vector3 = hero.global_position - enemy.global_position
		toward.y = 0.0
		var walk: Vector2 = (_brains[enemy] as GoblinBrain).think(delta, toward.length(), attacking < most)
		enemy.look = toward
		toward = toward.normalized()
		enemy.intent = toward * walk.y + toward.cross(Vector3.UP) * walk.x + _room(enemy)


## Keep goblins out of each other and steer them around pillars.
func _room(enemy: ActionBody) -> Vector3:
	var push: Vector3 = Vector3.ZERO
	for other: ActionBody in enemies:
		if other != enemy and other.fighter.is_alive():
			push += _away_from(enemy, other.global_position, PERSONAL_SPACE)
	for pillar: Vector3 in PILLARS:
		push += _away_from(enemy, pillar, 1.8).rotated(Vector3.UP, 0.9) * 1.5
	return push


func _away_from(enemy: ActionBody, point: Vector3, space: float) -> Vector3:
	var away: Vector3 = enemy.global_position - point
	away.y = 0.0
	return away.normalized() * (1.0 - away.length() / space) if away.length() < space else Vector3.ZERO


func _land_hits(attacker: ActionBody) -> void:
	if attacker.fighter.phase() != ActionFighter.ACTIVE:
		return
	for victim: ActionBody in attacker.touching():
		var hit: Dictionary = ActionHits.resolve(attacker.fighter, victim.fighter, victim.angle_to_point(attacker.global_position), _rng)
		if not hit.is_empty() and str(hit["result"]) != ActionHits.DODGED:
			_show_hit(attacker, victim, hit)
	if not outcome.is_empty():
		return
	if not hero.fighter.is_alive():
		outcome = "defeat"
	elif not enemies.any(func(enemy: ActionBody) -> bool: return enemy.fighter.is_alive()):
		outcome = "victory"


func _show_hit(attacker: ActionBody, victim: ActionBody, hit: Dictionary) -> void:
	var heavy: bool = float(ActionFighter.attack_rules(attacker.fighter.attack)["impact"]) >= 50.0
	var blocked: bool = str(hit["result"]) == ActionHits.BLOCKED
	var critical: bool = bool(hit["critical"])
	var text: String = str(hit["damage"])
	if blocked:
		text = "Blocked " + text
	elif str(hit["result"]) == ActionHits.GUARD_BROKEN:
		text = "Guard broken! " + text
	var color: Color = Color(1.0, 0.85, 0.3) if critical else (Color(1.0, 0.45, 0.35) if victim == hero else Color.WHITE)
	hud.add_number(victim.global_position + Vector3.UP * 1.7 * victim.size, text, color, heavy or critical)
	if not blocked:
		victim.flash()
	victim.shove(victim.global_position - attacker.global_position, (2.0 if blocked else 3.0) * (1.7 if heavy else 1.0) / victim.size)
	_freeze = 0.03 if blocked else (0.1 if heavy or bool(hit["killed"]) else 0.055)
	camera.shake(0.12 if heavy else (0.09 if victim == hero else 0.05))


## Let the last blow play out, then show the result.
func _wind_down(delta: float) -> void:
	hero.fighter.wants_block = false
	hero.fighter.wants_sprint = false
	for body: ActionBody in _everyone():
		body.intent = Vector3.ZERO
	var before: float = _since_end
	_since_end += delta
	if before < END_PANEL_AFTER and _since_end >= END_PANEL_AFTER:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		locked = null
		_show_tester(true)
		hud.show_panel("Victory!" if outcome == "victory" else "You died", false)
