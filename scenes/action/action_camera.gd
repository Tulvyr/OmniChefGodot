class_name ActionCamera
extends SpringArm3D
## The camera behind your hero: the mouse turns it, it comes closer instead of going through
## walls, and while you're locked on it keeps the target in view by itself.

const DISTANCE: float = 4.6
const HEIGHT: float = 2.0
## Over the right shoulder, so your hero doesn't hide what you're fighting.
const SHOULDER: float = 0.65
const MOUSE_DEGREES: float = 0.14
const LOWEST: float = -60.0
const HIGHEST: float = 25.0
const START_TILT: float = -14.0
const LOCKED_TILT: float = -17.0

var view: Camera3D
## Degrees around the hero (0 looks towards -z) and up or down.
var turned: float = 0.0
var tilt: float = START_TILT
var _shake: float = 0.0


func _init() -> void:
	spring_length = DISTANCE
	collision_mask = ActionBody.WORLD_LAYER
	margin = 0.2
	view = Camera3D.new()
	view.fov = 65.0
	add_child(view)


func reset(hero: Vector3) -> void:
	turned = 0.0
	tilt = START_TILT
	position = hero + Vector3.UP * HEIGHT


func turn(pixels: Vector2) -> void:
	turned = wrapf(turned - pixels.x * MOUSE_DEGREES, -180.0, 180.0)
	tilt = clampf(tilt - pixels.y * MOUSE_DEGREES, LOWEST, HIGHEST)


func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


## Follow the hero, and turn to a locked target ([param target] null for none).
func follow(delta: float, hero: Vector3, target: Node3D) -> void:
	position = position.lerp(hero + Vector3.UP * HEIGHT, 1.0 - exp(-12.0 * delta))
	if target != null:
		var away: Vector3 = target.global_position - hero
		if Vector2(away.x, away.z).length() > 0.3:
			turned = rad_to_deg(lerp_angle(deg_to_rad(turned), atan2(-away.x, -away.z), 1.0 - exp(-7.0 * delta)))
		tilt = lerpf(tilt, LOCKED_TILT, 1.0 - exp(-4.0 * delta))
	rotation_degrees = Vector3(tilt, turned, 0.0)
	_shake = move_toward(_shake, 0.0, delta * 1.2)
	view.h_offset = SHOULDER + randf_range(-_shake, _shake) * 0.5
	view.v_offset = randf_range(-_shake, _shake) * 0.5


## A walking direction as seen on screen (x right, y ahead), turned into the world.
func flat_direction(input: Vector2) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(turned)) * Vector3(input.x, 0.0, -input.y)
