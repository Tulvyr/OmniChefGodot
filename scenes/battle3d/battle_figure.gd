class_name BattleFigure
extends Node3D
## One fighter on the 3D board: a placeholder figure made of simple shapes, coloured by side and
## holding something like its weapon. Elites and Bosses are bigger. It walks, strikes, flinches
## and falls; the moves queue up, so a fighter that walks and then attacks is seen doing both.

const BODY_HEIGHT: float = 1.15
const STEP_TIME: float = 0.11
const STRIKE_TIME: float = 0.12
const FALL_TIME: float = 0.35
const RANK_SCALES: Dictionary = {"Minion": 0.85, "Elite": 1.2, "Boss": 1.5}
const HERO_SKIN: Color = Color(0.93, 0.76, 0.62)
const GOBLIN_SKIN: Color = Color(0.48, 0.68, 0.32)
const STEEL: Color = Color(0.78, 0.8, 0.86)
const WOOD: Color = Color(0.45, 0.3, 0.18)

## Where it stands, or is on its way to.
var goal: Vector3 = Vector3.ZERO
var last_hp: int = 0
var left_board: bool = false
var _figure: Node3D
var _turn_disc: MeshInstance3D
var _target_ring: MeshInstance3D
var _selected_ring: MeshInstance3D
var _barrier: MeshInstance3D
var _bonds: Node3D
var _queue: Array[Callable] = []
var _running: bool = false
var _busy_until: int = 0


static func create(fighter: BattleUnit, color: Color) -> BattleFigure:
	var made: BattleFigure = BattleFigure.new()
	made.name = "Figure_" + fighter.key.validate_node_name()
	made.last_hp = fighter.hp()
	made._build(fighter, color)
	return made


## How tall it stands, for the name above its head and for clicking it.
static func height_for(fighter: BattleUnit) -> float:
	return (BODY_HEIGHT + 0.45) * float(RANK_SCALES.get(fighter.rank(), 1.0))


func _build(fighter: BattleUnit, color: Color) -> void:
	_figure = Node3D.new()
	add_child(_figure)
	_figure.scale = Vector3.ONE * float(RANK_SCALES.get(fighter.rank(), 1.0))
	var body: CapsuleMesh = CapsuleMesh.new()
	body.radius = 0.3
	body.height = BODY_HEIGHT
	_part(_figure, body, color, Vector3(0.0, BODY_HEIGHT / 2.0, 0.0))
	var skin: Color = HERO_SKIN if fighter.is_character() else GOBLIN_SKIN
	_part(_figure, _sphere(0.23), skin, Vector3(0.0, BODY_HEIGHT + 0.12, 0.0))
	# A nose, so you can see which way it faces (figures face -z).
	_part(_figure, _sphere(0.06), skin.darkened(0.15), Vector3(0.0, BODY_HEIGHT + 0.1, -0.24))
	_add_weapon(fighter)
	_turn_disc = _ring(0.0, 0.78, Color(1.0, 0.92, 0.35), 0.02)
	_target_ring = _ring(0.58, 0.72, Color.RED, 0.05)
	_selected_ring = _ring(0.8, 0.86, Color.WHITE, 0.05)
	_barrier = _part(self, _sphere(0.8), Color(0.4, 0.9, 1.0, 0.25), Vector3(0.0, 0.7, 0.0))
	_bonds = Node3D.new()
	add_child(_bonds)
	for height: float in [0.45, 0.8]:
		var band: TorusMesh = TorusMesh.new()
		band.inner_radius = 0.31
		band.outer_radius = 0.42
		_part(_bonds, band, Color(0.95, 0.75, 0.25), Vector3(0.0, height, 0.0))


func _add_weapon(fighter: BattleUnit) -> void:
	var hand: Vector3 = Vector3(0.4, 0.62, -0.12)
	var weapon: ItemState = fighter.weapon()
	var kind: String = weapon.weapon_type if weapon != null else ""
	if fighter.attack_kind() == HexReach.RANGED:
		var bow: TorusMesh = TorusMesh.new()
		bow.inner_radius = 0.4
		bow.outer_radius = 0.46
		var held: MeshInstance3D = _part(_figure, bow, WOOD, hand)
		held.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		held.scale = Vector3(1.0, 1.0, 0.45)
	elif kind.contains("Staff") or fighter.enemy_type() in ["Caster", "Healer", "Controller"] or (kind.is_empty() and fighter.is_character()):
		_part(_figure, _rod(0.04, 1.5), WOOD, hand + Vector3(0.0, 0.1, 0.0))
		var glow: MeshInstance3D = _part(_figure, _sphere(0.11), Color(0.6, 0.75, 1.0), hand + Vector3(0.0, 0.9, 0.0))
		(glow.material_override as StandardMaterial3D).emission_enabled = true
		(glow.material_override as StandardMaterial3D).emission = Color(0.4, 0.6, 1.0)
	elif kind.contains("Mace") or kind.contains("Hammer") or kind.contains("Maul") or kind.contains("Axe") or kind.contains("Club") or fighter.enemy_type() == "Brute":
		_part(_figure, _rod(0.045, 0.9), WOOD, hand + Vector3(0.0, 0.1, 0.0))
		_part(_figure, _box(Vector3(0.16, 0.24, 0.3)), STEEL.darkened(0.25), hand + Vector3(0.0, 0.55, 0.0))
	else:
		var length: float = 1.25 if weapon != null and weapon.slot == "twohand" else 0.85
		_part(_figure, _box(Vector3(0.05, length, 0.11)), STEEL, hand + Vector3(0.0, length * 0.45, 0.0))
		_part(_figure, _box(Vector3(0.08, 0.05, 0.28)), WOOD, hand)
	if fighter.shield() != null or fighter.enemy_type() == "Tank":
		_part(_figure, _box(Vector3(0.08, 0.62, 0.5)), STEEL.darkened(0.15), Vector3(-0.42, 0.65, -0.1))


