class_name LemurBody
extends CharacterBody3D
## The lemur's body and its hand-push movement: press a hand on something and the body moves
## the opposite way; push quickly and the body is thrown off the surface.
##
## This script doesn't know about headsets, keyboards or mice. A controls node (VrControls or
## PcControls) fills in `head_pose` and the two hand poses and then calls tick(), so every
## kind of player moves by exactly the same rules.
##
## Based on GorillaLocomotion, MIT License. See licenses/GorillaLocomotion.txt.

## A hand has just landed on a surface. `speed` is how hard, in metres per second.
signal hand_landed(hand_index: int, at: Vector3, speed: float)
## Sent at the start of every movement step, also while `movement_enabled` is off. Abilities
## that move the body should do it here: a headset takes one step per drawn frame, not per
## physics tick.
signal ticked(delta: float)
## The player was put somewhere else. Abilities should let go of whatever they hold.
signal placed

const LEFT := 0
const RIGHT := 1
## Physics layers.
const WORLD := 1
const PLAYERS := 2

const HEAD_RADIUS := 0.13
## How far the body hangs below the head. This is the view height when sitting.
const BODY_LENGTH := 0.55
const BODY_RADIUS := 0.12
## A head that jumps further than this in one tick was recentred, not moved.
const HEAD_JUMP := 0.5
## Surfaces flatter than this (as the upward part of their normal) count as ground.
const GROUND_STEEPNESS := 0.64
## A surface this many degrees steeper than the steepest climb is a wall through and through.
const WALL_BLEND := 15.0
## How much further from a wall a run along it ends than it starts, in metres: then the arms
## no longer reach.
const RUN_ROOM := 0.4
## Coming in to a wall, the head stops this far from it, in metres.
const NEAREST := 0.25
## While both hands are down they creep towards where the player holds them, by this share of
## the way in a ninetieth of a second, so two planted hands never lock each other.
const CREEP := 0.03

@export var gravity := 9.8
## How far the paws go for each metre the player's own hands go, measured from the head.
## 1.15 fits the lemur, whose arms are 15% longer than a person's at his size.
@export var arm_length := 1.15
## Longest reach from the head to a hand, in metres.
@export var max_reach := 1.5
## Pushes slower than this move the body but don't throw it.
@export var launch_threshold := 0.9
@export var launch_multiplier := 1.2
@export var max_launch_speed := 7.0
## How quickly the body slows when it slides along the ground, in m/s per second.
@export var ground_friction := 7.0
## A stuck hand lets go when it is this far from where the player holds it.
@export var unstick_distance := 1.0
## How long pushes are averaged over, in seconds.
@export var push_memory := 0.08
## A quick shove counts by its own speed once it has lasted this long, in seconds.
@export var shortest_push := 0.035
## Slopes up to this many degrees can be climbed hand over hand. Anything steeper is a wall.
@export var steepest_climb := 60.0
## A hand sticks where it touches a wall until the player moves it further than this, in
## metres, or moves it quickly. 0 is off.
@export var wall_stick := 0.06
## Moving a hand down a wall pushes the body up it, and knocks it off: this many metres away
## for every metre up. Two hands that squeeze something between them don't knock each other off.
@export var wall_kick := 0.4
## About how far a run along a wall can go, in metres, before it has knocked the body off.
@export var wall_run := 8.0
## Falling below this height puts the lemur back at its start.
@export var fall_limit := -15.0

## Off while an ability moves the body. Gravity, hands and friction then leave it alone, and
## when it is switched on again the body carries on with whatever `velocity` holds.
var movement_enabled := true
## The model this player is seen as, once LemurLook has set it.
var lemur: Lemur

## Filled in by the controls node. Local to this body.
var head_pose := Transform3D(Basis.IDENTITY, Vector3(0, BODY_LENGTH, 0))
var hand_poses: Array[Transform3D] = [
	Transform3D(Basis.IDENTITY, Vector3(-0.2, 0.3, -0.2)),
	Transform3D(Basis.IDENTITY, Vector3(0.2, 0.3, -0.2)),
]
var hands: Array[LemurHand] = [LemurHand.new(), LemurHand.new()]

