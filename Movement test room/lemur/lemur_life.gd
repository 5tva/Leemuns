class_name LemurLife
extends Node
## Little things that make the lemur look alive. They sit on top of whatever pose he is in:
## blinking, eyes glancing around with the head following a little, ear twitches, breathing,
## fingers that never freeze and a swaying tail with a lazy flick at the tip.
## His ears, tongue and tail also react to how he really moves, so they stay calm when he does.
## Ears fold and the tail leans aside when an arm comes close, so they don't run into each other.

## 0 turns every effect off, 1 is normal.
@export_range(0.0, 1.5) var amount := 1.0
## Turn off while an ability (stink tail, tail spring, tail grab) is driving the tail.
@export var move_tail := true
## Turn off if his head must point exactly where the player looks.
@export var move_head := true

const LID_CLOSED := 1.83
const TAIL_BONES := 9

var _lemur: Lemur
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _last_head := Vector3.ZERO
var _last_hips := Vector3.ZERO
var _last_facing := Basis.IDENTITY
var _started := false
var _head_speed := Vector3.ZERO
var _hips_speed := Vector3.ZERO
var _turn_speed := 0.0

var _next_blink := 1.6
var _blink := -1.0
var _next_glance := 1.0
var _glance := Vector2.ZERO
var _eyes := Vector2.ZERO
var _next_twitch := 2.4
# Each spring is [position, speed]. Ears: x is down, y is back. Tongue: x lifts forward, z swings sideways.
var _ears := [[Vector3.ZERO, Vector3.ZERO], [Vector3.ZERO, Vector3.ZERO]]
var _tongue := [Vector3.ZERO, Vector3.ZERO]
var _tongue_tip := [Vector3.ZERO, Vector3.ZERO]
var _tail := [Vector3.ZERO, Vector3.ZERO]
var _tail_lag: Array[Vector3] = []
var _head := Vector3.ZERO
var _breath := 0.0
var _effort := 0.0
var _next_flick := 5.0
var _flick := -1.0
var _tuck := [0.0, 0.0]
var _dodge := Vector3.ZERO
var _added := {}


func _ready() -> void:
	process_priority = 100  # after the game has posed him
	_lemur = get_parent()
	_rng.randomize()
	_tail_lag.resize(TAIL_BONES)
	_tail_lag.fill(Vector3.ZERO)


func seed_for_testing(value: int) -> void:
	_rng.seed = value


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if delta <= 0.0:
		return
	delta = minf(delta, 0.05)
	_clock += delta
	_measure(delta)
	_blink_and_glance(delta)
	_nod(delta)
	_flap_ears(delta)
	_wobble_tongue(delta)
	_breathe(delta)
	_fidget()
	if move_tail:
		_sway_tail(delta)


## How fast his head and body are moving, seen from his own point of view.
func _measure(delta: float) -> void:
	var s := _lemur.skeleton
	var body := s.global_transform.orthonormalized()
	var head_pose := s.get_bone_global_pose(s.find_bone("Head"))
	var head := s.global_transform * (head_pose * Vector3(0.0, 0.12, 0.10))
	var hips := s.global_transform * s.get_bone_global_pose(s.find_bone("Hips")).origin
	if not _started or head.distance_to(_last_head) > 1.5:
		_started = true  # first frame, or he was teleported
		_last_head = head
		_last_hips = hips
		_last_facing = body.basis
	var inverse := body.basis.inverse()
	var smoothing := 1.0 - exp(-30.0 * delta)
	_head_speed = _head_speed.lerp((inverse * (head - _last_head) / delta).limit_length(9.0), smoothing)
	_hips_speed = _hips_speed.lerp((inverse * (hips - _last_hips) / delta).limit_length(9.0), smoothing)
	var turned := (_last_facing.inverse() * body.basis).get_euler().y / delta
	_turn_speed = lerpf(_turn_speed, clampf(turned, -8.0, 8.0), smoothing)
	_last_head = head
	_last_hips = hips
	_last_facing = body.basis


func _blink_and_glance(delta: float) -> void:
	_next_blink -= delta
	if absf(_turn_speed) > 3.5 or _head_speed.length() > 3.0:
		_next_blink = minf(_next_blink, 0.12)  # quick moves make him blink
	if _next_blink <= 0.0 and _blink < 0.0:
		_blink = 0.0
		_next_blink = 0.28 if _rng.randf() < 0.15 else _rng.randf_range(2.0, 5.0)
	var closed := 0.0
	if _blink >= 0.0:
		_blink += delta
		closed = smoothstep(0.0, 0.07, _blink) * (1.0 - smoothstep(0.10, 0.22, _blink))
		if _blink > 0.22:
			_blink = -1.0
	_next_glance -= delta
	if _next_glance <= 0.0:
		_next_glance = _rng.randf_range(0.9, 3.0)
		if _rng.randf() < 0.3:
			_next_twitch = minf(_next_twitch, 0.1)  # something caught his attention
		_glance = Vector2.ZERO if _rng.randf() < 0.4 else Vector2(_rng.randf_range(-0.20, 0.20), _rng.randf_range(-0.09, 0.09))
	_eyes = _eyes.lerp(_glance, 1.0 - exp(-28.0 * delta))
	for side: String in ["Left", "Right"]:
		_lemur.turn(side + "Eyelid", Vector3(LID_CLOSED * closed * minf(amount, 1.0), 0.0, 0.0))
		_lemur.turn(side + "Eye", Vector3(-_eyes.y, 0.0, -_eyes.x) * amount)


