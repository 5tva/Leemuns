class_name TailGrab
extends Node
## Tail grab. Hold E, or B on the right Quest controller, near a bar: his tail reaches out and wraps
## round it, and he hangs there with both hands free. He swings like a weight on a rope, and letting go
## throws him on with the speed he had. Holding the button early is fine, the tail catches the first bar
## that comes close enough.
##
## To build up a swing, push with W, A, S and D, or swing your arms along with it in a headset.
##
## This one node goes directly under the player, which needs:
##   velocity (Vector3)          read when the tail catches, set again when it lets go
##   movement_enabled (bool)     switched off while the tail holds him, so only the swing moves him
## and somewhere inside it the polished lemur. If the player also has `lemur`, `gravity`, `launch()`,
## `ticked(delta)` or `placed`, those are used too.
##
## Bars are StaticBody3D nodes in the group "tail_grabbable" with a cylinder or capsule shape.

signal grabbed(bar: Node3D)
signal let_go(velocity: Vector3)

enum { IDLE, REACHING, HOLDING }

## Settings worth trying while playing: [property, name, step, lowest, highest, what it does].
const DIALS := [
	[&"reach", "Tail reach", 0.05, 0.8, 1.25, "How near a bar has to be for the tail to catch it"],
	[&"hang_length", "Hang length", 0.05, 0.8, 1.05, "How far below the bar he hangs"],
	[&"swing_push", "Swing push", 0.5, 0.0, 8.0, "How strongly you can build up the swing yourself"],
	[&"swing_weight", "Swing weight", 0.05, 0.5, 1.5, "Lower swings slower and floatier"],
	[&"launch_boost", "Let-go boost", 0.05, 1.0, 2.0, "How much faster letting go throws him"],
	[&"top_speed", "Top swing speed", 0.5, 3.0, 9.0, "Faster than this, the tail slows him down"],
]

const GROUP := &"tail_grabbable"
## Bars thicker than this don't fit in his tail.
const THICKEST := 0.13
## Bars steeper than this (degrees from level) can't be held.
const STEEPEST := 50.0
## How far from the end of a bar the tail holds on.
const FROM_END := 0.15
## The tail holds the bar this far to his side, so the bar and the tail stay out of his face.
const ASIDE := 0.18
const FURTHEST_ASIDE := 0.35
## High on the way back the bar comes up this far in front of him, and should then be this far to one side.
const IN_FRONT := 0.65
const BESIDE := 0.24
## How fast the tail slides along the bar for that, in m/s.
const SLIDE := 0.8
## Seconds for the tail to get to the bar, to close round it, to open again, and to settle down.
const REACH_TIME := 0.13
const CURL_TIME := 0.16
const OPEN_TIME := 0.09
const SETTLE_TIME := 0.38
## A bar that was just let go of is only taken again when nothing else is near.
const FORGET_TIME := 0.5
## Letting go never throws him faster than this, unless he was already swinging faster.
const FASTEST_LAUNCH := 6.5
## When a bar won't come any nearer he takes it from further out, with just this much tail to hold on by.
const LAST_BIT := 0.09
## The player may move this far inside their own room before the tail follows them.
const LEEWAY := 0.25
## Hands moving this fast count as a full push, in m/s.
const ARM_SPEED := 1.6

## The switch for this ability. Turning it off lets go of any bar.
@export var enabled := true:
	set(value):
		enabled = value
		if not value and is_inside_tree():
			release(false)
@export var display_name := "Tail grab"
@export var reach := 1.2
@export var hang_length := 0.9
@export var swing_push := 3.0
@export var swing_weight := 1.0
@export var launch_boost := 1.8
@export var top_speed := 5.5

var state := IDLE
## The bar he is reaching for or holding.
var bar: Node3D
## How the swing is going: `swing.speed`, `swing.pull`.
var swing := TailSwing.new()

var _player: Node3D
var _skeleton: Skeleton3D
var _life: Node
var _fur: TailFur
var _path: TailPath

