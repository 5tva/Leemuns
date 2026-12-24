extends CharacterBody3D
## A simple stand-in for the real player, only here to try the tail on its own. The real one, with
## proper hand movement, is in the "Movement test room" project.
##
## W A S D to run, Space to jump, mouse to look, V to see through his eyes.

signal ticked(delta: float)
signal placed

const RUN := 4.2
const JUMP := 5.0
const HEAD := 0.92  # eye height

var movement_enabled := true
var gravity := 9.8
var fall_limit := -6.0

@onready var lemur: Lemur = $Lemur
@onready var pivot: Node3D = $Pivot
@onready var arm: SpringArm3D = $Pivot/Arm
@onready var camera: Camera3D = $Pivot/Arm/Camera

var look := Vector2(0.0, -0.18)
var own_eyes := false
## Which way he faces. The model looks along its own z.
var facing := 0.0

var _start: Transform3D
var _steps := 0.0
var _hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hand_speeds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hands_ready := false
var _before := Vector3.ZERO


func _ready() -> void:
	_start = global_transform
	_before = global_position
	arm.add_excluded_object(get_rid())


func head_position() -> Vector3:
	return global_position + Vector3.UP * HEAD


func back_to_start() -> void:
	placed.emit()
	movement_enabled = true
	global_transform = _start
	velocity = Vector3.ZERO
	_before = global_position


func _physics_process(delta: float) -> void:
	_before = global_position
	ticked.emit(delta)
	if movement_enabled:
		velocity.y -= gravity * delta
		var keys := Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
		var way := (Basis(Vector3.UP, look.x) * Vector3(keys.x, 0.0, -keys.y)).limit_length(1.0)
		if is_on_floor():
			var level := Vector3(velocity.x, 0.0, velocity.z).lerp(way * RUN, 1.0 - exp(-12.0 * delta))
			velocity = Vector3(level.x, velocity.y, level.z)
			if Input.is_physical_key_pressed(KEY_SPACE):
				velocity.y = JUMP
		else:
			velocity += way * 3.0 * delta
		if way != Vector3.ZERO:
			facing = rotate_toward(facing, atan2(way.x, way.z), 9.0 * delta)
		move_and_slide()
	else:
		facing = rotate_toward(facing, look.x + PI, 5.0 * delta)
	if global_position.y < fall_limit:
		back_to_start()


func _process(delta: float) -> void:
	# Drawn between two physics steps, like the real player.
	var at := _before.lerp(global_position, Engine.get_physics_interpolation_fraction())
	pivot.global_position = at + Vector3.UP * HEAD
	pivot.global_rotation = Vector3(look.y, look.x, 0.0)
	arm.spring_length = 0.0 if own_eyes else 3.0
	camera.near = 0.04
	camera.fov = 85.0 if own_eyes else 60.0
	lemur.global_transform = Transform3D(Basis(Vector3.UP, facing).scaled(Vector3.ONE * 0.93), at)
	_pose(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look.x = wrapf(look.x - event.relative.x * 0.004, -PI, PI)
		look.y = clampf(look.y - event.relative.y * 0.004, -1.35, 1.35)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_V:
				own_eyes = not own_eyes
			KEY_R:
				back_to_start()


## Simple arms: walking on his hands, reaching ahead in the air, dangling while the tail holds him.
func _pose(delta: float) -> void:
	var speed := velocity * Basis(Vector3.UP, facing)  # as he sees it
	var ground := movement_enabled and is_on_floor()
	var level := Vector2(speed.x, speed.z).length()
	if ground:
		_steps += level * delta * 5.5
	lemur.turn("Hips", Vector3(clampf(speed.z * 0.03, -0.15, 0.15) if ground else 0.0, 0.0, 0.0))
	for i in 2:
		var side: String = ["Left", "Right"][i]
		var out := 1.0 if i == 0 else -1.0
		var home := lemur.rest(side + "Hand")
		var goal := home.origin
		if ground:
			var phase := _steps + (0.0 if i == 0 else PI)
			var stride := clampf(level / RUN, 0.0, 1.0)
			goal += Vector3(-0.05 * out, maxf(sin(phase), 0.0) * 0.16, cos(phase) * 0.24) * stride
		elif movement_enabled:
			goal = Vector3(0.30 * out, 0.34 - clampf(speed.y * 0.02, -0.12, 0.12), 0.34)
		else:
			goal = Vector3(0.30 * out, 0.10, 0.12)
		if not _hands_ready:
			_hands[i] = goal
		# The hands lag behind like loose weights.
		var loose := 160.0 if movement_enabled else 55.0
		var steps := maxi(1, ceili(minf(delta, 0.1) / 0.01))
		for s in steps:
			var h := minf(delta, 0.1) / steps
			var drag := Vector3.ZERO if movement_enabled else -speed * 5.0
			_hand_speeds[i] += ((goal - _hands[i]) * loose + drag - _hand_speeds[i] * (20.0 if movement_enabled else 7.0)) * h
			_hands[i] += _hand_speeds[i] * h
		var bent := 0.0 if ground else 0.6
		lemur.reach(side, Transform3D(Basis(Vector3.RIGHT, bent) * home.basis, _hands[i]))
	_hands_ready = true