## The eyes go first and the head follows a little, on top of a very slow drift.
func _nod(delta: float) -> void:
	if not move_head:
		_add("Head", Vector3.ZERO)
		return
	var drift := Vector3(0.012 * sin(_clock * 0.9), 0.020 * sin(_clock * 0.53 + 1.0), 0.022 * sin(_clock * 0.71 + 2.0))
	_head = _head.lerp(Vector3(-_glance.y * 0.35, _glance.x * 0.40, -_glance.x * 0.12), 1.0 - exp(-5.0 * delta))
	_add("Head", (_head + drift) * amount)


## Fingers ease in and out a touch, each at its own moment.
func _fidget() -> void:
	var k := 0
	for side: String in ["Left", "Right"]:
		for finger: String in ["Index", "Middle", "Thumb"]:
			_add(side + finger + "Proximal", Vector3(0.045 * sin(_clock * 0.8 + k * 1.3), 0.0, 0.0) * amount)
			_add(side + finger + "Distal", Vector3(0.060 * sin(_clock * 0.8 + k * 1.3 - 0.5), 0.0, 0.0) * amount)
			k += 1


func _flap_ears(delta: float) -> void:
	_next_twitch -= delta
	if _next_twitch <= 0.0:
		_next_twitch = _rng.randf_range(1.8, 5.0)
		var both := _rng.randf() < 0.35
		var pick := _rng.randi() % 2
		for i in 2:
			if both or i == pick:
				_ears[i][1] += Vector3(-7.5, 3.5, 0.0)
	# Rising presses his ears down, falling lifts them, moving forward sweeps them back.
	var pull := Vector3(clampf(_head_speed.y * 0.20, -0.45, 0.45), clampf(_head_speed.z * 0.12, -0.35, 0.35), 0.0)
	for i in 2:
		var out := 1.0 if i == 0 else -1.0
		var lean := Vector3(clampf(_head_speed.x * 0.14 * out, -0.35, 0.35), 0.0, 0.0)
		_spring(_ears[i], pull + lean, 230.0, 10.0, delta)
		var ear: Vector3 = _ears[i][0] * amount
		var side := "Left" if i == 0 else "Right"
		_tuck[i] = lerpf(_tuck[i], _arm_near_ear(side), 1.0 - exp(-18.0 * delta))
		_lemur.turn(side + "Ear", Vector3(ear.x * (1.0 - _tuck[i]) - 1.0 * _tuck[i], 0.0, ear.y + 0.35 * _tuck[i]))


## 0 when the arm is well away from his ear, 1 when it presses against it.
func _arm_near_ear(side: String) -> float:
	var ear := _lemur.skeleton.get_bone_global_pose(_lemur.skeleton.find_bone("Head")) * _lemur.rest("Head").affine_inverse() * (_lemur.rest(side + "Ear") * Vector3(0.0, 0.05, 0.0))
	var near := 1.0
	for arm: String in ["Left", "Right"]:
		var elbow := _joint(arm + "LowerArm")
		for bone: Array in [[_joint(arm + "UpperArm"), elbow], [elbow, _joint(arm + "Hand")]]:
			near = minf(near, ear.distance_to(Geometry3D.get_closest_point_to_segment(ear, bone[0], bone[1])))
	return 1.0 - smoothstep(0.10, 0.19, near)


func _joint(joint: String) -> Vector3:
	return _lemur.skeleton.get_bone_global_pose(_lemur.skeleton.find_bone(joint)).origin


func _wobble_tongue(delta: float) -> void:
	var pull := Vector3(clampf(-_head_speed.y * 0.42 - _head_speed.z * 0.25, -0.15, 1.0), 0.0, clampf(-_head_speed.x * 0.55 + _turn_speed * 0.10, -0.75, 0.75))
	_spring(_tongue, pull, 150.0, 6.5, delta)
	_spring(_tongue_tip, _tongue[0] * 1.2, 120.0, 5.5, delta)
	var root: Vector3 = _tongue[0] * amount
	var tip: Vector3 = _tongue_tip[0] * amount
	_lemur.turn("Tongue1", Vector3(-clampf(root.x, -0.12, 0.9), 0.0, root.z))
	_lemur.turn("Tongue2", Vector3(-clampf(tip.x, -0.25, 1.1), 0.0, tip.z))