var _line := {}
var _spot := Vector3.ZERO  # the held point, in the bar's own space
var _hung := Vector3.ZERO  # where his weight hangs, in the world
var _grip_side := 0.0  # which side of his face the tail should pass, 0 when it doesn't matter
var _clock := 0.0
var _far := INF  # how far the bar was a step ago, while reaching for it
var _armed := true
var _last_bar: Node3D
var _since_let_go := 100.0
var _passing: RID  # the bar he can't bump into: the one he holds, or has just let go of
var _lines: Array[Dictionary] = []
var _lines_age := 100.0

var _shown := 0.0
var _curl := 0.0
var _shape := PackedVector3Array()
var _laid := PackedVector3Array()  # the tail as it was last drawn
var _left := PackedVector3Array()  # and as it was when it started to reach, if it was still on its way back
var _drawn_state := IDLE
var _drawn_line := {}
var _holds_tail := false

var _hands: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _hand_speeds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func _ready() -> void:
	process_priority = 110  # after LemurLife, so the tail has the last word
	process_physics_priority = 10
	_player = get_parent() as Node3D
	if _player.has_signal(&"ticked"):
		_player.connect(&"ticked", _step)
		set_physics_process(false)
	if _player.has_signal(&"placed"):
		_player.connect(&"placed", _on_placed)


func _exit_tree() -> void:
	if state == HOLDING:
		_free_player(swing.speed)
	state = IDLE
	_pass_through(RID())
	_give_tail_back()
	if _fur:
		_fur.remove()
		_fur = null


func _physics_process(delta: float) -> void:
	_step(delta)


## Is the tail holding a bar right now?
func is_holding() -> bool:
	return state == HOLDING


## Let go of the bar. With `thrown`, he flies on with the speed of the swing and a bit more.
func release(thrown := true) -> void:
	if state == HOLDING:
		_since_let_go = 0.0
		_last_bar = bar
		var speed := launch(swing.speed, launch_boost) if thrown else swing.speed
		_free_player(speed)
		let_go.emit(speed)
	state = IDLE


# ---------------------------------------------------------------- one step of movement

func _step(delta: float) -> void:
	if delta <= 0.0 or not _find_lemur():
		return
	var pressed := _button()
	if not pressed:
		_armed = true
	_since_let_go += delta
	_lines_age += delta
	_track_hands(delta)
	if _passing.is_valid() and state != HOLDING and _since_let_go > 0.35:
		_pass_through(RID())

	if state == IDLE and enabled and pressed and _armed and _player.get(&"movement_enabled") != false:
		if _find_bar():
			state = REACHING
			_clock = 0.0
			_far = INF
	if state == REACHING:
		_clock += delta
		var root := _root()
		if not pressed or not is_instance_valid(bar):
			state = IDLE
		else:
			_slide_along(root)
			var far := root.distance_to(_spot_in_world())
			var coming := (_far - far) / delta > 0.3
			_far = far
			if far > reach + 0.4 or _clock > 0.6:
				state = IDLE
			elif _clock >= REACH_TIME and far <= (reach + 0.06 if coming or _path.through > 0.0 else _furthest()):
				_catch()
	if state == HOLDING:
		if not is_instance_valid(bar) or not bar.is_inside_tree():
			release(false)
		elif not pressed:
			release()
		else:
			_swing_on(delta)


## The furthest away a bar can be for the end of his tail to still get round it.
func _furthest() -> float:
	return maxf(reach + 0.06, minf(reach + 0.15, _fur.cut.length * _drawn().basis.get_scale().x - LAST_BIT))


func _catch() -> void:
	state = HOLDING
	var spot := _spot_in_world()
	# His weight hangs a little beside the held point, which keeps the tail out of his face.
	var weight := _weight()
	_hung = weight + _aside(weight, spot)
	_tell_swing()
	swing.catch_at(_hung - spot, _player.get(&"velocity"))
	_player.set(&"movement_enabled", false)
	if bar is CollisionObject3D:
		_pass_through((bar as CollisionObject3D).get_rid())
	_buzz(0.5, 0.07)
	grabbed.emit(bar)


