class_name LemurLife
extends Node
## Little things that make the lemur look alive. They sit on top of whatever pose he is in:
## blinking, eyes glancing around, ear twitches, breathing and a swaying tail.
## His ears, tongue and tail also react to how he really moves, so they stay calm when he does.

## 0 turns every effect off, 1 is normal.
@export_range(0.0, 1.5) var amount := 1.0
## Turn off while an ability (stink tail, tail spring, tail grab) is driving the tail.
@export var move_tail := true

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
	_flap_ears(delta)
	_wobble_tongue(delta)
	_breathe()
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
	if _next_blink <= 0.0:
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
		_glance = Vector2.ZERO if _rng.randf() < 0.4 else Vector2(_rng.randf_range(-0.20, 0.20), _rng.randf_range(-0.09, 0.09))
	_eyes = _eyes.lerp(_glance, 1.0 - exp(-28.0 * delta))
	for side: String in ["Left", "Right"]:
		_lemur.turn(side + "Eyelid", Vector3(LID_CLOSED * closed * minf(amount, 1.0), 0.0, 0.0))
		_lemur.turn(side + "Eye", Vector3(-_eyes.y, 0.0, -_eyes.x) * amount)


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
		_lemur.turn(("Left" if i == 0 else "Right") + "Ear", Vector3(ear.x, 0.0, ear.y))


func _wobble_tongue(delta: float) -> void:
	var pull := Vector3(clampf(-_head_speed.y * 0.42 - _head_speed.z * 0.25, -0.15, 1.0), 0.0, clampf(-_head_speed.x * 0.55 + _turn_speed * 0.10, -0.75, 0.75))
	_spring(_tongue, pull, 150.0, 6.5, delta)
	_spring(_tongue_tip, _tongue[0] * 1.2, 120.0, 5.5, delta)
	var root: Vector3 = _tongue[0] * amount
	var tip: Vector3 = _tongue_tip[0] * amount
	_lemur.turn("Tongue1", Vector3(-clampf(root.x, -0.12, 0.9), 0.0, root.z))
	_lemur.turn("Tongue2", Vector3(-clampf(tip.x, -0.25, 1.1), 0.0, tip.z))


func _breathe() -> void:
	var s := _lemur.skeleton
	var breath := 0.5 - 0.5 * cos(_clock * TAU / 2.6)
	s.set_bone_pose_scale(s.find_bone("Breath"), Vector3.ONE * (1.0 + 0.055 * breath * amount))


func _sway_tail(delta: float) -> void:
	var pull := Vector3(clampf(-_hips_speed.y * 0.055, -0.14, 0.14), 0.0, clampf(_hips_speed.x * 0.05 - _turn_speed * 0.02, -0.14, 0.14))
	_spring(_tail, pull, 90.0, 9.0, delta)
	var follow := 1.0 - exp(-22.0 * delta)
	for k in TAIL_BONES:
		_tail_lag[k] = _tail_lag[k].lerp(_tail[0] if k == 0 else _tail_lag[k - 1], follow)
		var wave := _clock * TAU / 3.2 - k * 0.55
		_lemur.turn("Tail%d" % (k + 1), (_tail_lag[k] + Vector3(0.035 * sin(wave * 2.0), 0.0, 0.075 * sin(wave))) * amount)


func _spring(spring: Array, target: Vector3, stiffness: float, damping: float, delta: float) -> void:
	# Small steps keep it steady at any frame rate.
	var steps := maxi(1, ceili(delta / 0.008))
	var h := delta / steps
	for i in steps:
		spring[1] += ((target - spring[0]) * stiffness - spring[1] * damping) * h
		spring[0] += spring[1] * h