## Smoothed real movement, in m/s. Unlike `velocity`, it includes being pushed by hands.
var motion_velocity := Vector3.ZERO
## True while the body itself rests on something.
var on_ground := false

var _start: Transform3D
var _hands_free_for := 0.0
var _since_ground := 1.0
var _ground_slip := 0.0
var _last_head := Vector3.INF
var _last_position := Vector3.ZERO
var _recent_velocities: Array[Vector3] = []
## Samples in `_recent_velocities` since a hand last landed.
var _push_samples := 0

@onready var _head_shape: CollisionShape3D = $HeadShape
@onready var _body_shape: CollisionShape3D = $BodyShape


func _ready() -> void:
	_start = global_transform
	respawn()


## Puts the lemur back where it last started from.
func respawn() -> void:
	place_at(_start)


## Moves the lemur so its head is above a spot, and makes that its new start.
func place_at(spot: Transform3D) -> void:
	_start = spot
	placed.emit()
	movement_enabled = true
	var facing := Basis(Vector3.UP, spot.basis.get_euler().y - head_pose.basis.get_euler().y)
	var head_height := Vector3.UP * (BODY_LENGTH + 0.05)
	global_transform = Transform3D(facing, spot.origin + head_height - facing * head_pose.origin)
	settle()


## Throws the body, letting go with both hands. For bounce pads and leaps.
func launch(new_velocity: Vector3) -> void:
	velocity = new_velocity
	_hands_free_for = 0.15


## Forgets speed and lets go, after the body was moved directly.
func settle() -> void:
	velocity = Vector3.ZERO
	motion_velocity = Vector3.ZERO
	_recent_velocities.clear()
	_last_head = head_pose.origin
	_last_position = global_position
	_place_shapes()
	_free_hands()
	reset_physics_interpolation()


## Turns the whole player around their own head, keeping their momentum.
func turn(radians: float) -> void:
	var head := head_position()
	var spin := Basis(Vector3.UP, radians)
	global_transform = Transform3D(spin * global_basis, head + spin * (global_position - head))
	velocity = spin * velocity
	for i in _recent_velocities.size():
		_recent_velocities[i] = spin * _recent_velocities[i]
	_last_position = global_position
	for i in 2:
		var hand := hands[i]
		if hand.on_wall:
			# Turning the view shouldn't make anyone fall off, so the paw stays where it is.
			hand.turn_arm(_hand_target(i) - global_position)
		else:
			hand.teleport(head + spin * (hand.position - head))
	reset_physics_interpolation()


## The point between the eyes, in the world.
func head_position() -> Vector3:
	return to_global(head_pose.origin)


func is_touching() -> bool:
	return hands[LEFT].touching or hands[RIGHT].touching


## Moves the lemur by one step. The controls node calls this once it has set the poses.
func tick(delta: float) -> void:
	_follow_head()
	ticked.emit(delta)
	if movement_enabled:
		_fall_and_slide(delta)
		if _hands_free_for > 0.0:
			_hands_free_for -= delta
			_free_hands()
			_average_velocity(delta)
		else:
			_push_with_hands(delta)
	else:
		on_ground = false
		_free_hands()
		_average_velocity(delta)

	if global_position.y < fall_limit:
		respawn()


func _fall_and_slide(delta: float) -> void:
	velocity.y -= gravity * delta
	# move_and_slide() always covers a whole frame, but after a hitch `delta` is shorter.
	var frame := get_physics_process_delta_time() if Engine.is_in_physics_frame() else get_process_delta_time()
	var share := delta / frame if frame > 0.0 else 1.0
	velocity *= share
	move_and_slide()
	velocity /= share
	_rub_on_ground(delta)