func _swing_on(delta: float) -> void:
	_tell_swing()
	var spot := _spot_in_world()

	# Someone walking around in their own room: follow gently, and only once they are well away.
	var weight := _weight()
	var drift := weight + _aside(weight, spot) - _hung
	if drift.length() > LEEWAY:
		_hung += drift.normalized() * (drift.length() - LEEWAY) * (1.0 - exp(-3.0 * delta))

	_mind_grip(weight, delta)
	spot = _spot_in_world()
	var place := _hung - spot
	var push := shape_push(_wish() * swing_push, place, swing.speed)
	var next := swing.step(place, push, delta)
	_hung += _carry(next - place)
	_player.set(&"velocity", swing.speed)
	if _hung.distance_to(_spot_in_world()) > swing.longest + 0.3:
		release(false)  # something is in the way and the tail can't hold on any longer


func _tell_swing() -> void:
	var from_player: Variant = _player.get(&"gravity")
	if not (from_player is float):
		from_player = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	swing.gravity = from_player * swing_weight
	swing.top_speed = top_speed
	swing.bar_way = (_line.shape as Node3D).global_basis.y.normalized()
	# He hangs lower from a thick branch, to keep it away from his head. But where the tail has to go
	# round his body to get to the bar, it needs some of that length itself.
	# That is only for high swings: under the bar his head would hit it.
	var spot := _spot_in_world()
	var hang := hang_length + maxf(_line.radius - 0.06, 0.0)
	var most := _path.room * _drawn().basis.get_scale().x - _root().distance_to(spot) + _hung.distance_to(spot)
	var shorter := 0.25 * smoothstep(20.0, 50.0, TailSwing.height_of(_hung - spot))
	swing.hang = clampf(most, hang - shorter, hang)


## Move the player, sliding along anything in the way. Returns how far he really went.
func _carry(motion: Vector3) -> Vector3:
	var before := _player.global_position
	var body := _player as PhysicsBody3D
	if body == null:
		_player.global_position += motion
		return motion
	for i in 4:
		var hit := body.move_and_collide(motion)
		if hit == null:
			break
		var out := hit.get_normal()
		swing.speed -= out * minf(swing.speed.dot(out), 0.0)
		motion = hit.get_remainder().slide(out)
		if motion.length_squared() < 1e-9:
			break
	return _player.global_position - before


func _free_player(speed: Vector3) -> void:
	if not is_instance_valid(_player):
		return
	_player.set(&"movement_enabled", true)
	if _player.has_method(&"launch"):
		_player.call(&"launch", speed)  # also keeps his hands from sticking to something right away
	else:
		_player.set(&"velocity", speed)


func _on_placed() -> void:
	# He was put somewhere else, so there is nothing to throw. The button has to be pressed again.
	if state == HOLDING:
		_player.set(&"movement_enabled", true)
		_player.set(&"velocity", Vector3.ZERO)
		let_go.emit(Vector3.ZERO)
	state = IDLE
	_armed = false
	_drawn_state = IDLE
	_give_tail_back()
	_pass_through(RID())


## Let him move through this bar, and no longer through the one before it.
func _pass_through(next: RID) -> void:
	if _player is PhysicsBody3D:
		var him := (_player as PhysicsBody3D).get_rid()
		if _passing.is_valid():
			PhysicsServer3D.body_remove_collision_exception(him, _passing)
		if next.is_valid():
			PhysicsServer3D.body_add_collision_exception(him, next)
	_passing = next


## The speed letting go gives him.
static func launch(speed: Vector3, boost: float) -> Vector3:
	var fast := speed.length()
	if fast < 0.01:
		return speed
	return speed * (clampf(fast * boost, fast, maxf(fast, FASTEST_LAUNCH)) / fast)


## A push only helps while he already swings that way, so holding it down builds up the swing by itself.
static func shape_push(wish: Vector3, place: Vector3, speed: Vector3) -> Vector3:
	var out := place.normalized()
	wish -= out * wish.dot(out)
	var strength := wish.length()
	if strength < 0.001:
		return Vector3.ZERO
	var along := smoothstep(-0.5, 0.3, speed.dot(wish / strength))
	return wish * along * (1.0 - smoothstep(48.0, 74.0, TailSwing.height_of(place)))


