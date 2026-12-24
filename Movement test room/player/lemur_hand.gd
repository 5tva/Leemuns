class_name LemurHand
extends RefCounted
## One hand's hold on the world. It sweeps a small ball from where the hand was to where the
## player wants it, and stops it at the first surface. On a wall it also sticks, until the
## player moves the hand.
##
## Based on GorillaLocomotion, MIT License. See licenses/GorillaLocomotion.txt.

const RADIUS := 0.06
## Sweeps start this far back, in metres. The physics engine ignores anything the ball already
## touches where a sweep starts, so a rounding error could let a hand slip through a wall.
const RUN_UP := 0.002
## Surfaces can set a "slip" metadata value from 0 (grippy, the default) to 1 (ice).
const SLIP_META := &"slip"

## A hand that moves faster than this, in m/s, means to move, so it doesn't stick.
const STILL := 0.5
## Once a push on a wall is down to this share of its strongest, it is over and the hand comes
## loose, so that it throws the body instead of braking it.
const SPENT := 0.92
## After that it slides over the wall for this long, in seconds, unless it is lifted first.
const LOOSE := 0.25
## A hand that lands slower than this, in m/s, only touches the wall. Twice as fast is a slap.
const GENTLE := 1.5
## Backing off this far from a wall, in metres, or this fast, in m/s, lets go of it.
const LIFT_OFF := 0.05
const LIFT_SPEED := 0.8
## A moved hand that comes to rest on a wall for this long, in seconds, sticks again.
const REST := 0.2
## Two hands that work together are no further apart than this, in metres.
const ARM_SPAN := 1.3
## While one hand reaches for its next hold, the other still counts as squeezing with it for
## this long, in seconds.
const HUG_MEMORY := 0.6
## The furthest a paw on a wall can be from the player's own hand, in metres, and how fast it
## goes back to the hand after letting go, in m/s.
const LONGEST_SLACK := 0.5
const CATCH_UP := 4.0
## How quickly an arm on a wall slows the body that is still coming in, in m/s per second.
const CUSHION := 9.0

## Where the hand really is, in world space. It stays outside walls and floors.
var position := Vector3.ZERO
## Where the player is holding the hand, in world space.
var target := Vector3.ZERO
var touching := false
## How long it has been touching, in seconds.
var touching_for := 0.0
## Direction pointing out of the last surface touched.
var normal := Vector3.UP
## How slippery the last surface touched is.
var slip := 0.0
## False while the hand is lifted or its controller is lost, so it can't push.
var active := false

## How much the surface it is on counts as a wall: 0 for ground, 1 for anything upright.
var wall := 0.0
## Holding on to a wall, by the rules in pull_on_wall() instead of by sweeping.
var on_wall := false
## Holding still on a wall. Then the body doesn't move at all.
var stuck := false
## How far the player's own hand is from the paw, because a wall kept the paw where it was.
var slack := Vector3.ZERO
## The last wall it held: where, which way that faces, and how many seconds ago.
var grip_at := Vector3.ZERO
var grip_normal := Vector3.ZERO
var since_grip := INF
## How far the player's arm moved in this step, whatever the body did, and its speed.
var arm_motion := Vector3.ZERO
var arm_speed := 0.0
## Speed towards the wall that the body still has, in m/s. A moving arm lets it come closer.
var carry := 0.0

## Where the last sweep() stopped.
var result_position := Vector3.ZERO

var _arm := Vector3.ZERO
var _arm_velocity := Vector3.ZERO
## While it holds a wall: how far it moved since it stuck, how far it has backed off, how far
## it can still press in without effect, its last few pulls, and the fastest they have been.
var _shift := Vector3.ZERO
var _lift := 0.0
var _soft := 0.0
var _pulls: Array[Vector3] = []
var _fastest := 0.0
var _loose_for := 0.0
var _rested := Vector3.ZERO
var _rested_for := 0.0
var _ball := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	_ball.shape = sphere
	_ball.collision_mask = LemurBody.WORLD
	_ball.margin = 0.0
	_ray.collision_mask = LemurBody.WORLD


## Lets go and moves the hand straight to a place, without touching anything on the way.
func teleport(to: Vector3) -> void:
	position = to
	target = to
	slack = Vector3.ZERO
	touching = false
	touching_for = 0.0
	on_wall = false


