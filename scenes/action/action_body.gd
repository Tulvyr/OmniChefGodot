class_name ActionBody
extends CharacterBody3D
## A fighter's body in the real-time combat test: it moves, turns, rolls and swings as its
## [ActionFighter] says, and its weapon carries the hitbox. The figure is made of simple shapes
## and posed by code, so there are no animation files yet. It faces -z.

const WORLD_LAYER: int = 1
const HERO_LAYER: int = 2
const ENEMY_LAYER: int = 4
const FLASH_TIME: float = 0.1
## The arm at rest: degrees up, degrees left, metres forward.
const REST: Vector3 = Vector3(38.0, -18.0, 0.0)
## Blocking with the weapon itself, held across the body.
const PARRY: Vector3 = Vector3(22.0, 62.0, 0.25)
const SHOULDER: Vector3 = Vector3(0.36, 1.12, -0.05)

var fighter: ActionFighter
var size: float = 1.0
## Where it wants to walk (length up to 1) and which way it wants to face.
var intent: Vector3 = Vector3.ZERO
var look: Vector3 = Vector3.FORWARD
var hitbox: Area3D
var _roll_toward: Vector3 = Vector3.ZERO
var _spin: Node3D
var _figure: Node3D
var _arm: Node3D
var _shield: Node3D
var _legs: Array[Node3D] = []
## What the weapon is painted with; an enemy's glows as it winds up.
var _weapon_paints: Array[ShaderMaterial] = []
var _meshes: Array[MeshInstance3D] = []
var _flash_paint: StandardMaterial3D
var _flash_left: float = 0.0
var _steps: float = 0.0
var _push: Vector3 = Vector3.ZERO
var _last_state: String = ActionFighter.FREE
var _arm_pose: Vector3 = REST
var _fallen: float = 0.0


static func create(fighter_: ActionFighter, color: Color) -> ActionBody:
	var made: ActionBody = ActionBody.new()
	made.fighter = fighter_
	made.size = float(fighter_.style["size"])
	made._build(color)
	return made


func _build(color: Color) -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = HERO_LAYER if fighter.is_hero else ENEMY_LAYER
	collision_mask = WORLD_LAYER | HERO_LAYER | ENEMY_LAYER
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.34 * size
	capsule.height = 1.7 * size
	shape.shape = capsule
	shape.position.y = 0.85 * size
	add_child(shape)
	_flash_paint = StandardMaterial3D.new()
	_flash_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spin = Node3D.new()
	_spin.position.y = 0.6 * size
	_spin.scale = Vector3.ONE * size
	add_child(_spin)
	_figure = Node3D.new()
	_figure.position.y = -0.6
	_spin.add_child(_figure)
	_part(_figure, ArtLook.prism(0.30, 0.19, 0.5, 6), color, Vector3(0.0, 1.14, 0.0))
	_part(_figure, ArtLook.prism(0.21, 0.23, 0.12, 6), ArtLook.color("leather"), Vector3(0.0, 0.86, 0.0))
	_part(_figure, _box(Vector3(0.1, 0.1, 0.04)), ArtLook.color("steel"), Vector3(0.0, 0.86, -0.22))
	var skin: Color = _skin()
	_part(_figure, ArtLook.gem(0.19), skin, Vector3(0.0, 1.6, 0.0))
	_part(_figure, ArtLook.prism(0.0, 0.045, 0.12, 4), skin.darkened(0.15), Vector3(0.0, 1.57, -0.21)).rotation_degrees.x = -60.0
	_dress(color)
	for side: float in [-1.0, 1.0]:
		if not fighter.is_hero:
			_part(_figure, ArtLook.prism(0.0, 0.07, 0.34, 4), skin, Vector3(side * 0.3, 1.66, 0.0)).rotation_degrees.z = -side * 72.0
		var leg: Node3D = Node3D.new()
		leg.position = Vector3(side * 0.14, 0.68, 0.0)
		_figure.add_child(leg)
		_part(leg, ArtLook.prism(0.115, 0.075, 0.44, 5), ArtLook.color("ink").lightened(0.12), Vector3(0.0, -0.2, 0.0))
		_part(leg, ArtLook.prism(0.105, 0.085, 0.28, 5), ArtLook.color("leather"), Vector3(0.0, -0.5, 0.0))
		_part(leg, _box(Vector3(0.15, 0.1, 0.28)), ArtLook.color("leather").darkened(0.3), Vector3(0.0, -0.63, -0.05))
		_legs.append(leg)
	_build_weapon()
	if fighter.is_hero and fighter.unit.shield() != null:
		_shield = Node3D.new()
		_figure.add_child(_shield)
		_part(_shield, _box(Vector3(0.52, 0.7, 0.07)), ArtLook.color("teal"), Vector3.ZERO)
		_part(_shield, _box(Vector3(0.6, 0.1, 0.09)), ArtLook.color("steel"), Vector3.ZERO)
		_part(_shield, _box(Vector3(0.16, 0.16, 0.12)), ArtLook.color("cream"), Vector3(0.0, 0.0, -0.03))