# ---------------------------------------------------------------- finding a bar

## Every bar in the room as a line: which shape, how long, how thick.
func _read_bars() -> void:
	_lines_age = 0.0
	_lines.clear()
	for node in get_tree().get_nodes_in_group(GROUP):
		for shape: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
			var half := 0.0
			var radius := 0.0
			if shape.shape is CylinderShape3D:
				half = shape.shape.height * 0.5
				radius = shape.shape.radius
			elif shape.shape is CapsuleShape3D:
				half = shape.shape.height * 0.5 - shape.shape.radius
				radius = shape.shape.radius
			else:
				continue
			if shape.disabled:
				continue
			var size := shape.global_basis.get_scale().abs()  # a mirrored shape has negative sizes
			_lines.append({"bar": node, "shape": shape, "half": half * size.y, "radius": radius * maxf(size.x, size.z)})


## Picks the best bar the tail can get to. It looks a moment ahead, so on a fast jump the next bar wins.
func _find_bar() -> bool:
	if _lines_age > 0.5:
		_read_bars()
	var root := _root()
	var speed: Vector3 = _player.get(&"velocity")
	var soon := root + speed * REACH_TIME
	var later := root + speed * 0.3 + Vector3.UP * 0.6
	var best := INF
	var found := {}
	for line in _lines:
		if not is_instance_valid(line.bar) or not is_instance_valid(line.shape):
			continue
		var frame := (line.shape as Node3D).global_transform
		var way := frame.basis.y.normalized()
		if line.radius > THICKEST or absf(way.y) > sin(deg_to_rad(STEEPEST)):
			continue
		var spot := _closest(frame.origin, way, line.half, soon)
		if spot.distance_to(soon) > _furthest() - 0.02 or root.distance_to(spot) > reach + 0.4:
			continue
		if spot.y < root.y - 0.1:
			continue  # he can't hang from something below him
		var score := spot.distance_to(later)
		if line.bar == _last_bar and _since_let_go < FORGET_TIME:
			score += 3.0
			if _since_let_go < 0.2:
				continue
		if score < best and _clear_way(root, spot, line):
			best = score
			found = line
	if found.is_empty():
		return false
	_line = found
	bar = found.bar
	_path.side = _pick_side(root)
	_slide_along(root)
	_path.start(_bar_way_in_skeleton())
	return true


func _closest(middle: Vector3, way: Vector3, half: float, to: Vector3) -> Vector3:
	var free := maxf(half - FROM_END, 0.0)
	return middle + way * clampf((to - middle).dot(way), -free, free)


## While the tail is still on its way, the point it goes for slides along the bar with him.
func _slide_along(root: Vector3) -> void:
	var frame := (_line.shape as Node3D).global_transform
	var facing := _facing()
	var aim := root + facing.x * ASIDE * _path.side
	_spot = bar.global_transform.affine_inverse() * _closest(frame.origin, frame.basis.y.normalized(), _line.half, aim)


func _spot_in_world() -> Vector3:
	return bar.global_transform * _spot


## His weight sits in the middle of his body, level with the start of his tail. It is what hangs under
## the bar, so turning round on the spot doesn't swing him about.
func _weight() -> Vector3:
	var middle := _joint("Chest")
	middle.y = _root().y
	return middle


## From his weight to the point that hangs under the bar: along the bar only, and never far. So he
## always hangs right below the bar, whichever way he faces.
func _aside(weight: Vector3, spot: Vector3) -> Vector3:
	var along := (_line.shape as Node3D).global_basis.y
	along.y = 0.0
	along = along.normalized()
	return along * clampf((spot - weight).dot(along), -FURTHEST_ASIDE, FURTHEST_ASIDE)


