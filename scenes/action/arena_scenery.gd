class_name ArenaScenery
extends Node3D
## The combat arena's surroundings in the game's art style ([ArtLook]): the floor, the ring of
## broken wall, pillars, stone blocks, red trees, and a violet castle with beams of light far off.
## Only the wall, pillars, blocks and tree trunks are solid.

var radius: float
var _rng: GameRng = GameRng.from_seed(5)
var _smoothing_before: Viewport.ScreenSpaceAA = Viewport.SCREEN_SPACE_AA_DISABLED


static func create(radius_: float, pillars: Array[Vector3], blocks: Array[Vector3], trees: Array[Vector3]) -> ArenaScenery:
	var made: ArenaScenery = ArenaScenery.new()
	made.name = "Scenery"
	made.radius = radius_
	made._build_air()
	made._build_floor()
	made._build_wall()
	for at: Vector3 in pillars:
		made._build_pillar(at)
	for at: Vector3 in blocks:
		made._build_block(at)
	for at: Vector3 in trees:
		made._build_tree(at, 1.0, true)
	made._build_distance()
	return made


## Smooth the ink lines while the arena is open, and put the window back after.
func _enter_tree() -> void:
	_smoothing_before = get_viewport().screen_space_aa
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _exit_tree() -> void:
	get_viewport().screen_space_aa = _smoothing_before


func _build_air() -> void:
	add_child(ArtLook.sun())
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = ArtLook.environment()
	add_child(world)
	add_child(ArtLook.ink_lines())


func _build_floor() -> void:
	var ground: Color = ArtLook.color("ground")
	_mesh(ArtLook.prism(radius + 1.0, radius + 1.0, 0.2, 48), ground, Vector3(0.0, -0.1, 0.0), Vector3.ZERO, 0.4, 0.45)
	# Rings, so you can judge distance and speed, and worn flagstones.
	for ring: int in range(1, 5):
		var line: TorusMesh = TorusMesh.new()
		line.inner_radius = ring * 3.0 - 0.05
		line.outer_radius = ring * 3.0 + 0.05
		line.rings = 48
		line.ring_segments = 4
		_mesh(line, ArtLook.color("ground_line"), Vector3(0.0, -0.035, 0.0))
	for i: int in 46:
		var away: float = _rng.roll_float(1.5, radius - 1.2)
		var angle: float = _rng.roll_float(0.0, TAU)
		var slab: PlaneMesh = PlaneMesh.new()
		slab.size = Vector2(_rng.roll_float(0.7, 1.7), _rng.roll_float(0.6, 1.2))
		_mesh(slab, ground.lerp(ArtLook.color("dusty_rose"), _rng.roll_float(0.1, 0.5)),
			Vector3(sin(angle) * away, 0.004 + i * 0.0002, cos(angle) * away), Vector3(0.0, _rng.roll_float(0.0, TAU), 0.0), 0.6, 1.5)
	for i: int in 70:
		var angle: float = _rng.roll_float(0.0, TAU)
		var away: float = radius - _rng.roll_float(0.1, 1.1)
		var tall: float = _rng.roll_float(0.25, 0.6)
		_mesh(ArtLook.prism(0.0, 0.06, tall, 3), ArtLook.color("grass"), Vector3(sin(angle) * away, tall * 0.45, cos(angle) * away),
			Vector3(_rng.roll_float(-0.35, 0.35), angle, _rng.roll_float(-0.35, 0.35)))


func _build_wall() -> void:
	var stone: Color = ArtLook.color("stone")
	for i: int in 28:
		var angle: float = TAU * i / 28.0
		var height: float = 1.9 + 0.75 * ((i * 5) % 4) / 2.0
		var size: Vector3 = Vector3(3.3, height, 1.0)
		var at: Vector3 = Vector3(sin(angle), 0.0, cos(angle)) * (radius + 0.6) + Vector3.UP * height / 2.0
		_mesh(_box(size), stone.lerp(ArtLook.color("dusty_rose"), 0.12 * (i % 3)), at, Vector3(0.0, angle, 0.0), 0.8, 1.3)
		_mesh(_box(Vector3(3.5, 0.28, 1.25)), stone.lightened(0.18), at + Vector3.UP * height / 2.0, Vector3(0.0, angle, 0.02 * ((i % 3) - 1)), 0.6, 1.5)
		_solid(_box_shape(size), at, angle)
		if i % 7 == 3:
			_build_banner(angle)


