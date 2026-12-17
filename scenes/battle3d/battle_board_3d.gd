class_name BattleBoard3D
extends Node3D
## The 3D board of a party battle: hex tiles with rocks on rough ground and pillars on blocked
## ground, the figures, the light and the ground around it. It only shows a [PartyBattle]; the
## battle screen tells it what to highlight. Everything is made of simple shapes for now.

const GROUND_COLOR: Color = Color(0.19, 0.24, 0.17)
const SKY_COLOR: Color = Color(0.17, 0.21, 0.28)
const ROCK_COLOR: Color = Color(0.45, 0.4, 0.34)
const PILLAR_COLOR: Color = Color(0.3, 0.31, 0.35)
## A tile's top is drawn this much smaller than the tile, with a sloping edge.
const BEVEL: float = 0.07
const SHOT_TIME: float = 0.2

var battle: PartyBattle
var _tiles: Dictionary = {}  # cell -> the tile's StandardMaterial3D
var _figures: Dictionary = {}  # fighter key -> BattleFigure
var _pieces: Node3D
var _cursor: MeshInstance3D


func _init() -> void:
	name = "Board"
	_add_light()
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(160.0, 160.0)
	ground.mesh = plane
	ground.material_override = _paint(GROUND_COLOR)
	add_child(ground)
	_cursor = MeshInstance3D.new()
	_cursor.mesh = _outline_mesh()
	var white: StandardMaterial3D = _paint(Color(1.0, 1.0, 1.0))
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor.material_override = white
	_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor.visible = false
	add_child(_cursor)


func _add_light() -> void:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var world: WorldEnvironment = WorldEnvironment.new()
	var air: Environment = Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = SKY_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.72, 0.8, 0.95)
	air.ambient_light_energy = 0.55
	air.ssao_enabled = true
	world.environment = air
	add_child(world)


# ----- building a battle -----


## Lay out a new battle's tiles and figures.
func show_battle(shown: PartyBattle, colors: Dictionary) -> void:
	battle = shown
	if _pieces != null:
		_pieces.queue_free()
	_tiles.clear()
	_figures.clear()
	_pieces = Node3D.new()
	add_child(_pieces)
	var meshes: Dictionary = {}
	for cell: Vector2i in battle.map.grid.all_cells():
		var terrain: String = battle.map.terrain_at(cell)
		var height: float = HexWorld.height_of(battle.map, cell)
		if not meshes.has(terrain):
			meshes[terrain] = _tile_mesh(height)
		var tile: MeshInstance3D = MeshInstance3D.new()
		tile.mesh = meshes[terrain] as Mesh
		tile.position = HexWorld.ground_point(battle.map.grid, cell)
		_tiles[cell] = _paint(Color.GRAY)
		tile.material_override = _tiles[cell] as Material
		_pieces.add_child(tile)
		_add_label(cell)
		if terrain == "rough":
			_add_rocks(cell)
	for fighter: BattleUnit in battle.units:
		var figure: BattleFigure = BattleFigure.create(fighter, colors[fighter.side] as Color)
		_pieces.add_child(figure)
		_figures[fighter.key] = figure
		if battle.map.has_occupant(fighter.key):
			figure.stand_at(HexWorld.top_point(battle.map, battle.cell_of(fighter)))
			figure.rotation.y = 0.0 if fighter.side == PartyBattle.SIDE_PARTY else PI
		else:
			figure.leave(false)


func _paint(color: Color) -> StandardMaterial3D:
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.9
	return paint


static func _corner(index: int, radius: float, height: float) -> Vector3:
	var angle: float = deg_to_rad(60.0 * index - 30.0)
	return Vector3(cos(angle) * radius, height, sin(angle) * radius)


## A flat-shaded hex tile with a bevelled top edge.
func _tile_mesh(height: float) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var rings: Array[Vector2] = [Vector2(HexWorld.TILE_SIZE - 0.02, 0.0), Vector2(HexWorld.TILE_SIZE - 0.02, height - BEVEL), Vector2(HexWorld.TILE_SIZE - BEVEL, height)]
	for i: int in 6:
		for level: int in 2:
			var a: Vector3 = _corner(i, rings[level].x, rings[level].y)
			var b: Vector3 = _corner(i + 1, rings[level].x, rings[level].y)
			var c: Vector3 = _corner(i + 1, rings[level + 1].x, rings[level + 1].y)
			var d: Vector3 = _corner(i, rings[level + 1].x, rings[level + 1].y)
			for point: Vector3 in [a, b, c, a, c, d]:
				tool.add_vertex(point)
		for point: Vector3 in [Vector3(0.0, height, 0.0), _corner(i, rings[2].x, height), _corner(i + 1, rings[2].x, height)]:
			tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()


## The white hex outline that follows the mouse.
func _outline_mesh() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 6:
		var a: Vector3 = _corner(i, 0.97, 0.0)
		var b: Vector3 = _corner(i + 1, 0.97, 0.0)
		var c: Vector3 = _corner(i + 1, 0.88, 0.0)
		var d: Vector3 = _corner(i, 0.88, 0.0)
		for point: Vector3 in [a, b, c, a, c, d]:
			tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()