## He can look round while he swings. On the way back the bar comes up in front of him, and then the tail
## has to get to it past one side of his face. So the tail slides along the bar to where it won't cross
## his view. It only changes to his other side while the bar is still over his head. He himself isn't
## moved by any of this, and when he hangs still the tail stays where it is.
func _mind_grip(weight: Vector3, delta: float) -> void:
	_grip_side = 0.0
	var busy := smoothstep(1.3, 2.0, swing.speed_below(_hung - _spot_in_world()))
	var frame := (_line.shape as Node3D).global_transform
	var way := frame.basis.y.normalized()
	var along := Vector3(way.x, 0.0, way.z).normalized()
	var facing := _facing()
	var across := along.dot(facing.x)
	if busy <= 0.0 or absf(across) < 0.35:
		return  # hardly swinging, or he looks along the bar, so it never comes up in front of him
	var ahead := along.cross(Vector3.UP)
	ahead *= signf(ahead.dot(facing.z))
	var spot := _spot_in_world()
	var over := spot - _root()
	var high := smoothstep(1.5, 2.5, over.y / maxf(over.dot(facing.z), 0.01))
	var now := (spot - weight).dot(along)
	var turned := IN_FRONT * ahead.dot(facing.x)  # how far to his left the bar gets by itself
	var least := INF
	var slide := 0.0
	for side: float in [1.0, -1.0]:
		var same := side * _path.side > 0.0
		if not same and high <= 0.0:
			continue
		var short := maxf(BESIDE - side * (now * across + turned), 0.0)
		var need := side * short / across
		var cost := absf(need) + (0.0 if same else 0.12)
		if cost < least:
			least = cost
			slide = need
			_grip_side = side
	var most := SLIDE * delta * busy * (1.0 if _grip_side * _path.side > 0.0 else high)
	slide = clampf(clampf(now + slide, -FURTHEST_ASIDE, FURTHEST_ASIDE) - now, -most, most)
	var next := _closest(frame.origin, way, _line.half, spot + along * slide)
	_spot = bar.global_transform.affine_inverse() * next
	_hung += along * (next - spot).dot(along)


## The tail goes round his left side, like it lies at rest, unless that arm is up or the bar is on his right.
func _pick_side(root: Vector3) -> float:
	var facing := _facing()
	var frame := (_line.shape as Node3D).global_transform
	var spot := _closest(frame.origin, frame.basis.y.normalized(), _line.half, root)
	var over := (spot - root).dot(facing.x)
	if absf(over) > 0.12:
		return signf(over)
	var left := _joint("LeftHand").y - _joint("LeftUpperArm").y
	var right := _joint("RightHand").y - _joint("RightUpperArm").y
	return -1.0 if left > 0.1 and right < left - 0.2 else 1.0


## Nothing solid between his back and the bar?
func _clear_way(root: Vector3, spot: Vector3, line: Dictionary) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(root, spot)
	var skip: Array[RID] = []
	if _player is CollisionObject3D:
		skip.append((_player as CollisionObject3D).get_rid())
		ray.collision_mask = (_player as CollisionObject3D).collision_mask
	for part: CollisionObject3D in _player.find_children("*", "CollisionObject3D", true, false):
		skip.append(part.get_rid())
	ray.exclude = skip
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == line.bar


# ---------------------------------------------------------------- his body

## Finds the lemur the first time it is ready. True once there is a tail to work with.
func _find_lemur() -> bool:
	if is_instance_valid(_skeleton):
		return true
	var lemur: Variant = _player.get(&"lemur")
	var places: Array[Node] = []
	if lemur is Node:
		places.append(lemur)
	places.append(_player)
	for place in places:
		for skeleton: Skeleton3D in place.find_children("*", "Skeleton3D", true, false):
			if skeleton.find_bone("Tail1") >= 0 and skeleton.is_inside_tree():
				_skeleton = skeleton
				_fur = TailFur.new(skeleton)
				_path = TailPath.new(_fur)
				for near: Node in place.find_children("*", "", true, false):
					if &"move_tail" in near:
						_life = near
				return true
	return false


## The skeleton as it is drawn right now, between two physics steps if the game does that.
func _drawn() -> Transform3D:
	if _skeleton.is_physics_interpolated_and_enabled():
		return _skeleton.get_global_transform_interpolated()
	return _skeleton.global_transform


func _into() -> Transform3D:
	return _drawn().affine_inverse()


