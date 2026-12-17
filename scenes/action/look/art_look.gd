class_name ArtLook
extends RefCounted
## The 3D art style: cel shaded, faceted shapes with ink lines, coloured from
## [code]data/art/palette.json[/code]. Paint any mesh with [method paint]; [method ink_lines] and
## [method environment] do the rest of the picture.

const TABLE: String = "art/palette"
const TOON: Shader = preload("res://scenes/action/look/toon.gdshader")
const INK: Shader = preload("res://scenes/action/look/ink.gdshader")
const SKY: Shader = preload("res://scenes/action/look/painted_sky.gdshader")


static func color(name: String) -> Color:
	return Color(str(GameDataStore.shared().dict_value(TABLE, "COLORS")[name]))


## A cel shaded material. [param brush] is how strong the brush marks are (0-1) and
## [param brush_scale] how small.
static func paint(with: Color, brush: float = 0.5, brush_scale: float = 3.0) -> ShaderMaterial:
	var made: ShaderMaterial = ShaderMaterial.new()
	made.shader = TOON
	made.set_shader_parameter("paint", with)
	made.set_shader_parameter("shadow_tint", color("shadow"))
	made.set_shader_parameter("rim_color", color("rim"))
	made.set_shader_parameter("glow_color", color("warning"))
	made.set_shader_parameter("brush", brush)
	made.set_shader_parameter("brush_scale", brush_scale)
	return made


## The ink lines: one quad that always fills the screen.
static func ink_lines() -> MeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var lines: ShaderMaterial = ShaderMaterial.new()
	lines.shader = INK
	lines.set_shader_parameter("ink", color("ink"))
	lines.render_priority = 127
	var made: MeshInstance3D = MeshInstance3D.new()
	made.name = "InkLines"
	made.mesh = quad
	made.material_override = lines
	made.extra_cull_margin = 16384.0
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## Sky, haze and a touch of bloom.
static func environment() -> Environment:
	var paint_sky: ShaderMaterial = ShaderMaterial.new()
	paint_sky.shader = SKY
	for part: Array in [["top", "sky_top"], ["low", "sky_low"], ["cloud", "cloud"]]:
		paint_sky.set_shader_parameter(str(part[0]), color(str(part[1])))
	paint_sky.set_shader_parameter("cloud_shade", color("sky_low").lerp(color("rim"), 0.35))
	var air: Environment = Environment.new()
	air.sky = Sky.new()
	air.sky.sky_material = paint_sky
	air.background_mode = Environment.BG_SKY
	air.fog_enabled = true
	air.fog_light_color = color("sky_low").lerp(color("purple"), 0.3)
	air.fog_density = 0.007
	air.fog_sky_affect = 0.0
	air.glow_enabled = true
	air.glow_intensity = 0.35
	air.glow_hdr_threshold = 1.1
	return air


static func sun() -> DirectionalLight3D:
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42.0, -38.0, 0.0)
	light.light_color = color("sun")
	light.light_energy = 0.85
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 45.0
	return light


# ----- low-poly shapes -----


## A cylinder, cone or prism with few sides.
static func prism(top: float, bottom: float, height: float, sides: int = 6) -> CylinderMesh:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh


static func gem(radius: float, sides: int = 7) -> SphereMesh:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = sides
	mesh.rings = 3
	return mesh
