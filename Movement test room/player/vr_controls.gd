class_name VrControls
extends XROrigin3D
## Plays the lemur from a headset and two controllers. Removes itself on a flat screen.
##
## B on the right hand and both grips are kept free for abilities.

const STICK_THRESHOLD := 0.6
## Quest 2 can hold this rate in simple rooms; faster rates leave less time per frame.
const PREFERRED_REFRESH_RATE := 90.0
## A long hitch must not throw the lemur across the room.
const LONGEST_FRAME := 1.0 / 30.0
## What the left hand's buttons do, as the same named actions the keyboard makes.
const LEFT_BUTTONS := {"ax_button": &"back_to_start", "by_button": &"bring_board"}

@export var body: LemurBody
## How far the palm sits in front of the middle of the controller's handle.
@export var palm_forward := 0.06
## Degrees turned for each flick of the right stick. 0 turns smoothly while it is held.
@export var turn_step := 45.0
## Degrees a second when turning smoothly.
@export var smooth_turn_speed := 120.0

var _stick_ready := {&"turn": true, &"station": true}

@onready var comfort_view: ComfortView = $Camera/ComfortView
@onready var _camera: XRCamera3D = $Camera
@onready var _controllers: Array[XRController3D] = [$LeftHand, $RightHand]


static func is_headset_on() -> bool:
	var xr := XRServer.find_interface("OpenXR")
	return xr != null and xr.is_initialized()


func _ready() -> void:
	if not is_headset_on():
		set_process(false)
		queue_free()
		return
	get_viewport().use_xr = true
	get_viewport().vrs_mode = Viewport.VRS_XR
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	# The lemur moves once per drawn frame here, so there is nothing to smooth in between.
	get_tree().physics_interpolation = false
	_camera.make_current()

	var xr: OpenXRInterface = XRServer.find_interface("OpenXR")
	xr.session_begun.connect(_match_refresh_rate.bind(xr))
	for controller in _controllers:
		controller.button_pressed.connect(_on_button_pressed.bind(controller))
	body.hand_landed.connect(_on_hand_landed)
	body.placed.connect(comfort_view.blink)


func _match_refresh_rate(xr: OpenXRInterface) -> void:
	if PREFERRED_REFRESH_RATE in xr.get_available_display_refresh_rates():
		xr.display_refresh_rate = PREFERRED_REFRESH_RATE
	if xr.display_refresh_rate > 0.0:
		Engine.physics_ticks_per_second = roundi(xr.display_refresh_rate)


## Runs every drawn frame rather than every physics tick. A planted hand has to stay
## exactly still in the headset, and the two rates drift against each other.
func _process(delta: float) -> void:
	delta = minf(delta, LONGEST_FRAME)
	body.head_pose = _camera.transform
	for i in 2:
		var controller := _controllers[i]
		body.hand_poses[i] = _palm(controller.transform, i)
		body.hands[i].active = controller.get_has_tracking_data()
	body.tick(delta)
	_turn(delta)
	var station := _flick(&"station", _controllers[LemurBody.LEFT])
	if station != 0:
		_send(&"next_station" if station > 0 else &"previous_station")


## Turns a controller's grip pose into an open palm: fingers along -Z, back of the hand up.
func _palm(grip: Transform3D, index: int) -> Transform3D:
	var side := -1.0 if index == LemurBody.LEFT else 1.0
	var open_hand := Basis(grip.basis.z * side, grip.basis.x * side, grip.basis.y)
	return Transform3D(open_hand, grip.origin - grip.basis.y * palm_forward)


func _turn(delta: float) -> void:
	var stick := _controllers[LemurBody.RIGHT]
	if turn_step <= 0.0:
		var push := stick.get_vector2("primary").x
		if absf(push) > 0.2:
			body.turn(-push * deg_to_rad(smooth_turn_speed) * delta)
		return
	var flick := _flick(&"turn", stick)
	if flick != 0:
		body.turn(-flick * deg_to_rad(turn_step))


## Returns -1 or 1 once each time the stick is pushed left or right.
func _flick(stick: StringName, controller: XRController3D) -> int:
	var x := controller.get_vector2("primary").x
	if absf(x) < 0.3:
		_stick_ready[stick] = true
	if not _stick_ready[stick] or absf(x) < STICK_THRESHOLD:
		return 0
	_stick_ready[stick] = false
	return signi(roundi(x))


func _on_button_pressed(button: String, controller: XRController3D) -> void:
	if controller == _controllers[LemurBody.LEFT] and LEFT_BUTTONS.has(button):
		_send(LEFT_BUTTONS[button])


## Turns a headset button into the same named action a key makes.
func _send(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)


func _on_hand_landed(hand_index: int, _at: Vector3, speed: float) -> void:
	var strength := clampf(speed / 6.0, 0.1, 0.8)
	_controllers[hand_index].trigger_haptic_pulse("haptic", 0.0, strength, 0.04, 0.0)