## Slows the body where it drags along the ground. Slippery ground hardly slows it.
func _rub_on_ground(delta: float) -> void:
	_since_ground += delta
	for i in get_slide_collision_count():
		var bump := get_slide_collision(i)
		# Stop falling into whatever was hit, or the speed would keep building up.
		if velocity.dot(bump.get_normal()) < 0.0:
			velocity = velocity.slide(bump.get_normal())
		if bump.get_normal().y > GROUND_STEEPNESS:
			var ground := bump.get_collider()
			_ground_slip = ground.get_meta(LemurHand.SLIP_META, 0.0) if ground else 0.0
			_since_ground = 0.0
	# A sliding body skims the surface and misses it on some ticks, so allow short gaps.
	on_ground = _since_ground < 0.04
	if on_ground:
		velocity = velocity.move_toward(Vector3.ZERO, ground_friction * (1.0 - _ground_slip) * delta)


## Real head movement carries the body with it, and walls stop both.
func _follow_head() -> void:
	var head := head_pose.origin
	if head.distance_to(_last_head) > HEAD_JUMP:
		# Recentred: keep the lemur's head where it was in the world.
		var world_head := to_global(_last_head)
		global_position += world_head - to_global(head)
		_last_head = head
		_last_position = global_position
		_place_shapes()
		_free_hands()
		reset_physics_interpolation()
		return
	var motion := global_basis * (head - _last_head)
	_last_head = head
	_place_shapes()
	# Shift back so the shapes start where they were, then move them with collision.
	global_position -= motion
	_move_blocked(motion)
	# Walking around the real room must not count as a push.
	_last_position = global_position


func _place_shapes() -> void:
	_head_shape.position = head_pose.origin
	_body_shape.position = head_pose.origin + Vector3.DOWN * (BODY_LENGTH * 0.5)


## Hands that touch nothing go straight to where the player holds them.
func _free_hands() -> void:
	for i in 2:
		hands[i].teleport(_hand_target(i))


