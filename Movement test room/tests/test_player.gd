class_name TestPlayer
extends Node
## Plays the lemur by itself, with the same pretend arms that a keyboard player has. It only
## says where to go and when to push off, so whatever it manages, a person can too.

signal stepped

## Close enough to a spot, level and in height.
const NEAR := 0.4

var body: LemurBody
var arms: PretendHands
## Seconds since the start.
var clock := 0.0
## Steers here when it is set.
var goal := Vector3.INF
## Steers this way when there is no goal.
var way := Vector3.ZERO
## Looks this much up (or down) while going somewhere.
var tilt := 0.0

var _look := Vector3.FORWARD


func _init(for_body: LemurBody) -> void:
	body = for_body
	arms = PretendHands.new(body)
	body.placed.connect(func() -> void:
		_look = -body.global_basis.z
		body.head_pose = Transform3D(Basis.IDENTITY, Vector3(0, LemurBody.BODY_LENGTH, 0))
		arms.reset())


func _physics_process(delta: float) -> void:
	clock += delta
	var head := body.head_position()
	var going := way
	if goal != Vector3.INF:
		going = Vector3(goal.x - head.x, 0, goal.z - head.z).limit_length(1.0)
		if going.length() > 0.05:
			going = going.normalized() * clampf(going.length() * 2.0, 0.3, 1.0)
	arms.want = going
	if going.length() > 0.2:
		_look = _look.slerp((going.normalized() + Vector3.UP * tilt).normalized(), 1.0 - exp(-9.0 * delta)) \
				if _look.dot(going.normalized()) > -0.98 else going.normalized().rotated(Vector3.UP, 0.1)
	arms.look = _look
	var turned := Basis.looking_at(_look)
	body.head_pose = Transform3D(body.global_basis.inverse() * turned, Vector3(0, LemurBody.BODY_LENGTH, 0))
	arms.step(delta)
	body.tick(delta)
	stepped.emit()


func wait(seconds: float) -> void:
	var until := clock + seconds
	while clock < until:
		await stepped


## Stops steering and lets him come to rest.
func rest(seconds := 0.6) -> void:
	goal = Vector3.INF
	way = Vector3.ZERO
	arms.all_out = false
	arms.leaping = false
	tilt = 0.0
	await wait(seconds)


## Runs to a spot. True once he is there; `y` of the spot is where his feet should be.
func run_to(spot: Vector3, hard := false, patience := 6.0) -> bool:
	goal = spot
	arms.all_out = hard
	var until := clock + patience
	while clock < until:
		await stepped
		if is_at(spot):
			return true
	return false


func is_at(spot: Vector3, near := NEAR) -> bool:
	var feet := body.head_position() + Vector3.DOWN * LemurBody.BODY_LENGTH
	return Vector2(feet.x - spot.x, feet.z - spot.z).length() < near and feet.y > spot.y - 0.3 and feet.y < spot.y + 1.3


## Runs towards a spot and pushes off where the ground ends.
func leap_to(spot: Vector3, hard := false, patience := 5.0) -> bool:
	goal = spot
	arms.all_out = hard
	var until := clock + patience
	var pushed := false
	while clock < until:
		await stepped
		if not pushed and _edge_ahead():
			arms.shove()
			pushed = true
		if pushed and is_at(spot, 0.6) and (body.is_touching() or body.on_ground):
			return true
	return false


## Climbs whatever is that way until his feet are this high and he stands on top.
func climb(towards: Vector3, feet_at: float, hard := false, patience := 8.0) -> bool:
	goal = Vector3.INF
	way = Vector3(towards.x, 0, towards.z).normalized()
	arms.all_out = hard
	tilt = 0.6
	var until := clock + patience
	var still_since := clock
	while clock < until:
		await stepped
		# Like a person, he jumps when just walking on doesn't get him any further.
		if body.motion_velocity.length() > 0.3:
			still_since = clock
		elif clock - still_since > 0.3:
			arms.shove()
			still_since = clock
		var feet := body.head_position().y - LemurBody.BODY_LENGTH
		if feet > feet_at - 0.15 and arms._ground > feet_at - 0.2:
			tilt = 0.0
			return true
	tilt = 0.0
	return false


func jump() -> void:
	arms.shove()


## True when the ground stops within the next stride.
func _edge_ahead() -> bool:
	if goal == Vector3.INF:
		return false
	var head := body.head_position()
	var ahead := Vector3(goal.x - head.x, 0, goal.z - head.z).normalized()
	var speed := Vector2(body.velocity.x, body.velocity.z).length()
	return arms._floor_below(head + ahead * (0.12 + speed * 0.02), 1.0).is_empty()