func _root() -> Vector3:
	return _drawn() * _fur.root().origin


func _joint(joint: String) -> Vector3:
	return _drawn() * _skeleton.get_bone_global_pose(_skeleton.find_bone(joint)).origin


## Which way his body faces, level: x is his left, z is ahead.
func _facing() -> Basis:
	var ahead := (_drawn().basis * _skeleton.get_bone_global_pose(_skeleton.find_bone("Hips")).basis).z
	ahead.y = 0.0
	if ahead.length_squared() < 0.0001:
		ahead = Vector3.BACK
	return Basis(Vector3.UP, atan2(ahead.x, ahead.z))


func _bar_way_in_skeleton() -> Vector3:
	return (_into().basis * (_line.shape as Node3D).global_basis.y).normalized()


# ---------------------------------------------------------------- the tail you see

func _process(delta: float) -> void:
	if not _find_lemur():
		return
	if state != _drawn_state or (state != IDLE and not is_same(_line, _drawn_line)):
		_change_over()
	match state:
		REACHING:
			_shown = minf(_shown + delta / REACH_TIME, 1.0)
			_curl = 0.0
		HOLDING:
			_shown = minf(_shown + delta / REACH_TIME * 1.5, 1.0)
			# Close to the bar there is more tail left to wind round it, and that takes longer.
			_curl = minf(_curl + delta / CURL_TIME / maxf((_fur.cut.length - _path.used) / 0.5, 1.0), 1.0)
		_:
			_curl = maxf(_curl - delta / OPEN_TIME, 0.0)
			_shown = maxf(_shown - delta / SETTLE_TIME, 0.0)
	if _shown <= 0.0:
		_give_tail_back()
		return
	_take_tail(_shown >= 1.0)

	# Where the tail should be. After letting go it stays on the bar for a blink while it opens, then
	# comes along with him in the shape it had.
	var into := _into()
	if is_instance_valid(bar) and bar.is_inside_tree() and is_instance_valid(_line.shape):
		var spot := into * _spot_in_world()
		var far := spot.distance_to(_fur.root().origin)
		if state != IDLE or (_curl > 0.0 and far > 0.7 and far < 1.3):
			if state == HOLDING:
				_mind_side(spot, delta)
				_path.mind_way(_bar_way_in_skeleton(), delta)
			var size := _drawn().basis.get_scale().x
			_shape = _path.hold(spot, _bar_way_in_skeleton(), _line.radius / size, ease(_curl, 0.6))
	if _shape.is_empty():
		return
	if _shown >= 1.0:
		_laid = _shape
	else:
		_laid = _between(_fur.own_shape() if _left.is_empty() else _left, _shape, _shown)
	_fur.lay(_laid)


## He starts to reach, or lets go. The tail always sets off from where it was last drawn, so it never
## jumps, however quickly he grabs the next bar.
func _change_over() -> void:
	if state != IDLE and not (state == HOLDING and _drawn_state == REACHING and is_same(_line, _drawn_line)):
		_left = _laid.duplicate() if _holds_tail else PackedVector3Array()
		_shown = 0.0
		_curl = 0.0
	elif state == IDLE:
		if _shown < 1.0 and _holds_tail:
			_shape = _laid.duplicate()
			_shown = 1.0
			_curl = 0.0
		_left.clear()
	_drawn_state = state
	_drawn_line = _line


## Part of the way from his own tail to the working one. Each piece turns, none changes length, and the
## tip trails behind the rest like the end of a whip.
func _between(own: PackedVector3Array, there: PackedVector3Array, amount: float) -> PackedVector3Array:
	const TRAIL := 0.55
	var points := PackedVector3Array()
	points.resize(own.size())
	var leaving := state == IDLE
	var at := own[0]
	points[0] = at
	var last := own.size() - 1
	_path.see_body()
	for k in last:
		var late := TRAIL * k / last
		var part := amount * (1.0 + TRAIL) - (TRAIL - late if leaving else late)
		part = smoothstep(0.0, 1.0, part)
		var bit := (own[k + 1] - own[k]).slerp(there[k + 1] - there[k], part)
		# On the way it goes past his head, never through it.
		var off := _path.off_head(at + bit, _fur.cut.thick[k]) * (4.0 * part * (1.0 - part))
		if off != Vector3.ZERO:
			bit = (bit + off).normalized() * bit.length()
		at += bit
		points[k + 1] = at
	return points


