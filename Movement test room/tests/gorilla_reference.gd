class_name GorillaReference
extends LemurBody
## Gorilla Tag's own published movement (Player.cs from GorillaLocomotion), step for step, with
## the numbers from its published package. Only the measuring script uses it, to see how close
## the lemur's movement is when both get exactly the same hand swings.
##
## GorillaLocomotion is under the MIT License. See licenses/GorillaLocomotion.txt.

const HISTORY := 8
const VELOCITY_LIMIT := 0.4
const MAX_JUMP_SPEED := 6.5
const JUMP_MULTIPLIER := 1.1
const HAND_RADIUS := 0.05
const SLIDE := 0.03
const PRECISION := 0.995
const UNSTICK := 1.0
const MAX_ARM := 1.5

var _last_hand: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _was: Array[bool] = [false, false]
var _last_head_at := Vector3.ZERO
var _history: Array[Vector3] = []
var _average := Vector3.ZERO
var _last_at := Vector3.ZERO
var _end := Vector3.ZERO
var _hit := {}
var _probe := PhysicsShapeQueryParameters3D.new()
var _line := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	arm_length = 1.0
	_probe.shape = SphereShape3D.new()
	_probe.collision_mask = LemurBody.WORLD
	_probe.margin = 0.0
	_line.collision_mask = LemurBody.WORLD


func settle() -> void:
	super()
	_history.resize(HISTORY)
	_history.fill(Vector3.ZERO)
	_average = Vector3.ZERO
	_last_at = global_position
	_last_head_at = head_position()
	for i in 2:
		_last_hand[i] = _hand_target(i)
		_was[i] = false


func tick(delta: float) -> void:
	_follow_head()
	_fall_and_slide(delta)
	var now: Array[bool] = [false, false]
	var first: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		var way := _hand_target(i) - _last_hand[i] + Vector3.DOWN * 2.0 * 9.8 * delta * delta
		if _slide_cast(_last_hand[i], HAND_RADIUS, way, PRECISION, true):
			first[i] = (_last_hand[i] if _was[i] else _end) - _hand_target(i)
			velocity = Vector3.ZERO
			now[i] = true
	var both := (now[0] or _was[0]) and (now[1] or _was[1])
	var move := (first[0] + first[1]) * (0.5 if both else 1.0)
	if _slide_cast(_last_head_at, HEAD_RADIUS, head_position() + move - _last_head_at, PRECISION, false):
		move = _end - _last_head_at
		if _ray_cast(_last_head_at, head_position() - _last_head_at + move, HEAD_RADIUS * PRECISION * 0.999):
			move = _last_head_at - head_position()
	global_position += move
	_last_head_at = head_position()
	both = (now[0] or _was[0]) and (now[1] or _was[1])
	for i in 2:
		if _slide_cast(_last_hand[i], HAND_RADIUS, _hand_target(i) - _last_hand[i], PRECISION, not both):
			_last_hand[i] = _end
			now[i] = true
		else:
			_last_hand[i] = _hand_target(i)
	var speed := (global_position - _last_at) / delta
	_average += (speed - _history[0]) / HISTORY
	_history.pop_front()
	_history.append(speed)
	_last_at = global_position
	motion_velocity = _average
	if (now[0] or now[1]) and _average.length() > VELOCITY_LIMIT:
		velocity = (_average * JUMP_MULTIPLIER).limit_length(MAX_JUMP_SPEED)
	for i in 2:
		if now[i] and _hand_target(i).distance_to(_last_hand[i]) > UNSTICK \
				and not hands[i].is_blocked(get_world_3d().direct_space_state, head_position(), _hand_target(i)):
			_last_hand[i] = _hand_target(i)
			now[i] = false
		_was[i] = now[i]
		hands[i].position = _last_hand[i]
		hands[i].touching = now[i]


func _hand_target(index: int) -> Vector3:
	var head := head_position()
	return head + (to_global(hand_poses[index].origin) - head).limit_length(MAX_ARM)


## IterativeCollisionSphereCast in Player.cs.
func _slide_cast(start: Vector3, radius: float, way: Vector3, precision: float, single: bool) -> bool:
	if _ball_cast(start, radius * precision, way, precision):
		var first := _end
		var slip: float = 0.001 if single else SLIDE
		var normal: Vector3 = _hit.normal
		var along := (start + way - first).slide(normal) * slip
		if _ball_cast(first, radius, along, precision * precision):
			return true
		if _ball_cast(along + first, radius, start + way - (along + first), precision * precision * precision):
			return true
		_end = first
		return true
	if _ball_cast(start, radius * precision * 0.66, way.normalized() * (way.length() + radius * precision * 0.34), precision * 0.66):
		_end = start
		return true
	return false


## CollisionsSphereCast in Player.cs.
func _ball_cast(start: Vector3, radius: float, way: Vector3, precision: float) -> bool:
	if _unity_sphere_cast(start, radius * precision, way, way.length() + radius * (1.0 - precision)):
		var outer := _hit
		_end = outer.point + outer.normal * radius
		var back := _end - start
		if _unity_sphere_cast(start, radius * precision * precision, back, back.length() + radius * (1.0 - precision * precision)):
			_end = start + back.normalized() * maxf(0.0, outer.distance - radius * (1.0 - precision * precision))
		elif _ray_cast(start, back, radius * precision * precision * 0.999):
			_end = start
		if not _hit.has("normal"):
			_hit = outer
		return true
	if _ray_cast(start, way, radius * precision * 0.999):
		_end = start
		return true
	return false


func _unity_sphere_cast(start: Vector3, radius: float, way: Vector3, distance: float) -> bool:
	if way.is_zero_approx():
		return false
	var space := get_world_3d().direct_space_state
	(_probe.shape as SphereShape3D).radius = radius
	_probe.transform = Transform3D(Basis.IDENTITY, start)
	_probe.motion = way.normalized() * distance
	var fraction := space.cast_motion(_probe)
	if fraction[0] >= 1.0:
		return false
	_probe.transform.origin = start + _probe.motion * fraction[1] + _probe.motion.normalized() * 0.002
	_probe.motion = Vector3.ZERO
	var info := space.get_rest_info(_probe)
	if info.is_empty():
		return false
	_hit = {"point": info.point, "normal": info.normal, "distance": distance * fraction[0]}
	return true


func _ray_cast(start: Vector3, way: Vector3, extra: float) -> bool:
	if way.is_zero_approx():
		return false
	_line.from = start
	_line.to = start + way.normalized() * (way.length() + extra)
	var hit := get_world_3d().direct_space_state.intersect_ray(_line)
	if hit.is_empty():
		return false
	_hit = {"point": hit.position, "normal": hit.normal, "distance": start.distance_to(hit.position)}
	return true