func _add_label(cell: Vector2i) -> void:
	var label: Label3D = Label3D.new()
	label.text = battle.map.grid.label_of(cell)
	label.font_size = 48
	label.pixel_size = 0.006
	label.outline_size = 0
	label.modulate = Color(1.0, 1.0, 1.0, 0.45)
	label.rotation_degrees.x = -90.0
	label.position = HexWorld.top_point(battle.map, cell) + Vector3(0.0, 0.015, 0.68)
	_pieces.add_child(label)


## A few stones, placed the same way every time for the same tile.
func _add_rocks(cell: Vector2i) -> void:
	for i: int in 4:
		var stone: MeshInstance3D = MeshInstance3D.new()
		var mesh: SphereMesh = SphereMesh.new()
		mesh.radial_segments = 6
		mesh.rings = 3
		var size: float = 0.1 + 0.035 * ((cell.x + i * 3 + cell.y) % 4)
		mesh.radius = size
		mesh.height = size * 1.4
		stone.mesh = mesh
		stone.material_override = _paint(ROCK_COLOR.darkened(0.08 * (i % 3)))
		var angle: float = TAU * i / 4.0 + cell.x * 0.7 + cell.y
		stone.position = HexWorld.top_point(battle.map, cell) + Vector3(cos(angle), 0.03, sin(angle)) * Vector3(0.62, 1.0, 0.62)
		_pieces.add_child(stone)


# ----- keeping it up to date -----


## Show the battle as it is now. [param tile_colors] and [param ringed] come from the screen;
## [param ring_color] gives a fighter's ring.
func refresh(tile_colors: Dictionary, ringed: Array[BattleUnit], ring_color: Callable, selected_key: String) -> void:
	for cell: Vector2i in tile_colors:
		var paint: StandardMaterial3D = _tiles[cell] as StandardMaterial3D
		var blocked: bool = not battle.map.is_passable(cell)
		paint.albedo_color = PILLAR_COLOR if blocked else tile_colors[cell] as Color
	for fighter: BattleUnit in battle.units:
		var figure: BattleFigure = figure_of(fighter)
		if figure.left_board:
			continue
		if not battle.map.has_occupant(fighter.key):
			figure.leave(not fighter.fled)
			continue
		var point: Vector3 = HexWorld.top_point(battle.map, battle.cell_of(fighter))
		if not figure.goal.is_equal_approx(point):
			figure.walk([point] as Array[Vector3])  # pushed or pulled: no path to follow
		figure.mark(fighter, fighter == battle.current() and not battle.is_over(),
			ring_color.call(fighter) as Color if ringed.has(fighter) else Color.TRANSPARENT,
			fighter.key == selected_key and fighter.side == PartyBattle.SIDE_PARTY)


func figure_of(fighter: BattleUnit) -> BattleFigure:
	return _figures[fighter.key] as BattleFigure


func figures() -> Dictionary:
	return _figures


## Put the white outline on a tile, or hide it for [constant HexGrid.NO_CELL].
func point_at(cell: Vector2i) -> void:
	_cursor.visible = cell != HexGrid.NO_CELL
	if _cursor.visible:
		_cursor.position = HexWorld.top_point(battle.map, cell) + Vector3.UP * 0.02


## Act out something that just happened: a walk along its path, or a blow, shot or spell.
func play(event: Dictionary) -> void:
	var actor: BattleUnit = battle.fighter(str(event["actor"]))
	if actor == null or not _figures.has(actor.key) or figure_of(actor).left_board:
		return
	if str(event["action"]) == "move":
		var points: Array[Vector3] = []
		for label: String in (event["details"] as Dictionary).get("path", PackedStringArray()):
			var point: Vector3 = HexWorld.top_point(battle.map, battle.map.grid.cell_of(label))
			if not points.is_empty() or not point.is_equal_approx(figure_of(actor).goal):
				points.append(point)
		figure_of(actor).walk(points)
		return
	var target: BattleUnit = battle.fighter(str(event["target"]))
	if target == null or target.side == actor.side or figure_of(target).left_board:
		return
	var from: Vector3 = figure_of(actor).goal
	var to: Vector3 = figure_of(target).goal
	var shot: bool = from.distance_to(to) > 2.2
	if shot and is_inside_tree():
		_shoot(from, to, figure_of(actor).busy_time(), actor.attack_kind() == HexReach.RANGED)
	figure_of(actor).strike(to, shot)


func _shoot(from: Vector3, to: Vector3, wait: float, arrow: bool) -> void:
	var bolt: MeshInstance3D = MeshInstance3D.new()
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = 0.07 if arrow else 0.16
	mesh.height = mesh.radius * 2.0
	bolt.mesh = mesh
	var paint: StandardMaterial3D = _paint(Color(0.95, 0.9, 0.75) if arrow else Color(0.7, 0.6, 1.0))
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt.material_override = paint
	bolt.position = from + Vector3.UP * 0.9
	bolt.visible = false
	_pieces.add_child(bolt)
	var tween: Tween = bolt.create_tween()
	tween.tween_callback(bolt.show).set_delay(wait)
	tween.tween_property(bolt, "position", to + Vector3.UP * 0.8, SHOT_TIME)
	tween.tween_callback(bolt.queue_free)