func _build_banner(angle: float) -> void:
	var inward: Vector3 = Vector3(sin(angle), 0.0, cos(angle)) * (radius + 0.02)
	_mesh(_box(Vector3(0.14, 5.4, 0.14)), ArtLook.color("leather"), inward + Vector3.UP * 2.7)
	_mesh(_box(Vector3(1.3, 2.3, 0.04)), ArtLook.color("red"), inward * 0.985 + Vector3.UP * 4.1, Vector3(0.0, angle, 0.0), 0.5, 2.0)
	for side: float in [-1.0, 1.0]:
		var torn: MeshInstance3D = _mesh(ArtLook.prism(0.46, 0.0, 0.7, 4), ArtLook.color("red"),
			inward * 0.985 + Vector3.UP * 2.65 + Vector3(cos(angle), 0.0, -sin(angle)) * 0.33 * side, Vector3(0.0, angle, 0.0))
		torn.scale.z = 0.06
	_mesh(ArtLook.prism(0.0, 0.3, 0.05, 4), ArtLook.color("cream"), inward * 0.975 + Vector3.UP * 4.3, Vector3(PI / 2.0, angle, 0.0))


func _build_pillar(at: Vector3) -> void:
	var stone: Color = ArtLook.color("stone")
	_mesh(ArtLook.prism(0.85, 0.95, 0.45, 8), stone.darkened(0.1), at + Vector3.UP * 0.22, Vector3.ZERO, 0.7, 1.6)
	_mesh(ArtLook.prism(0.54, 0.64, 3.2, 8), stone.lightened(0.1), at + Vector3.UP * 2.0, Vector3.ZERO, 0.8, 1.6)
	_mesh(ArtLook.prism(0.8, 0.6, 0.4, 8), stone, at + Vector3.UP * 3.7, Vector3.ZERO, 0.7, 1.6)
	_mesh(_box(Vector3(0.9, 0.5, 0.7)), stone.darkened(0.06), at + Vector3(0.1, 4.05, 0.0), Vector3(0.12, 0.5, 0.2), 0.7, 1.6)
	var column: CylinderShape3D = CylinderShape3D.new()
	column.radius = 0.8
	column.height = 4.0
	_solid(column, at + Vector3.UP * 2.0)


func _build_block(at: Vector3) -> void:
	var turn: float = _rng.roll_float(0.0, TAU)
	var stone: Color = ArtLook.color("stone").lerp(ArtLook.color("cream"), 0.25)
	_mesh(_box(Vector3(1.5, 0.8, 1.1)), stone, at + Vector3.UP * 0.4, Vector3(0.0, turn, 0.0), 0.8, 1.6)
	_mesh(_box(Vector3(0.9, 0.6, 0.8)), stone.darkened(0.08), at + Vector3(0.1, 1.08, 0.0), Vector3(0.0, turn + 0.5, 0.06), 0.8, 1.6)
	_solid(_box_shape(Vector3(1.5, 1.5, 1.1)), at + Vector3.UP * 0.75, turn)


func _build_tree(at: Vector3, size: float, solid: bool) -> void:
	var bark: Color = ArtLook.color("plum").darkened(0.25)
	_mesh(ArtLook.prism(0.16 * size, 0.34 * size, 2.6 * size, 5), bark, at + Vector3.UP * 1.3 * size, Vector3(0.0, 0.4, 0.08))
	for branch: Array in [[-0.6, 2.9, 0.9], [0.65, 2.75, -0.95], [0.05, 3.2, 0.1]]:
		_mesh(ArtLook.prism(0.06 * size, 0.13 * size, 1.4 * size, 4), bark, at + Vector3(branch[0] as float, branch[1] as float, 0.0) * size, Vector3(0.2, 0.0, branch[2] as float))
	# Flat heaps of leaves, red on top and magenta below.
	for leaf: Array in [[0.0, 4.1, 0.0, 1.35], [-1.15, 3.55, 0.25, 1.0], [1.2, 3.4, -0.1, 1.05], [0.2, 3.5, 1.05, 0.85], [-0.2, 3.6, -1.05, 0.9]]:
		var heap: MeshInstance3D = _mesh(ArtLook.gem(leaf[3] as float, 8), ArtLook.color("red").lerp(ArtLook.color("magenta"), _rng.roll_float(0.0, 0.5)),
			at + Vector3(leaf[0] as float, leaf[1] as float, leaf[2] as float) * size, Vector3(0.0, _rng.roll_float(0.0, TAU), 0.0), 1.0, 2.6)
		heap.scale = Vector3(1.0, 0.55, 1.0) * size
	if solid:
		var trunk: CylinderShape3D = CylinderShape3D.new()
		trunk.radius = 0.4
		trunk.height = 4.0
		_solid(trunk, at + Vector3.UP * 2.0)