func _sphere(radius: float) -> SphereMesh:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return mesh


func _box(size: Vector3) -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return mesh


func _rod(radius: float, length: float) -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	return mesh


func _part(parent: Node3D, mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.75
	if color.a < 1.0:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.material_override = paint
	part.position = at
	parent.add_child(part)
	return part


## A flat ring (or a disc, with no hole) lying on the tile, bright whatever the light.
func _ring(inner: float, outer: float, color: Color, at_height: float) -> MeshInstance3D:
	var mesh: Mesh
	if inner > 0.0:
		var torus: TorusMesh = TorusMesh.new()
		torus.inner_radius = inner
		torus.outer_radius = outer
		mesh = torus
	else:
		mesh = _rod(outer, 0.03)
	var ring: MeshInstance3D = _part(self, mesh, color, Vector3(0.0, at_height, 0.0))
	ring.scale = Vector3(1.0, 0.4 if inner > 0.0 else 1.0, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(ring.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.visible = false
	return ring


## Its marks: whose turn it is, a target ring (transparent for none), your selection, and the
## barrier and bonds of spells.
func mark(fighter: BattleUnit, acting: bool, ring: Color, selected: bool) -> void:
	_turn_disc.visible = acting
	_target_ring.visible = ring.a > 0.0
	if ring.a > 0.0:
		(_target_ring.material_override as StandardMaterial3D).albedo_color = ring
	_selected_ring.visible = selected
	_barrier.visible = fighter.barrier > 0.0
	_bonds.visible = fighter.is_bound()


func stand_at(point: Vector3) -> void:
	position = point
	goal = point


## Seconds until everything queued has been shown.
func busy_time() -> float:
	return maxf(0.0, (_busy_until - Time.get_ticks_msec()) / 1000.0)


func face(point: Vector3) -> void:
	var flat: Vector3 = Vector3(point.x - position.x, 0.0, point.z - position.z)
	if flat.length() > 0.01:
		rotation.y = atan2(-flat.x, -flat.z)


func walk(points: Array[Vector3]) -> void:
	for point: Vector3 in points:
		goal = point
		_add(STEP_TIME, func(tween: Tween) -> void:
			face(point)
			tween.tween_property(self, "position", point, STEP_TIME))


## Lunge at a neighbour, or lean back as a shot or spell leaves for someone further away.
func strike(point: Vector3, shot: bool) -> void:
	_add(STRIKE_TIME * 2.0, func(tween: Tween) -> void:
		face(point)
		tween.tween_property(_figure, "position", Vector3(0.0, 0.0, 0.18 if shot else -0.6), STRIKE_TIME).set_ease(Tween.EASE_OUT)
		tween.tween_property(_figure, "position", Vector3.ZERO, STRIKE_TIME))


## Shake when hurt, after waiting for the blow to arrive.
func flinch(wait: float) -> void:
	_add(wait + 0.16, func(tween: Tween) -> void:
		tween.tween_interval(wait)
		tween.tween_property(_figure, "position", Vector3(0.12, 0.0, 0.08), 0.05)
		tween.tween_property(_figure, "position", Vector3(-0.1, 0.0, 0.0), 0.05)
		tween.tween_property(_figure, "position", Vector3.ZERO, 0.06))


## Leave the board: fall over and sink away, or just go if it fled.
func leave(fell: bool) -> void:
	left_board = true
	for part: Node3D in [_turn_disc, _target_ring, _selected_ring, _barrier, _bonds]:
		part.visible = false
	if fell:
		_add(FALL_TIME * 2.0, func(tween: Tween) -> void:
			tween.tween_property(_figure, "rotation:x", PI / 2.0, FALL_TIME).set_ease(Tween.EASE_IN)
			tween.tween_property(_figure, "position:y", -1.0, FALL_TIME))
	_add(0.02, func(tween: Tween) -> void: tween.tween_callback(hide).set_delay(0.02))


## Queue a move. Outside the scene tree (in tests) nothing is animated: it just ends up there.
func _add(time: float, step: Callable) -> void:
	if not is_inside_tree():
		position = goal
		return
	_busy_until = maxi(_busy_until, Time.get_ticks_msec()) + int(time * 1000.0)
	_queue.append(step)
	if not _running:
		_play_queue()


func _play_queue() -> void:
	_running = true
	while not _queue.is_empty():
		var step: Callable = _queue.pop_front() as Callable
		var tween: Tween = create_tween()
		step.call(tween)
		await tween.finished
	_running = false