func _skin() -> Color:
	return ArtLook.color("cream" if fighter.is_hero else "goblin")


## What makes it more than a dummy: the hero's spiky hair, scarf and ragged coat; a goblin's bone
## mask and torn cloth.
func _dress(color: Color) -> void:
	if fighter.is_hero:
		var hair: Color = ArtLook.color("ink").lerp(ArtLook.color("leather"), 0.3)
		_part(_figure, ArtLook.gem(0.2, 6), hair, Vector3(0.0, 1.67, 0.045))
		for spike: Array in [[0.0, 1.86, 0.02, -15.0, 0.0], [-0.13, 1.8, 0.06, 10.0, 38.0], [0.13, 1.8, 0.06, 10.0, -38.0],
				[0.0, 1.76, 0.2, 70.0, 0.0], [-0.12, 1.64, 0.19, 95.0, 25.0], [0.12, 1.64, 0.19, 95.0, -25.0],
				[-0.1, 1.76, -0.14, -100.0, 18.0], [0.08, 1.78, -0.14, -110.0, -14.0]]:
			_part(_figure, ArtLook.prism(0.0, 0.085, 0.26, 4), hair, Vector3(spike[0] as float, spike[1] as float, spike[2] as float)) \
				.rotation_degrees = Vector3(spike[3] as float, 0.0, spike[4] as float)
		for side: float in [-1.0, 1.0]:
			_part(_figure, _box(Vector3(0.07, 0.055, 0.02)), ArtLook.color("cloud"), Vector3(side * 0.075, 1.625, -0.175))
			_part(_figure, _box(Vector3(0.032, 0.055, 0.02)), ArtLook.color("ink"), Vector3(side * 0.07, 1.625, -0.182))
			_part(_figure, _box(Vector3(0.09, 0.02, 0.03)), hair, Vector3(side * 0.075, 1.67, -0.18)).rotation_degrees.z = side * 14.0
		_part(_figure, ArtLook.prism(0.17, 0.27, 0.15, 7), ArtLook.color("teal"), Vector3(0.0, 1.41, 0.0))
	else:
		_part(_figure, _box(Vector3(0.2, 0.15, 0.05)), ArtLook.color("bone"), Vector3(0.0, 1.65, -0.17)).rotation_degrees.x = -8.0
		for side: float in [-1.0, 1.0]:
			_part(_figure, _box(Vector3(0.05, 0.035, 0.03)), ArtLook.color("red"), Vector3(side * 0.05, 1.66, -0.19)).rotation_degrees.z = side * 20.0
		for side: float in [-1.0, 1.0]:
			_part(_figure, ArtLook.prism(0.0, 0.1, 0.3, 4), ArtLook.color("bone"), Vector3(side * 0.31, 1.4, 0.0)).rotation_degrees.z = -side * 40.0
	# Strips of cloth from the belt, each a different length, open at the front.
	var strips: int = 7 if fighter.is_hero else 4
	var reach: float = 0.62 if fighter.is_hero else 0.3
	for i: int in strips:
		var angle: float = deg_to_rad(lerpf(-120.0, 120.0, float(i) / (strips - 1)))
		var long: float = reach * (0.8 + 0.2 * ((i * 3) % 4) / 2.0)
		var strip: MeshInstance3D = _part(_figure, ArtLook.prism(0.11, 0.0, long, 4), color, Vector3(sin(angle) * 0.25, 0.84 - long / 2.0, cos(angle) * 0.25))
		strip.rotation = Vector3(-0.28, angle, 0.0)
		strip.scale.z = 0.3