## Notes where the player holds the hand, measured from the body, once every step.
func move_arm(to: Vector3, delta: float) -> void:
	arm_motion = to - _arm
	_arm = to
	# Smoothed over a few steps, because a tracked hand always trembles.
	_arm_velocity = _arm_velocity.lerp(arm_motion / delta, 1.0 - exp(-delta / 0.025))
	arm_speed = _arm_velocity.length()
	_loose_for -= delta


## The body was turned, so the arm is somewhere else without having moved.
func turn_arm(to: Vector3) -> void:
	_arm = to


## The hand has landed on a wall. It sticks there until the player moves it. `speed` is how
## fast the body was coming in.
func land_on_wall(steepness: float, speed: float, soft: float) -> void:
	position = result_position
	wall = steepness
	on_wall = true
	stuck = soft > 0.0
	_shift = Vector3.ZERO
	_rested = Vector3.ZERO
	_rested_for = 0.0
	_pulls.clear()
	_fastest = 0.0
	_lift = 0.0
	_soft = soft
	carry = maxf(0.0, speed)
	# Only what the hand does from here on counts.
	_arm_velocity = Vector3.ZERO
	arm_speed = 0.0


func _let_go() -> void:
	on_wall = false
	touching = false


## True while a hand whose push is over still slides over the wall it pushed on.
func is_loose() -> bool:
	return _loose_for > 0.0 and normal.dot(grip_normal) > 0.5


## How far the body goes in this step for a hand on a wall. Nowhere while the hand is still.
## Once it moves, the body goes the opposite way along the wall, and that also takes it off the
## wall: by `wall_kick` for every metre up, and slowly for every metre sideways. A hand can't
## pull the body in, but speed the body already had can still bring it closer.
## `squeezed` is how well two hands hold something between them, from 0 to 1: that well they
## keep the body on. Lets go when the hand has backed off, and once its push is over. Then
## `on_wall` is false.
func pull_on_wall(body: LemurBody, squeezed: float, delta: float) -> Vector3:
	var off := arm_motion.dot(normal)
	var press := maxf(0.0, -off - _lift)
	_lift = maxf(0.0, _lift + off)
	if _lift > LIFT_OFF or off > LIFT_SPEED * delta:
		_let_go()
		return Vector3.ZERO

	_shift += arm_motion
	_rest(body.wall_stick, delta)
	if stuck:
		carry = 0.0
		if _shift.length() < body.wall_stick and arm_speed < STILL:
			return Vector3.ZERO
		stuck = false

	# A hand always lands a little too deep, and it wanders while it moves along. Only a real
	# push into the wall pushes the body off it, and a hard slap is one from the start.
	var landing := minf(press, _soft) * (1.0 - smoothstep(GENTLE, GENTLE * 2.0, press / delta))
	_soft -= landing
	press = (press - landing) * smoothstep(0.35, 0.7, press / maxf(arm_motion.length(), 1e-6))

	var along := normal * off - arm_motion
	var far := along.length()
	var room := maxf(0.0, (body.head_position() - position).dot(normal) + RADIUS - LemurBody.NEAREST)
	if carry > 0.0 and press <= 0.0:
		carry = maxf(0.0, carry - CUSHION * delta) if room > 0.0 else 0.0
		press = -minf(carry * delta, room)
	elif far > 1e-6:
		carry = 0.0
		var drift := minf(LemurBody.RUN_ROOM / maxf(body.wall_run, 0.01), body.wall_kick)
		press = maxf(press, wall * (1.0 - squeezed) * far
				* lerpf(drift, body.wall_kick, smoothstep(0.25, 0.85, along.y / far)))

	var pull := along + normal * press
	if _is_spent(pull, body, delta) and squeezed < 0.5:
		_let_go()
		_loose_for = LOOSE
	return pull


## True once a push gets weaker than it was, averaged over as long as throws are.
func _is_spent(pull: Vector3, body: LemurBody, delta: float) -> bool:
	_pulls.append(pull)
	if _pulls.size() > maxi(1, roundi(body.push_memory / delta)):
		_pulls.pop_front()
	if _pulls.size() * delta < body.shortest_push:
		return false
	var total := Vector3.ZERO
	for one in _pulls:
		total += one
	var speed := total.length() / (_pulls.size() * delta)
	_fastest = maxf(_fastest, speed)
	return _fastest > body.launch_threshold and speed < _fastest * SPENT