func _push_with_hands(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var was_touching: Array[bool] = [hands[LEFT].touching, hands[RIGHT].touching]
	var contact: Array[bool] = [false, false]
	var glide := velocity
	var grip := 0.0
	var correction := Vector3.ZERO
	var surface_normal := Vector3.ZERO
	# How far speed and gravity have moved the body in this step.
	var moved := global_position - _last_position
	# A nudge downwards keeps a hand that is dragging along the ground in contact.
	var stick := Vector3.DOWN * 2.0 * gravity * delta * delta
	var squeezed := LemurHand.squeeze(hands[LEFT], hands[RIGHT])

	for i in 2:
		var hand := hands[i]
		hand.since_grip += delta
		if not hand.active:
			hand.teleport(_hand_target(i))
			continue
		hand.target = _hand_target(i)
		hand.move_arm(hand.target - global_position, delta)
		if hand.on_wall:
			var pull := hand.pull_on_wall(self, squeezed, delta)
			if hand.on_wall or hand.is_loose():
				contact[i] = true
				grip = 1.0
				correction += pull - moved
				surface_normal += hand.normal
				continue
		hand.catch_up(space, delta)
		var reach := hand.target - hand.slack - hand.position
		if hand.sweep(space, reach + stick):
			var wall := _is_on_wall(hand)
			if wall and hand.is_loose():
				continue
			contact[i] = true
			grip = maxf(grip, 1.0 - hand.slip)
			surface_normal += hand.normal
			if wall:
				hand.land_on_wall(wallness(hand.normal), -glide.dot(hand.normal), wall_stick)
			else:
				# While it holds, the hand's place on the surface is the pivot.
				correction += hand.result_position - (hand.position + reach)
			if not was_touching[i]:
				_forget_fall(hand.normal)
				hand_landed.emit(i, hand.result_position, reach.length() / delta)

	if contact[LEFT] and contact[RIGHT]:
		correction *= 0.5
	if contact[LEFT] or contact[RIGHT]:
		# A hand only stops the body as far as it grips. On ice the body keeps gliding.
		var into := minf(0.0, glide.dot(surface_normal.normalized()))
		velocity = (glide - surface_normal.normalized() * into) * (1.0 - grip)
		_move_blocked(correction)

	# The body may not have moved all the way, so work out where each hand ended up.
	var creep := 1.0 - pow(1.0 - CREEP, delta * 90.0) if contact[LEFT] and contact[RIGHT] else 0.0
	for i in 2:
		var hand := hands[i]
		if not hand.active:
			continue
		hand.target = _hand_target(i)
		if hand.on_wall:
			hand.stay_on_wall()
		else:
			var touched := hand.sweep(space, hand.target - hand.slack - hand.position, 1.0 if hand.is_loose() else creep)
			hand.position = hand.result_position
			hand.touching = contact[i] or touched
		hand.touching_for = hand.touching_for + delta if hand.touching else 0.0
		if hand.touching and hand.position.distance_to(hand.target) > unstick_distance \
				and not hand.is_blocked(space, head_position(), hand.target):
			hand.teleport(hand.target)

	var push := _push_velocity(_average_velocity(delta), delta)
	if (contact[LEFT] or contact[RIGHT]) and push.length() > launch_threshold:
		# Never throw the body into the surface it is pushing on.
		var out := surface_normal.normalized()
		if push.dot(out) < 0.0:
			push = push.slide(out)
		push = (push * launch_multiplier).limit_length(max_launch_speed)
		# Along the surface a push counts as far as the hand grips. Straight out it always counts.
		# Between two opposite walls there is no way out, so all of it is along them.
		var straight_out := out * push.dot(out)
		var along := glide.slide(out) if out else glide
		velocity = straight_out + along.lerp(push - straight_out, grip)
		for hand in hands:
			if hand.on_wall and hand.carry > 0.0:
				velocity -= hand.normal * hand.carry


## How much of a wall a surface is, from 0 to 1, by the direction it faces.
func wallness(facing: Vector3) -> float:
	return smoothstep(steepest_climb, steepest_climb + WALL_BLEND, rad_to_deg(acos(clampf(facing.y, -1.0, 1.0))))


## True if a hand has landed on something it can stick to. Smooth surfaces and ceilings aren't.
func _is_on_wall(hand: LemurHand) -> bool:
	return (wall_stick > 0.0 or wall_kick > 0.0) and hand.slip < 0.5 \
			and hand.normal.y > -GROUND_STEEPNESS and wallness(hand.normal) > 0.0


## The surface stops a fall, so landing speed must not weaken the jump that follows.
func _forget_fall(normal: Vector3) -> void:
	_push_samples = 0
	for i in _recent_velocities.size():
		if _recent_velocities[i].dot(normal) < 0.0:
			_recent_velocities[i] = _recent_velocities[i].slide(normal)


## Usually the average over `push_memory`, which carries a run's speed from hand to hand.
## A shove shorter than that would be watered down by the stillness before it, so the
## average since the hand landed counts instead when it is faster.
func _push_velocity(average: Vector3, delta: float) -> Vector3:
	var samples := mini(_push_samples, _recent_velocities.size())
	if samples < maxi(1, roundi(shortest_push / delta)):
		return average
	var total := Vector3.ZERO
	for i in samples:
		total += _recent_velocities[-1 - i]
	var shove := total / samples
	return shove if shove.length() > average.length() else average


## Moves with collision, sliding along whatever is in the way.
func _move_blocked(motion: Vector3) -> void:
	for i in 4:
		if motion.length_squared() < 1e-10:
			return
		var hit := move_and_collide(motion)
		if hit == null:
			return
		motion = hit.get_remainder().slide(hit.get_normal())


## Where the player is holding a hand, in the world. Paws reach further than real hands do.
func _hand_target(index: int) -> Vector3:
	var head := head_position()
	return head + ((to_global(hand_poses[index].origin) - head) * arm_length).limit_length(max_reach)


func _average_velocity(delta: float) -> Vector3:
	_recent_velocities.append((global_position - _last_position) / delta)
	_last_position = global_position
	_push_samples += 1
	var wanted := maxi(1, roundi(push_memory / delta))
	while _recent_velocities.size() > wanted:
		_recent_velocities.pop_front()
	var total := Vector3.ZERO
	for sample in _recent_velocities:
		total += sample
	motion_velocity = total / wanted
	return motion_velocity