func _take_tail(whole: bool) -> void:
	_fur.show(true)
	_holds_tail = true
	if is_instance_valid(_life):
		_life.set(&"move_tail", not whole)


func _give_tail_back() -> void:
	if not _holds_tail:
		return
	_holds_tail = false
	_shape.clear()
	_left.clear()
	_shown = 0.0
	_curl = 0.0
	if _fur:
		_fur.show(false)
	if is_instance_valid(_life):
		_life.set(&"move_tail", true)


## He can turn round while he hangs, or hang with the bar beside him. The tail then changes sides, but
## only behind his back or over his head, never across his face.
func _mind_side(spot: Vector3, delta: float) -> void:
	var facing := _skeleton.get_bone_global_pose(_skeleton.find_bone("Hips")).basis.orthonormalized()
	var to := facing.inverse() * (spot - _fur.root().origin)  # x is to his left, z ahead
	var goal := _grip_side if _grip_side != 0.0 else clampf(to.x / 0.1, -1.0, 1.0)
	if to.z > 0.15 and to.y < to.z * 1.7:
		# Not across his face. But once the bar is low in front of him, it can pass under his chin.
		goal = 1.0 if _path.side >= 0.0 else -1.0
		if to.x * goal < -0.06 and TailPath.low_in_front(to) > 0.5:
			goal = -goal
	_path.side = move_toward(_path.side, goal, delta / 0.08)


# ---------------------------------------------------------------- buttons and hands

func _button() -> bool:
	if Input.is_physical_key_pressed(KEY_E):
		return true
	var right := XRServer.get_tracker(&"right_hand") as XRPositionalTracker
	if right == null:
		return false
	var held: Variant = right.get_input(&"by_button")
	return held is bool and held


## Which way the player wants to swing, from 0 to 1 strong, in the world.
func _wish() -> Vector3:
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
	if keys != Vector2.ZERO:
		var camera := get_viewport().get_camera_3d()
		var ahead := -camera.global_basis.z if camera else _facing().z
		ahead.y = 0.0
		if ahead.length_squared() < 0.0001:
			ahead = _facing().z
		ahead = ahead.normalized()
		return (ahead * keys.y + ahead.cross(Vector3.UP) * keys.x).limit_length(1.0)
	var arms := (_hand_speeds[0] + _hand_speeds[1]) * 0.5
	arms.y = 0.0
	var fast := arms.length()
	if fast < 0.3:
		return Vector3.ZERO
	return arms / fast * minf((fast - 0.3) / (ARM_SPEED - 0.3), 1.0)


## How fast the player's own hands move, leaving out the swing itself. Only in a headset.
func _track_hands(delta: float) -> void:
	var names: Array[StringName] = [&"left_hand", &"right_hand"]
	for i in 2:
		var hand := XRServer.get_tracker(names[i]) as XRPositionalTracker
		var pose: XRPose = null
		if hand:
			pose = hand.get_pose(&"grip") if hand.has_pose(&"grip") else hand.get_pose(&"default")
		if pose == null or not pose.has_tracking_data:
			_hands[i] = Vector3.INF
			_hand_speeds[i] = Vector3.ZERO
			continue
		var at := pose.transform.origin
		if _hands[i] != Vector3.INF:
			var speed := XRServer.world_origin.basis * ((at - _hands[i]) / delta)
			_hand_speeds[i] = _hand_speeds[i].lerp(speed.limit_length(4.0), 1.0 - exp(-14.0 * delta))
		_hands[i] = at


func _buzz(strength: float, seconds: float) -> void:
	var headset := XRServer.primary_interface
	if headset and headset.is_initialized():
		headset.trigger_haptic_pulse("haptic", &"right_hand", 0.0, strength, seconds, 0.0)