## Keeps the paw where it is on the wall, wherever the body and the player's hand have gone.
func stay_on_wall() -> void:
	slack = target - position
	grip_at = position
	grip_normal = normal
	since_grip = 0.0
	on_wall = slack.length() < LONGEST_SLACK
	touching = on_wall


## After a wall has let go, the paw goes back to the player's hand as far as it is free to.
func catch_up(space: PhysicsDirectSpaceState3D, delta: float) -> void:
	if touching or slack.is_zero_approx():
		return
	var back := slack.limit_length(CATCH_UP * delta)
	var free := _cast(space, position, back)
	position += back * maxf(0.0, free)
	slack -= back * maxf(0.0, free)


## Sticks again once the hand has come to rest.
func _rest(give: float, delta: float) -> void:
	_rested_for += delta
	if _shift.distance_to(_rested) > 0.015:
		_rested = _shift
		_rested_for = 0.0
	elif not stuck and give > 0.0 and _rested_for > REST:
		stuck = true
		_shift = Vector3.ZERO
		_rested = Vector3.ZERO
		_pulls.clear()
		_fastest = 0.0


## How well two paws hold something between them, or brace between two walls, from 0 to 1.
## Each then pushes against the other, so neither can knock the body off.
static func squeeze(a: LemurHand, b: LemurHand) -> float:
	if maxf(a.since_grip, b.since_grip) > HUG_MEMORY:
		return 0.0
	return squeeze_between(a.grip_at, a.grip_normal, b.grip_at, b.grip_normal)


## The same for any two places, by which way the surface faces there.
static func squeeze_between(one: Vector3, one_faces: Vector3, other: Vector3, other_faces: Vector3) -> float:
	var across := Vector3(other.x - one.x, 0, other.z - one.z)
	if across.length() > ARM_SPAN:
		return 0.0
	across = across.normalized()
	var push := one_faces.dot(across)
	var back := other_faces.dot(across)
	return smoothstep(0.71, 0.82, minf(absf(push), absf(back))) if push * back < 0.0 else 0.0


## Moves from the current position by `motion`, stopping at surfaces.
## Returns true on contact and leaves the stopping point in `result_position`.
## `creep` is how much of the rest of the way the hand slides along the surface anyway.
func sweep(space: PhysicsDirectSpaceState3D, motion: Vector3, creep := 0.0) -> bool:
	var start := position
	result_position = start + motion
	if motion.is_zero_approx():
		return false
	var fraction := _cast(space, start, motion)
	if fraction >= 1.0:
		return false

	var hit_position := start + motion * fraction
	_read_surface(space, hit_position, motion)
	var slide := (motion * (1.0 - fraction)).slide(normal) * maxf(slip, creep)
	if not slide.is_zero_approx():
		# Lift off a hair so the slide doesn't catch on the surface it is sliding along.
		var lifted := hit_position + normal * 0.002
		hit_position = lifted + slide * maxf(0.0, _cast(space, lifted, slide))
	result_position = hit_position
	return true


## How far along `motion` the ball gets, from 0 to 1. Slightly below 0 when it has to back up.
func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, motion: Vector3) -> float:
	var length := motion.length()
	var back := motion * (RUN_UP / length)
	_ball.transform = Transform3D(Basis.IDENTITY, from - back)
	_ball.motion = motion + back
	var free := space.cast_motion(_ball)[0]
	return 1.0 if free >= 1.0 else (free * (length + RUN_UP) - RUN_UP) / length


## Updates `normal` and `slip` from the surface next to `at`.
func _read_surface(space: PhysicsDirectSpaceState3D, at: Vector3, motion: Vector3) -> void:
	# The sweep stops just short of the surface, so look slightly further along.
	_ball.motion = Vector3.ZERO
	_ball.transform.origin = at + motion.normalized() * 0.01
	var info := space.get_rest_info(_ball)
	if info.is_empty():
		return
	normal = info.normal
	var surface := instance_from_id(info.collider_id)
	slip = surface.get_meta(SLIP_META, 0.0) if surface else 0.0


## True if something solid is between two points.
func is_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	_ray.from = from
	_ray.to = to
	return not space.intersect_ray(_ray).is_empty()
