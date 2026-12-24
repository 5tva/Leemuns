extends Node3D
## Lets you look around the lemur. Drag to turn, scroll or pinch to zoom.

const MIDDLE := Vector3(0.05, 0.62, -0.19)

var turn := 30.0
var tilt := 9.0
var distance := 3.65

@onready var camera: Camera3D = $Camera
@onready var lights: Node3D = $Lights


func _ready() -> void:
	_place_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn -= event.relative.x * 0.4
		tilt = clampf(tilt + event.relative.y * 0.3, 2.0, 85.0)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		distance *= 0.95
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		distance *= 1.05
	elif event is InputEventPanGesture:
		distance *= 1.0 + event.delta.y * 0.03
	elif event is InputEventMagnifyGesture:
		distance /= event.factor
	else:
		return
	distance = clampf(distance, 1.2, 7.0)
	_place_camera()


func _process(delta: float) -> void:
	var direction := Input.get_axis("ui_left", "ui_right")
	if direction != 0.0:
		turn += direction * 90.0 * delta
		_place_camera()


func _place_camera() -> void:
	var a := deg_to_rad(turn)
	var e := deg_to_rad(tilt)
	camera.position = MIDDLE + distance * Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e))
	camera.look_at(MIDDLE)
	# The lights follow the camera, the same way they did in the approved pictures.
	lights.rotation.y = a