## He breathes a little faster for a while after moving around.
func _breathe(delta: float) -> void:
	var s := _lemur.skeleton
	_effort = lerpf(_effort, clampf(_hips_speed.length() * 0.5, 0.0, 1.0), 1.0 - exp(-(1.2 if _hips_speed.length() > 0.8 else 0.25) * delta))
	_breath += delta * TAU / lerpf(2.6, 1.5, _effort)
	var breath := 0.5 - 0.5 * cos(_breath)
	s.set_bone_pose_scale(s.find_bone("Breath"), Vector3.ONE * (1.0 + (0.055 + 0.02 * _effort) * breath * amount))


func _sway_tail(delta: float) -> void:
	var pull := Vector3(clampf(-_hips_speed.y * 0.055, -0.14, 0.14), 0.0, clampf(_hips_speed.x * 0.05 - _turn_speed * 0.02, -0.14, 0.14))
	_spring(_tail, pull, 90.0, 9.0, delta)
	var follow := 1.0 - exp(-22.0 * delta)
	_next_flick -= delta
	if _next_flick <= 0.0:
		_next_flick = _rng.randf_range(4.0, 9.0)
		_flick = 0.0
	if _flick >= 0.0:
		_flick += delta
		if _flick > 1.6:
			_flick = -1.0
	_dodge = _dodge.lerp(_away_from_hands(), 1.0 - exp(-10.0 * delta))
	for k in TAIL_BONES:
		_tail_lag[k] = _tail_lag[k].lerp(_tail[0] if k == 0 else _tail_lag[k - 1], follow)
		var wave := _clock * TAU / 3.2 - k * 0.55
		var bend := (_tail_lag[k] + Vector3(0.035 * sin(wave * 2.0), 0.0, 0.075 * sin(wave))) * amount
		if k >= 5 and _flick >= 0.0:  # a soft whip that runs out to the tip
			var t := clampf(_flick - (k - 5) * 0.10, 0.0, 1.2)
			bend.z += 0.20 * sin(t * TAU / 1.2) * sin(t * PI / 1.2) * amount
		if k < 3:
			bend += _lemur.rest("Tail%d" % (k + 1)).basis.inverse() * _dodge
		_lemur.turn("Tail%d" % (k + 1), bend)


## Which way the tail has to lean to make room for a hand or forearm behind him.
func _away_from_hands() -> Vector3:
	var s := _lemur.skeleton
	var to_rest := _lemur.rest("Hips") * s.get_bone_global_pose(s.find_bone("Hips")).affine_inverse()
	var root := _lemur.rest("Tail1").origin
	var lean := Vector3.ZERO
	for side: String in ["Left", "Right"]:
		var hand := s.get_bone_global_pose(s.find_bone(side + "Hand"))
		var elbow := to_rest * _joint(side + "LowerArm")
		var tip := to_rest * (hand * Vector3(0.0, 0.16, 0.0))
		var strongest := Vector3.ZERO
		for k in range(2, TAIL_BONES + 1):
			var spot := _lemur.rest("Tail%d" % k).origin
			var near := Geometry3D.get_closest_point_to_segment(spot, elbow, tip)
			var gap := spot.distance_to(near)
			var push := 0.30 * (1.0 - smoothstep(0.08, 0.30, gap))
			var aside := (spot - near) * Vector3(1.0, 0.0, 1.0)
			var turn := (spot - root).cross(aside.normalized()).normalized() * push
			if push > strongest.length():
				strongest = turn
		lean += strongest
	return lean.limit_length(0.35)


## Adds a small turn on top of whatever pose the game gave this joint, without piling up.
func _add(joint: String, euler: Vector3) -> void:
	var s := _lemur.skeleton
	var i := s.find_bone(joint)
	var now := s.get_bone_pose_rotation(i)
	var base := now
	if _added.has(i) and now.is_equal_approx(_added[i][1]):
		base = _added[i][0]  # the game has not posed it since, so start from the same pose again
	s.set_bone_pose_rotation(i, base * Quaternion.from_euler(euler))
	_added[i] = [base, s.get_bone_pose_rotation(i)]


func _spring(spring: Array, target: Vector3, stiffness: float, damping: float, delta: float) -> void:
	# Small steps keep it steady at any frame rate.
	var steps := maxi(1, ceili(delta / 0.008))
	var h := delta / steps
	for i in steps:
		spring[1] += ((target - spring[0]) * stiffness - spring[1] * damping) * h
		spring[0] += spring[1] * h