## What stands beyond the wall: trees, cliffs, a castle and its beams.
func _build_distance() -> void:
	for i: int in 11:
		var angle: float = TAU * i / 11.0 + 0.2
		_build_tree(Vector3(sin(angle), 0.0, cos(angle)) * (radius + _rng.roll_float(4.0, 8.0)), _rng.roll_float(0.9, 1.5), false)
	_mesh(ArtLook.prism(90.0, 90.0, 0.2, 24), ArtLook.color("grass").lerp(ArtLook.color("ground"), 0.4), Vector3(0.0, -0.6, 0.0), Vector3.ZERO, 0.8, 0.15)
	var violet: Color = ArtLook.color("slate_blue").lerp(ArtLook.color("purple"), 0.35).lightened(0.12)
	var heart: Vector3 = Vector3(-6.0, 0.0, -72.0)
	_mesh(_box(Vector3(60.0, 13.0, 16.0)), violet.darkened(0.1), heart + Vector3.UP * 6.0, Vector3.ZERO, 0.8, 0.2)
	for i: int in 17:
		var across: float = lerpf(-30.0, 30.0, i / 16.0)
		var tall: float = 27.0 - absf(across) * 0.42 + 7.0 * ((i * 5) % 3)
		var wide: float = _rng.roll_float(2.4, 4.6)
		var foot: Vector3 = heart + Vector3(across, 0.0, _rng.roll_float(-5.0, 7.0))
		_mesh(_box(Vector3(wide, tall, wide)), violet.lerp(ArtLook.color("plum"), 0.12 * (i % 3)), foot + Vector3.UP * tall / 2.0, Vector3(0.0, 0.3 * (i % 4), 0.0), 0.8, 0.35)
		if i % 2 == 0:
			_mesh(ArtLook.prism(0.0, wide * 0.85, wide * 1.7, 5), ArtLook.color("plum"), foot + Vector3.UP * (tall + wide * 0.85))
	for hill: Array in [[-58.0, -42.0, 15.0], [52.0, -46.0, 18.0], [66.0, 18.0, 13.0], [-64.0, 24.0, 17.0], [20.0, 66.0, 14.0], [-24.0, 62.0, 19.0]]:
		_mesh(ArtLook.prism(hill[2] as float * 0.75, hill[2] as float, hill[2] as float * 0.9, 7), violet.lerp(ArtLook.color("dusty_rose"), 0.25),
			Vector3(hill[0] as float, hill[2] as float * 0.4, hill[1] as float), Vector3(0.0, hill[0] as float, 0.0), 0.8, 0.2)
	_build_beam(heart + Vector3(4.0, 0.0, 0.0), 1.1)
	_build_beam(heart + Vector3(-17.0, 0.0, 4.0), 0.45)


func _build_beam(at: Vector3, width: float) -> void:
	for layer: Array in [[1.0, 0.45], [0.45, 0.8]]:
		var light: StandardMaterial3D = StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		light.disable_fog = true
		light.albedo_color = Color(ArtLook.color("beam"), layer[1] as float)
		var beam: MeshInstance3D = _mesh(ArtLook.prism(width * (layer[0] as float), width * (layer[0] as float), 160.0, 10), Color.WHITE, at + Vector3.UP * 85.0)
		beam.material_override = light
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _box(size: Vector3) -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return mesh


func _box_shape(size: Vector3) -> BoxShape3D:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	return shape


func _mesh(mesh: Mesh, color: Color, at: Vector3, turned: Vector3 = Vector3.ZERO, brush: float = 0.5, brush_scale: float = 3.0) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = ArtLook.paint(color, brush, brush_scale)
	part.position = at
	part.rotation = turned
	add_child(part)
	return part


func _solid(form: Shape3D, at: Vector3, turned: float = 0.0) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = form
	body.add_child(shape)
	body.position = at
	body.rotation.y = turned
	add_child(body)
