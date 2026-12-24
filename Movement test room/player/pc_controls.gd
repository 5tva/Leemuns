class_name PcControls
extends Node3D
## Plays the lemur from a keyboard and mouse. Removes itself when a headset is on.
##
## The keys don't move the body. They steer a pair of pretend arms (see PretendHands), and
## those push off the world exactly as a headset player's hands do.

## The player clicked a button in the world, or wants to see the tuning panel, and so on, are
## all input actions, so other nodes can listen for them. Only the arms and eyes live here.

const EYE_HEIGHT := LemurBody.BODY_LENGTH
## Where the camera sits behind him: this far back, and this much higher.
const BEHIND := 2.7
const ABOVE := 0.45
## How fast the arrow keys turn the view, in radians a second.
const KEY_TURN := 2.4
const SLOW_MOTION := 0.25

@export var body: LemurBody
@export var look: LemurLook
@export var mouse_sensitivity := 0.0022

## Set by whatever needs the mouse pointer, such as the tuning panel.
var pointer_free := false:
	set(value):
		pointer_free = value
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED
var arms: PretendHands

var _yaw := 0.0
var _pitch := 0.0
var _from_behind := false
var _behind := BEHIND

@onready var _eyes: Camera3D = $Eyes
@onready var _chase: Camera3D = $Chase


func _ready() -> void:
	if VrControls.is_headset_on():
		set_physics_process(false)
		set_process(false)
		queue_free()
		return
	arms = PretendHands.new(body)
	body.placed.connect(arms.reset)
	_chase.top_level = true
	_see_from_behind(false)
	pointer_free = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not pointer_free or event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_yaw -= event.screen_relative.x * mouse_sensitivity
			_pitch = clampf(_pitch - event.screen_relative.y * mouse_sensitivity, -1.5, 1.5)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and not pointer_free and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# The click that brings the game back must not also push off.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("push_off"):
		if event is InputEventMouseButton and pointer_free:
			return
		if not (event is InputEventMouseButton and _press_button_ahead()):
			arms.shove()
	elif event.is_action_pressed("change_view"):
		_see_from_behind(not _from_behind)
	elif event.is_action_pressed("slow_motion"):
		Engine.time_scale = SLOW_MOTION if is_equal_approx(Engine.time_scale, 1.0) else 1.0


## Points the player's view. Angles are in radians, away from the way the body faces.
func face(yaw: float, pitch: float) -> void:
	_yaw = yaw
	_pitch = pitch
	body.head_pose = _head()


func _head() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0)), Vector3.UP * EYE_HEIGHT)


func _process(delta: float) -> void:
	delta /= Engine.time_scale
	var turn := Input.get_vector("look_left", "look_right", "look_down", "look_up")
	_yaw -= turn.x * KEY_TURN * delta
	_pitch = clampf(_pitch + turn.y * KEY_TURN * 0.7 * delta, -1.5, 1.5)
	_eyes.transform = _head()
	if _from_behind:
		_follow(delta)


func _physics_process(delta: float) -> void:
	body.head_pose = _head()
	var facing := body.global_basis * Basis(Vector3.UP, _yaw)
	var keys := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	arms.want = facing * Vector3(keys.x, 0, keys.y)
	arms.look = body.global_basis * body.head_pose.basis * Vector3.FORWARD
	arms.all_out = Input.is_action_pressed("all_out")
	arms.lifted = Input.is_action_pressed("hands_up")
	arms.leaping = Input.is_action_pressed("push_off") and not (pointer_free and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	arms.step(delta)
	body.tick(delta)


func _see_from_behind(on: bool) -> void:
	_from_behind = on
	look.first_person = not on
	(_chase if on else _eyes).make_current()
	_behind = 0.3


## Keeps the camera behind him, closer when something is in between.
func _follow(delta: float) -> void:
	var head := look.head_now()
	var turned := head.basis.orthonormalized()
	var up := Vector3.UP * ABOVE
	var back := turned.z * BEHIND
	var query := PhysicsRayQueryParameters3D.create(head.origin, head.origin + up + back * 1.1, LemurBody.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var room := BEHIND
	if hit:
		room = clampf(BEHIND * head.origin.distance_to(hit.position) / (up + back * 1.1).length() - 0.15, 0.3, BEHIND)
	# Move in at once, so nothing is ever in the way, and back out gently.
	_behind = room if room < _behind else lerpf(_behind, room, 1.0 - exp(-4.0 * delta))
	_chase.global_transform = Transform3D(turned, head.origin + (up + back) * _behind / BEHIND)


## Clicking a board's button in the world presses it, like slapping it in the headset.
func _press_button_ahead() -> bool:
	var camera := get_viewport().get_camera_3d()
	var from := camera.global_position
	var ahead := -camera.global_basis.z * (SlapButton.CLICK_RANGE + (BEHIND if _from_behind else 0.0))
	var query := PhysicsRayQueryParameters3D.create(from, from + ahead, LemurBody.WORLD | SlapButton.LAYER)
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.collider is SlapButton:
		return false
	hit.collider.press()
	return true