## The arm, what it holds and the hitbox along it.
func _build_weapon() -> void:
	_arm = Node3D.new()
	_figure.add_child(_arm)
	_part(_arm, _box(Vector3(0.13, 0.13, 0.5)), _skin(), Vector3(0.0, 0.0, -0.22))
	_part(_arm, _box(Vector3(0.17, 0.17, 0.22)), ArtLook.color("leather"), Vector3(0.0, 0.0, -0.3))
	var steel: Color = ArtLook.color("steel")
	var wood: Color = ArtLook.color("leather")
	var kind: String = str((fighter.style.get("attacks", [""]) as Array)[0])
	var length: float = fighter.weapon_length() if fighter.is_hero else 0.7
	var first: int = _meshes.size()
	if kind == "thrust":
		length = 1.5
		_part(_arm, _box(Vector3(0.05, 0.05, length)), wood, Vector3(0.0, 0.0, -0.1 - length / 2.0))
		_part(_arm, _box(Vector3(0.12, 0.03, 0.3)), steel, Vector3(0.0, 0.0, -0.1 - length))
	elif kind == "smash":
		length = 1.15
		_part(_arm, _box(Vector3(0.08, 0.08, length)), wood, Vector3(0.0, 0.0, -0.3 - length / 2.0))
		_part(_arm, _box(Vector3(0.3, 0.3, 0.42)), steel.darkened(0.35), Vector3(0.0, 0.0, -0.25 - length))
	else:
		_part(_arm, _box(Vector3(0.035, 0.09, length)), steel, Vector3(0.0, 0.0, -0.48 - length / 2.0))
		_part(_arm, _box(Vector3(0.24, 0.06, 0.05)), wood, Vector3(0.0, 0.0, -0.48))
	for part: MeshInstance3D in _meshes.slice(first):
		_weapon_paints.append(part.material_override as ShaderMaterial)
	hitbox = Area3D.new()
	hitbox.collision_layer = 0
	hitbox.collision_mask = ENEMY_LAYER if fighter.is_hero else HERO_LAYER
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(0.3, 0.5, length + 0.45)
	shape.shape = box
	shape.position.z = -0.2 - box.size.z / 2.0
	hitbox.add_child(shape)
	_arm.add_child(hitbox)


func _box(box_size: Vector3) -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = box_size
	return mesh


func _part(parent: Node3D, mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = ArtLook.paint(color, 0.45, 5.0)
	part.position = at
	parent.add_child(part)
	_meshes.append(part)
	return part


# ----- moving -----


func forward() -> Vector3:
	return -global_basis.z


## Degrees between straight ahead and a point (0 in front, 180 behind).
func angle_to_point(point: Vector3) -> float:
	var flat: Vector3 = Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)
	return rad_to_deg(forward().angle_to(flat)) if flat.length() > 0.01 else 0.0


## Move everything on by [param delta] seconds.
func step(delta: float) -> void:
	fighter.tick(delta)
	if fighter.state != _last_state:
		_begin_state()
	_turn(delta)
	_push = _push.move_toward(Vector3.ZERO, 14.0 * delta)
	velocity = _wanted_velocity() + _push
	var before: Vector3 = global_position
	move_and_slide()
	global_position.y = 0.0
	_pose(delta, global_position.distance_to(before))


func _begin_state() -> void:
	_last_state = fighter.state
	# Roll past enemies, but never through walls.
	collision_mask = WORLD_LAYER if fighter.state in [ActionFighter.ROLL, ActionFighter.DEAD] else WORLD_LAYER | HERO_LAYER | ENEMY_LAYER
	if fighter.state == ActionFighter.ROLL:
		_roll_toward = intent.normalized() if intent.length() > 0.1 else forward()
		rotation.y = atan2(-_roll_toward.x, -_roll_toward.z)
	elif fighter.state == ActionFighter.DEAD:
		collision_layer = 0


## Turn towards [member look]: freely while free, slower while winding up, not at all once the
## weapon is coming down. That's what makes an attack possible to step around.
func _turn(delta: float) -> void:
	var rate: float = deg_to_rad(float(fighter.style["turn"]))
	if fighter.phase() == ActionFighter.WIND_UP:
		rate *= 1.0 if fighter.is_hero else 0.45
	elif fighter.state != ActionFighter.FREE:
		return
	if look.length() > 0.01:
		rotation.y = rotate_toward(rotation.y, atan2(-look.x, -look.z), rate * delta)


func _wanted_velocity() -> Vector3:
	if fighter.state == ActionFighter.FREE:
		return intent.limit_length(1.0) * fighter.speed()
	if fighter.state == ActionFighter.ROLL:
		# Fast at first, slowing to a stop: it adds up to ROLL's "distance".
		var time: float = ActionFighter._rule("ROLL", "time")
		var left: float = 1.0 - clampf(fighter.state_time / time, 0.0, 1.0)
		return _roll_toward * ActionFighter._rule("ROLL", "distance") / time * 2.0 * left
	if fighter.state == ActionFighter.ATTACK and fighter.phase() != ActionFighter.RECOVERY:
		var rules: Dictionary = ActionFighter.attack_rules(fighter.attack)
		var lead: float = minf(0.2, float(rules["wind_up"]) * 0.6)
		if fighter.state_time >= float(rules["wind_up"]) - lead:
			return forward() * float(rules["lunge"]) / (lead + float(rules["active"])) * fighter.swing_speed()
	return Vector3.ZERO


