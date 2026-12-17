class_name BattleCamera
extends Camera3D
## The camera of the 3D battle. It circles a point on the board:
## - mouse wheel zooms, dragging with the right button turns and tilts, dragging with the middle
##   button slides the view
## - arrow keys slide, Q and E turn, R and F tilt, Home goes back to the start
##
## The right side of the screen is covered by the battle panel, so the point it looks at is shown
## in the middle of the free part on the left.

const START_DISTANCE: float = 34.0
const NEAREST: float = 7.0
const FARTHEST: float = 46.0
const START_TILT: float = 56.0
const LOWEST_TILT: float = 18.0
const HIGHEST_TILT: float = 88.0
const ZOOM_STEP: float = 1.12
const TURN_PER_PIXEL: float = 0.35
const KEY_TURN: float = 90.0  # degrees a second
const KEY_SLIDE: float = 0.7  # share of the distance a second
## Where the looked-at point appears: pixels left of and below the middle of a 1280x720 screen.
const FREE_VIEW_SHIFT: Vector2 = Vector2(245.0, 24.0)
const HALF_SCREEN_HEIGHT: float = 360.0

var pivot: Vector3 = Vector3.ZERO
var distance: float = START_DISTANCE
## Degrees around the board; 0 looks from your side towards row 1.
var turned: float = 0.0
## Degrees down from level.
var tilt: float = START_TILT
## How far the pivot may slide from the middle (half the board).
var reach: Vector2 = Vector2(11.0, 10.0)
## Off while a panel is open, so typing a spell doesn't move the camera.
var keys_enabled: bool = true
var _dragging: MouseButton = MOUSE_BUTTON_NONE


func _init() -> void:
	fov = 40.0
	_place()


func reset() -> void:
	pivot = Vector3.ZERO
	distance = START_DISTANCE
	turned = 0.0
	tilt = START_TILT
	_place()


func turn_by(degrees: float) -> void:
	turned = wrapf(turned + degrees, -180.0, 180.0)
	_place()


func tilt_by(degrees: float) -> void:
	tilt = clampf(tilt + degrees, LOWEST_TILT, HIGHEST_TILT)
	_place()


func zoom_by(factor: float) -> void:
	distance = clampf(distance * factor, NEAREST, FARTHEST)
	_place()


## Slide over the board: right and forward as seen on screen.
func slide(right: float, forward: float) -> void:
	var moved: Vector3 = pivot + Basis(Vector3.UP, deg_to_rad(turned)) * Vector3(right, 0.0, -forward)
	pivot = Vector3(clampf(moved.x, -reach.x, reach.x), 0.0, clampf(moved.z, -reach.y, reach.y))
	_place()


func _units_per_pixel() -> float:
	return distance * tan(deg_to_rad(fov) / 2.0) / HALF_SCREEN_HEIGHT


func _place() -> void:
	var looking: Basis = Basis(Vector3.UP, deg_to_rad(turned)) * Basis(Vector3.RIGHT, -deg_to_rad(tilt))
	var shift: Vector2 = FREE_VIEW_SHIFT * _units_per_pixel()
	transform = Transform3D(looking, pivot + looking * Vector3(shift.x, shift.y, distance))


## Use a mouse event if it's for the camera. Returns whether it was.
func handle(event: InputEvent) -> bool:
	if event is InputEventMouseMotion and _dragging != MOUSE_BUTTON_NONE:
		var drag: Vector2 = (event as InputEventMouseMotion).relative
		if _dragging == MOUSE_BUTTON_RIGHT:
			turn_by(-drag.x * TURN_PER_PIXEL)
			tilt_by(drag.y * TURN_PER_PIXEL)
		else:
			slide(-drag.x * _units_per_pixel(), drag.y * _units_per_pixel())
		return true
	if not (event is InputEventMouseButton):
		return false
	var button: InputEventMouseButton = event as InputEventMouseButton
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if button.pressed:
				zoom_by(1.0 / ZOOM_STEP if button.button_index == MOUSE_BUTTON_WHEEL_UP else ZOOM_STEP)
			return true
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			if button.pressed:
				_dragging = button.button_index
			elif _dragging == button.button_index:
				_dragging = MOUSE_BUTTON_NONE
			return true
	return false


## Letting go over the battle panel must end the drag too.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == _dragging:
		_dragging = MOUSE_BUTTON_NONE


func _process(delta: float) -> void:
	if not keys_enabled:
		return
	if Input.is_key_pressed(KEY_HOME):
		reset()
	var turn: float = _axis(KEY_Q, KEY_E)
	if turn != 0.0:
		turn_by(turn * KEY_TURN * delta)
	var lean: float = _axis(KEY_F, KEY_R)
	if lean != 0.0:
		tilt_by(lean * KEY_TURN * 0.6 * delta)
	var sideways: float = _axis(KEY_LEFT, KEY_RIGHT)
	var ahead: float = _axis(KEY_DOWN, KEY_UP)
	if sideways != 0.0 or ahead != 0.0:
		slide(sideways * distance * KEY_SLIDE * delta, ahead * distance * KEY_SLIDE * delta)


func _axis(minus: Key, plus: Key) -> float:
	return float(Input.is_key_pressed(plus)) - float(Input.is_key_pressed(minus))