## Knocked back from a blow.
func shove(direction: Vector3, strength: float) -> void:
	_push = Vector3(direction.x, 0.0, direction.z).normalized() * strength


func flash() -> void:
	_flash_left = FLASH_TIME
	for mesh: MeshInstance3D in _meshes:
		mesh.material_overlay = _flash_paint


## Everyone the weapon is touching.
func touching() -> Array[ActionBody]:
	var result: Array[ActionBody] = []
	for body: Node3D in hitbox.get_overlapping_bodies():
		if body is ActionBody:
			result.append(body as ActionBody)
	return result


# ----- posing -----


func _pose(delta: float, moved: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			for mesh: MeshInstance3D in _meshes:
				mesh.material_overlay = null
	_pose_arm(delta)
	var smooth: float = 1.0 - exp(-14.0 * delta)
	var lean: float = 0.0
	if fighter.state == ActionFighter.STAGGER:
		lean = 24.0
	elif fighter.is_sprinting() and moved > 0.0:
		lean = -14.0
	elif fighter.phase() == ActionFighter.ACTIVE:
		lean = -12.0
	var twist: float = clampf(_arm_pose.y * 0.3, -30.0, 30.0) if fighter.state == ActionFighter.ATTACK else 0.0
	_figure.rotation_degrees = _figure.rotation_degrees.lerp(Vector3(lean, twist, 0.0), smooth)
	_steps += moved * 4.2 / size
	var stride: float = 34.0 if fighter.state == ActionFighter.FREE and moved > 0.002 else 0.0
	for i: int in _legs.size():
		_legs[i].rotation_degrees.x = lerpf(_legs[i].rotation_degrees.x, sin(_steps + PI * i) * stride, smooth)
	_spin.rotation.x = 0.0
	_spin.scale = Vector3.ONE * size
	if fighter.state == ActionFighter.ROLL:
		var share: float = clampf(fighter.state_time / (ActionFighter._rule("ROLL", "time") * 0.8), 0.0, 1.0)
		_spin.rotation.x = -TAU * share
		_spin.scale *= 1.0 - 0.3 * sin(PI * share)
	elif fighter.state == ActionFighter.DEAD:
		_fallen = minf(1.0, _fallen + delta * 2.6)
		_spin.rotation.x = PI / 2.0 * _fallen * _fallen
		_spin.position.y = lerpf(0.6 * size, 0.3 * size, _fallen)
	if _shield != null:
		var up: bool = fighter.is_blocking()
		_shield.position = _shield.position.lerp(Vector3(-0.08, 1.12, -0.5) if up else Vector3(-0.42, 0.95, -0.08), smooth)
		_shield.rotation_degrees.y = lerpf(_shield.rotation_degrees.y, 0.0 if up else 70.0, smooth)


## Where each swing starts and ends: degrees up, degrees left, metres forward.
func _swing_ends() -> Array[Vector3]:
	match str(ActionFighter.attack_rules(fighter.attack)["swing"]):
		"left":
			return [Vector3(-4.0, -125.0, 0.0), Vector3(-10.0, 85.0, 0.1)]
		"right":
			return [Vector3(-4.0, 115.0, 0.0), Vector3(-10.0, -85.0, 0.1)]
		"overhead":
			return [Vector3(135.0, 6.0, 0.0), Vector3(-38.0, 6.0, 0.15)]
	return [Vector3(4.0, 4.0, -0.45), Vector3(-4.0, 6.0, 0.65)]  # thrust


func _pose_arm(delta: float) -> void:
	var glow: float = 0.0
	if fighter.state != ActionFighter.ATTACK:
		var held: Vector3 = PARRY if fighter.is_blocking() and _shield == null else REST
		_arm_pose = _arm_pose.lerp(held, 1.0 - exp(-12.0 * delta))
	else:
		var ends: Array[Vector3] = _swing_ends()
		var share: float = fighter.phase_progress()
		match fighter.phase():
			ActionFighter.WIND_UP:
				_arm_pose = _arm_pose.lerp(ends[0], clampf(share * share + 8.0 * delta, 0.0, 1.0))
				glow = share * share
			ActionFighter.ACTIVE:
				_arm_pose = ends[0].lerp(ends[1], share)
				glow = 1.0
			_:
				_arm_pose = ends[1].lerp(REST, smoothstep(0.35, 1.0, share))
	_arm.rotation_degrees = Vector3(_arm_pose.x, _arm_pose.y, 0.0)
	_arm.position = SHOULDER + Vector3(0.0, 0.0, -_arm_pose.z)
	# Enemy weapons glow brighter as they wind up: your warning.
	if not fighter.is_hero:
		for paint: ShaderMaterial in _weapon_paints:
			paint.set_shader_parameter("glow", glow)
