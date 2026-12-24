class_name PretendHands
extends RefCounted
## Swings a pair of arms for someone without a headset: a keyboard player or a test player.
##
## Nothing here moves the body. It only decides where two hands are held, with the reach and
## the pace of a real person's arms, and LemurBody does the rest exactly as it does for a
## headset. So what is easy, hard or impossible here is close to what it is in VR.
##
## Hands take turns. One is planted and pulls the world past while the other swings through
## the air to the next good hold: the ground, the top of a ledge, a trunk he can get his arms
## around, or the next bit of a wall he runs along. A plain wall he can only hang on to.

## A person's arm in metres, shoulder to palm, and where the right shoulder is from the eyes.
const ARM := 0.6
const SHOULDER := Vector3(0.18, -0.2, 0.0)
## How fast a planted hand pulls, in m/s: at a normal pace, and flat out.
const RUN_SPEED: Array[float] = [3.1, 4.3]
const CLIMB_SPEED: Array[float] = [2.4, 3.3]
## The fastest a hand goes in a shove: a normal one, and all out.
const SHOVE_SPEED: Array[float] = [4.0, 7.0]
## How quickly an arm gets up to speed, in m/s per second.
const SWIFTNESS: Array[float] = [28.0, 42.0]

# Sizes below are for arms of length 1 and grow with the lemur's own.
## Half a running stride, and how high the head rides above the hands.
const STRIDE := 0.42
const RIDE := 0.6
## Hands go this far apart, to each side of the head.
const SPREAD := 0.2
## How far up a climbing hand reaches and how far down it pulls, from the height of the head.
const CLIMB_UP := 0.25
const CLIMB_DOWN := 0.5
## How far a climber keeps their face from the wall.
const WALL_GAP := 0.2
## How far above the head a ledge can be and still be grabbed.
const LEDGE_UP := 0.37

## A shove pressed a moment too early still happens once there is something to push on.
const EARLY := 0.18
const STEEP := LemurBody.GROUND_STEEPNESS
const PAW := LemurHand.RADIUS
## Running along a wall, he goes up no more than this share of his speed, so that it doesn't
## knock him off.
const RUN_RISE := 0.22
## Further from the wall than this, in metres, his arms no longer push well enough to run on.
const RUN_GAP := LemurBody.NEAREST + LemurBody.RUN_ROOM
## Where to take hold of a trunk, first and then climbing: shares of CLIMB_UP, best first.
const HUG_FIRST: Array[float] = [0.1, 0.55, -0.35]
const HUG_NEXT: Array[float] = [1.0, 0.55, 0.1, -0.35]

## What to do about something steep: climb it like a slope, get his arms around it and climb
## it, run along it, or hang on to it.
enum Wall { NONE, CLIMB, HUG, RUN, HANG }
## The lowest the head can go above the ground, sitting on it.
const LOWEST := LemurBody.BODY_LENGTH + 0.015


## A place for a paw: the middle of the paw when it rests there, in the world.
class Hold:
	var at: Vector3
	var normal: Vector3
	var on_wall: bool

	func _init(hit: Dictionary) -> void:
		normal = hit.normal
		at = hit.position + normal * LemurHand.RADIUS
		on_wall = normal.y < LemurBody.GROUND_STEEPNESS


var body: LemurBody
## Which way to go, level and in world directions. Zero is standing still.
var want := Vector3.ZERO
## Where the eyes look, in world directions.
var look := Vector3.FORWARD
## Swinging as hard as they can.
var all_out := false
## Hands off everything, to sit down or slide.
var lifted := false
## Shoves off again from every new surface in reach, for as long as this is on.
var leaping := false

## Where each hand is planted. Null while it is in the air.
var _holds: Array[Hold] = [null, null]
## Where each hand is held now, from the head, in world directions.
var _held: Array[Vector3] = [Vector3(-0.2, -0.3, -0.3), Vector3(0.2, -0.3, -0.3)]
## The hand whose turn is next.
var _next := 0
## The speed the planted hand is giving the body.
var _pace := Vector3.ZERO
var _pulling_for := 0.0
## How far a hand that is stuck to a wall has been moved to get it loose.
var _drag := Vector3.ZERO
var _off_for := 0.0

## Seconds into a shove, or below zero when there is none.
var _shoved_for := -1.0
var _shove_queued := 0.0
var _thrust := Vector3.UP
## The surface he just shoved off, which he leaves alone for a moment.
var _left := Plane()
var _left_for := 0.0

## How high his head was when he started to run along a wall.
var _run_height := 0.0

# What is around him, looked up once every step.
var _plan := Wall.NONE
## Which way his chest faces. His shoulders turn with it.
var _chest := Basis.IDENTITY
var _s := 1.0
var _head := Vector3.ZERO
var _way := Vector3.FORWARD
var _wall := Vector3.ZERO
var _wall_right := Vector3.RIGHT
var _wall_height := 0.0
var _wall_is_left := false
var _gap := 0.0
var _ground := -INF
var _ground_normal := Vector3.UP
var _ceiling := INF
var _ducking := false
var _ray := PhysicsRayQueryParameters3D.new()


func _init(for_body: LemurBody) -> void:
	body = for_body
	_ray.collision_mask = LemurBody.WORLD


## Pushes off with both hands as soon as there is something in reach to push on.
func shove() -> void:
	_shove_queued = EARLY


func is_shoving() -> bool:
	return _shoved_for >= 0.0


## Holds the hands for one step. Call it before the body's own tick().
func step(delta: float) -> void:
	_s = body.arm_length
	_head = body.head_position()
	_shove_queued -= delta
	_left_for -= delta
	if not body.movement_enabled:
		_dangle(delta)
		return
	if not is_shoving() and (leaping or _shove_queued > 0.0):
		_start_shove(delta)
	if is_shoving():
		_swing_shove(delta)
	elif lifted:
		_loosen(Vector3(0.24, -0.22, -0.3), 12.0, delta)
	else:
		_look_around()
		if _should_stand() or _should_turn_back():
			_stand(delta)
		elif _should_hang():
			_hang(delta)
		else:
			_go(delta)


func reset() -> void:
	_shoved_for = -1.0
	_shove_queued = 0.0
	_left_for = 0.0
	_wall = Vector3.ZERO
	_plan = Wall.NONE
	_chest = _level()
	_pace = Vector3.ZERO
	_head = body.head_position()
	_s = body.arm_length
	for i in 2:
		_holds[i] = null
		_hold(i, _level() * Vector3(0.24 * _side(i), -0.42, -0.3) * _s)


# --- Going somewhere ---------------------------------------------------------------------

func _go(delta: float) -> void:
	var puller := _puller()
	var hand := 1 - puller if puller >= 0 else _next
	var found: Array[Hold] = [null, null]
	for i in 2:
		if i != puller:
			found[i] = _find_hold(i)
	if puller < 0 and (found[hand] == null or not _is_there(hand, found[hand])) and found[1 - hand]:
		hand = 1 - hand
	var ready := found[hand] != null and _is_there(hand, found[hand]) \
			and not _is_rushing(found[hand]) and not _is_rising(found[hand])
	var hurry := found[hand] != null and (puller < 0 or _is_way_up(_holds[puller], found[hand]))
	if puller >= 0 and (_is_spent(puller) or ready and hurry):
		_let_go(puller)
		_next = 1 - puller
		puller = -1
	if puller < 0 and ready:
		_plant(hand, found[hand])
		puller = hand

	var left := 0.0
	if puller >= 0:
		var hold := _holds[puller]
		_pace = _pace.move_toward(_wall_pace(hold) if hold.on_wall else _run_pace(hold, found[1 - puller]),
				SWIFTNESS[int(all_out)] * _s * delta)
		_pull(puller, delta)
		if not hurry and not hold.on_wall:
			left = ((hold.at - _head).dot(_way) + _stride()) / maxf(1.0, _pace.length())
	for i in 2:
		if i != puller:
			_reach(i, found[i], left, delta)


## The planted hand, or -1. Of two resting hands, the one further ahead pulls first.
func _puller() -> int:
	if _holds[0] and _holds[1]:
		_let_go(0 if _holds[0].at.dot(_way) < _holds[1].at.dot(_way) else 1)
		_pulling_for = 0.0
	return 0 if _holds[0] else (1 if _holds[1] else -1)


## True if the next hold is a way up from this one, so there is no point in pulling on here.
func _is_way_up(from: Hold, to: Hold) -> bool:
	return to.on_wall != from.on_wall or not to.on_wall and to.at.y > from.at.y + 0.12


## True once a planted hand has no more to give.
func _is_spent(i: int) -> bool:
	var hold := _holds[i]
	var offset := hold.at - _head
	if _off_for > 0.1 or _pulling_for > 1.0 or _pulling_for > 0.1 and not _in_reach(i, offset):
		return true
	if _off_for > 0.0 and _is_rushing(hold):
		return true
	if not hold.on_wall:
		# Right in front of a wall it holds him up until the other hand has got the ledge.
		return offset.dot(_way) < -_stride() and (_wall == Vector3.ZERO or _gap > 0.3 * _s)
	return _plan == Wall.NONE or offset.dot(_wall_way()) < -(STRIDE if _plan == Wall.RUN else CLIMB_DOWN) * _s


## Skipping uphill, each light tap throws the body on faster than the arms go. Then he keeps
## his hands to himself until gravity has slowed him down.
func _is_rushing(hold: Hold) -> bool:
	if hold.on_wall or _ground_normal.y > 0.97 or body.velocity.y < 0.3:
		return false
	return body.velocity.length() > (RUN_SPEED[int(all_out)] * _s * 1.3 if want.length() > 0.1 else 1.0)


## True while he is on his way up fast enough already. Touching the ground now would only throw
## him higher than he needs, over the top of a ledge for one.
func _is_rising(hold: Hold) -> bool:
	if hold.on_wall:
		return body.velocity.y > (RUN_SPEED[int(all_out)] * RUN_RISE if _plan == Wall.RUN else CLIMB_SPEED[int(all_out)]) * _s * 1.1
	var lifting := body.velocity.dot(hold.normal)
	return lifting > 0.4 and lifting * lifting > 2.0 * body.gravity * maxf(0.0, _riding_height(hold) - _head.y)


func _plant(i: int, hold: Hold) -> void:
	_holds[i] = hold
	_pulling_for = 0.0
	_off_for = 0.0
	var paw := body.hands[i]
	paw.active = true
	paw.teleport(hold.at + hold.normal * 0.03)
	# Land at the speed the body already has, as far as an arm can.
	_pace = body.velocity
	if hold.on_wall or _pace.dot(hold.normal) < 0.0:
		_pace = _pace.slide(hold.normal)
	_pace = _pace.limit_length(RUN_SPEED[int(all_out)] * _s * 1.25)


func _let_go(i: int) -> void:
	_holds[i] = null
	body.hands[i].active = false


## Moves the body at `_pace` by holding a planted hand a little behind where it rests.
func _pull(i: int, delta: float) -> void:
	var hold := _holds[i]
	var paw := body.hands[i]
	var press := 0.0
	if _pulling_for == 0.0:
		press = 0.01
	elif paw.touching:
		hold.at = paw.position
		_off_for = 0.0
	else:
		_off_for += delta
		if hold.on_wall:
			press = 0.003
	_pulling_for += delta
	var way := _pace * delta
	if hold.on_wall and paw.on_wall and paw.stuck:
		_drag += way
		way = _drag
	else:
		_drag = Vector3.ZERO
	_hold(i, hold.at - hold.normal * press - _head - way)


## Swings a free hand to its next hold in an arc, so that it gets there in time.
func _reach(i: int, hold: Hold, time_left: float, delta: float) -> void:
	body.hands[i].active = false
	var fastest := RUN_SPEED[int(all_out)] * _s * 1.8
	if hold == null:
		# Nothing to hold yet: arms out in front, and down when falling.
		var down := -0.45 - 0.25 * clampf(-body.velocity.y / 3.0, 0.0, 1.0)
		var ready := (_level() * Vector3(SPREAD * _side(i), down, 0) + _way * 0.25) * _s
		_hold(i, _held[i].move_toward(ready, fastest * 0.6 * delta))
		return
	var goal := hold.at - _head
	var across := (goal - _held[i]).slide(hold.normal).length()
	goal += hold.normal * minf(0.15 * _s, across * 0.45)
	var speed := clampf(_held[i].distance_to(goal) / maxf(time_left, 0.01), 1.5, fastest)
	# Go up first when there is an edge in between.
	if _cast(_head + _held[i], _head + goal):
		goal = _held[i] + (Vector3.UP if not hold.on_wall else hold.normal) * 0.3
		speed = fastest
	_hold(i, _held[i].move_toward(goal, speed * delta))


func _is_there(i: int, hold: Hold) -> bool:
	return _held[i].distance_to(hold.at - _head) < 0.1


## The speed to run at: along the ground, and up or down to where the head should ride.
func _run_pace(hold: Hold, next: Hold) -> Vector3:
	var top := RUN_SPEED[int(all_out)] * _s
	var rise := _riding_height(hold, next) - _head.y
	# Hands can only push. So rise no faster than gravity can stop, and sink slowly enough
	# to keep a grip on the ground.
	var up := maxf(rise * 12.0, -0.1)
	if rise > 0.0:
		up = minf(minf(up, top), sqrt(2.0 * body.gravity * rise) / body.launch_multiplier)
		# Landing faster than he can run, he slows down first. Bouncing on would only add speed.
		if _ground_normal.y > 0.97 and Vector2(body.velocity.x, body.velocity.z).length() > top * 1.3:
			up = 0.0
	var along := sqrt(maxf(top * top - up * up, top * top * 0.1)) * minf(1.0, want.length())
	return _way.slide(_ground_normal).normalized() * along + Vector3.UP * up


## How high the head should be: above the ground, any step up ahead, and under any roof.
func _riding_height(hold: Hold = null, next: Hold = null) -> float:
	var ride := maxf(RIDE * _s, 0.55) + PAW
	var ground := _ground
	var height := _ground + ride
	var ahead := _floor_below(_head + _way * 0.25, 1.05 * _s)
	if ahead and ahead.position.y > _slope_at(ahead.position) + 0.05:
		height = maxf(height, ahead.position.y + ride - 0.08)
	var near := _head + _way * 0.2
	for other: Hold in [hold, next]:
		if other == null or other.on_wall or hold and other.at.y > hold.at.y + 0.5:
			continue
		# How high its surface is just ahead of the head: all of a step, or the foot of a slope.
		var away := near - other.at
		var top := other.at.y - PAW - maxf(0.0, (other.normal.x * away.x + other.normal.z * away.z) / other.normal.y)
		if top > _slope_at(near) + 0.08:
			height = maxf(height, top + LOWEST + 0.08)
			ground = maxf(ground, top)
	return maxf(minf(height, _ceiling - LemurBody.HEAD_RADIUS - 0.05), ground + LOWEST)


## How high the ground under the head would be at another spot, if it went on just as steep.
func _slope_at(spot: Vector3) -> float:
	var away := spot - _head
	return _ground - (_ground_normal.x * away.x + _ground_normal.z * away.z) / _ground_normal.y


## Up what he climbs, or along what he runs along.
func _wall_way() -> Vector3:
	if _plan == Wall.RUN:
		return Vector3(_way.x, 0, _way.z).slide(Vector3(_wall.x, 0, _wall.z).normalized()).normalized()
	return Vector3.UP.slide(_wall).normalized()


func _wall_pace(hold: Hold) -> Vector3:
	if _plan == Wall.RUN:
		# He keeps the height he started at, or runs up the wall when he looks up.
		var top := RUN_SPEED[int(all_out)] * _s * minf(1.0, want.length())
		var up := clampf((_run_height - _head.y) * 6.0, -0.3 * top, RUN_RISE * top)
		if look.y > 0.35:
			up = look.y * top
		return (_wall_way() * sqrt(maxf(0.0, top * top - up * up)) + Vector3.UP * up).slide(hold.normal)
	# With his arms around a trunk, he can also pull himself closer to it.
	var closer := clampf((WALL_GAP * _s - _gap) * 4.0, -0.5, 0.0)
	return (_wall_way() * CLIMB_SPEED[int(all_out)] * _s + _wall * closer).slide(hold.normal)


func _stride() -> float:
	var ride := maxf(RIDE * _s, 0.55) + SHOULDER.y * _s
	return minf(STRIDE * _s, 0.97 * sqrt(maxf(0.01, ARM * ARM * _s * _s - ride * ride)))


# --- Finding holds -----------------------------------------------------------------------

func _look_around() -> void:
	_way = want.normalized()
	if want.length() < 0.1:
		var gliding := Vector3(body.velocity.x, 0, body.velocity.z)
		_way = gliding.normalized() if gliding.length() > 0.3 else -_level().z
	var under := _floor_below(_head, 1.05 * _s)
	_ground = under.position.y if under else -INF
	_ground_normal = under.normal if under else Vector3.UP
	_look_up()
	_look_for_wall()
	_plan_for_wall()
	var facing := _level()
	if _plan != Wall.NONE:
		# He turns his chest to the wall, and halfway to it when he runs along it.
		var ahead := -Vector3(_wall.x, 0, _wall.z).normalized()
		facing = Basis.looking_at((ahead + _wall_way() if _plan == Wall.RUN else ahead).normalized())
	_chest = _chest.slerp(facing, 0.2).orthonormalized()


## Finds the lowest roof over the next metre or so.
func _look_up() -> void:
	_ceiling = INF
	if _ground == -INF:
		return
	var low := Vector3(_head.x, minf(_head.y, _ground + LOWEST), _head.z)
	for far: float in [0.0, 0.25, 0.5, 0.8, 1.2]:
		var at := low + _way * far
		if far > 0.0 and _cast(low, at):
			return
		var roof := _cast(at, at + Vector3.UP * 0.6 * _s)
		if roof:
			_ceiling = minf(_ceiling, roof.position.y)


## Looks for something steep in the way, or beside him when he is in the air. What he already
## hangs on to stays there when he doesn't steer.
func _look_for_wall() -> void:
	var was := _wall
	_wall = Vector3.ZERO
	_ducking = false
	var steering := want.length() > 0.1
	if not steering and not (_holds[0] and _holds[0].on_wall or _holds[1] and _holds[1].on_wall):
		return
	var in_air := _ground == -INF
	var directions: Array[Vector3] = []
	if was != Vector3.ZERO:
		directions.append(-was)
	if steering:
		directions.append(_way)
	if in_air and steering:
		for turned: float in [0.8, -0.8, 1.57, -1.57]:
			directions.append(_way.rotated(Vector3.UP, turned))
	for direction in directions:
		for height: float in [0.0, -0.3 * _s]:
			var from := _head + Vector3.UP * height
			var hit := _cast(from, from + direction * (0.85 if was else 0.72) * _s)
			if hit.is_empty() or absf(hit.normal.y) > STEEP:
				continue
			if steering and -_way.dot(hit.normal) < (-0.25 if in_air else 0.4):
				continue
			if not in_air and look.y < 0.35 and _can_duck(hit.position):
				_ducking = true
				return
			_wall = hit.normal if was == Vector3.ZERO else was.lerp(hit.normal, 0.35).normalized()
			_wall_height = hit.position.y
			_wall_is_left = _just_left(hit)
			_gap = (_head - hit.position).dot(hit.normal)
			var right := Vector3.UP.cross(_wall).normalized()
			if absf(right.dot(_right())) > 0.3 or absf(right.dot(_wall_right)) < 0.5:
				_wall_right = right * signf(right.dot(_right()) + 0.001)
			else:
				_wall_right = right * signf(right.dot(_wall_right))
			return


func _plan_for_wall() -> void:
	var before := _plan
	_plan = Wall.NONE
	# From a wall he has just shoved off he only takes the ledge.
	if _wall == Vector3.ZERO or _wall_is_left:
		return
	var in_air := _ground == -INF
	var into := -want.normalized().dot(Vector3(_wall.x, 0, _wall.z).normalized()) if want.length() > 0.1 else 1.0
	if body.wallness(_wall) < 0.25 or body.wall_kick < 0.05 and body.wall_stick > 0.0:
		_plan = Wall.CLIMB
	elif (in_air or _gap < 0.4 * _s) and _can_hug():
		_plan = Wall.HUG
	elif in_air and into < 0.75:
		_plan = Wall.RUN
		if before != Wall.RUN or _holds[0] == null and _holds[1] == null and body.velocity.y > 0.0:
			_run_height = _head.y
	elif in_air or _gap < 0.28 * _s and into > 0.85:
		_plan = Wall.HANG


func _can_hug() -> bool:
	var left := _hug_hold(LemurBody.LEFT, HUG_FIRST)
	var right := _hug_hold(LemurBody.RIGHT, HUG_FIRST)
	return left != null and right != null \
			and LemurHand.squeeze_between(left.at, left.normal, right.at, right.normal) > 0.6


## True if there is room to crawl under what is in the way.
func _can_duck(in_the_way: Vector3) -> bool:
	var low := Vector3(_head.x, _ground + LOWEST - 0.1, _head.z)
	var past := low + _way * (Vector2(in_the_way.x - _head.x, in_the_way.z - _head.z).length() + 0.3)
	if _cast(low, past):
		return false
	var roof := _cast(past, past + Vector3.UP * 2.0)
	return not roof.is_empty() and roof.position.y - _ground > LOWEST + LemurBody.HEAD_RADIUS


func _find_hold(i: int) -> Hold:
	var hold: Hold = null
	if _plan == Wall.RUN:
		return _run_hold(i)
	if _wall != Vector3.ZERO:
		hold = _ledge_hold(i)
	if hold == null and _plan == Wall.HUG:
		hold = _hug_hold(i, HUG_NEXT)
	elif hold == null and _plan == Wall.CLIMB:
		hold = _slope_hold(i)
	return hold if hold else _ground_hold(i)


## Looks for something flat enough to stand on, a stride ahead or as far as there is room.
func _ground_hold(i: int) -> Hold:
	var side := _way.cross(Vector3.UP) * _side(i) * SPREAD * _s
	var above := 0.0 if _ducking else _free_above(LEDGE_UP * _s)
	var best: Hold = null
	# On a narrow beam the hands go one in front of the other.
	for squeeze: float in [1.0, 0.45, 0.0]:
		var hold := _ground_hold_beside(i, side * squeeze, above)
		if hold and (best == null or hold.at.y > best.at.y + 0.15):
			best = hold
	return best


func _ground_hold_beside(i: int, side: Vector3, above: float) -> Hold:
	for height: float in [above, 0.0, -0.3 * _s]:
		var from := _head + side + Vector3.UP * height
		if _cast(_head + Vector3.UP * height, from):
			from = _head + Vector3.UP * height
		for far: float in [1.0, 0.7, 0.4]:
			var over := from + _way * _stride() * far
			if _cast(from, over):
				continue
			var hit := _cast(over, over + Vector3.DOWN * (0.85 * _s + height))
			if hit and hit.normal.y > STEEP and not _just_left(hit):
				var hold := Hold.new(hit)
				if _in_reach(i, hold.at - _head):
					return hold
	return null


## The top of what is in the way, if a hand can get over its edge.
func _ledge_hold(i: int) -> Hold:
	var back := -Vector3(_wall.x, 0, _wall.z).normalized()
	var above := _free_above(LEDGE_UP * _s)
	var over := _head + Vector3.UP * above
	for squeeze: float in [1.0, 0.45, 0.0]:
		var from := over + _wall_right * _side(i) * SPREAD * _s * squeeze
		for deep: float in [0.12, 0.28]:
			var past := from + back * (_gap + deep)
			if _cast(over, past):
				continue
			# Lower than that is the ground behind it, not its top.
			var hit := _cast(past, Vector3(past.x, _wall_height - 0.02, past.z))
			if hit and hit.normal.y > STEEP and not _just_left(hit):
				var hold := Hold.new(hit)
				if _in_reach(i, hold.at - _head):
					return hold
	return null


## The next place up a steep slope.
func _slope_hold(i: int) -> Hold:
	for far: float in [1.0, 0.55, 0.1, -0.35]:
		var from := _head + _wall_way() * CLIMB_UP * _s * far
		if _cast(_head, from):
			continue
		var hold := _hold_towards(i, from + _wall_right * _side(i) * SPREAD * _s, -_wall * 0.75 * _s)
		if hold:
			return hold
	return null


## A place on a trunk, as squarely on this side of it as the arm reaches. `heights` are where
## to look, best first, as shares of how far up a climbing hand reaches.
func _hug_hold(i: int, heights: Array[float]) -> Hold:
	var ahead := -Vector3(_wall.x, 0, _wall.z).normalized()
	var out := _wall_right * _side(i)
	for far in heights:
		var up := Vector3.UP * CLIMB_UP * _s * far
		if far > 0.0 and _cast(_head, _head + up):
			continue
		var best: Hold = null
		var squarest := 0.7
		for deep: float in [0.1, 0.17, 0.27, 0.38, 0.5]:
			# Feel for it from outside in.
			var hold := _hold_towards(i, _head + up + ahead * (_gap + deep) + out * 0.75 * _s, -out * 0.75 * _s)
			if hold and hold.normal.dot(out) > squarest:
				best = hold
				squarest = hold.normal.dot(out)
		if best:
			return best
	return null


## The next place along the wall he runs along.
func _run_hold(i: int) -> Hold:
	if _gap > RUN_GAP:
		return null
	for far: float in [1.0, 0.7, 0.4, 0.1]:
		var from := _head + _wall_way() * STRIDE * _s * far + Vector3.DOWN * 0.08 * _s
		if _cast(_head, from):
			continue
		var hold := _hold_towards(i, from, -_wall * 0.75 * _s)
		if hold:
			return hold
	return null


## A place beside his head to hang on to, on whatever he faces.
func _hang_hold(i: int) -> Hold:
	if _plan == Wall.HUG:
		return _hug_hold(i, HUG_FIRST)
	for squeeze: float in [1.1, 0.5, 0.0]:
		var from := _head + _wall_right * _side(i) * SPREAD * _s * squeeze + Vector3.DOWN * 0.06
		if _cast(_head, from):
			continue
		var hold := _hold_towards(i, from, -_wall * 0.75 * _s)
		if hold:
			return hold
	return null


func _hold_towards(i: int, from: Vector3, way: Vector3) -> Hold:
	var hit := _cast(from, from + way)
	if hit.is_empty() or absf(hit.normal.y) > STEEP or _just_left(hit):
		return null
	var hold := Hold.new(hit)
	return hold if _in_reach(i, hold.at - _head) else null


func _just_left(hit: Dictionary) -> bool:
	return _left_for > 0.0 and absf(_left.distance_to(hit.position)) < 0.15 \
			and _left.normal.dot(hit.normal) > 0.5


# --- Standing, sitting and hanging -------------------------------------------------------

## On the ground he stands when he isn't steering, or when a wall is in the way.
func _should_stand() -> bool:
	if _ground == -INF:
		return false
	if want.length() < 0.1:
		return body.motion_velocity.length() < 0.7
	return _plan == Wall.HANG and not _sees_ledge()


## On a wall he hangs still, unless there is a ledge in reach to climb on to. On a trunk he
## first gets hold with both hands, and climbs as soon as he steers.
func _should_hang() -> bool:
	if _plan != Wall.HANG and _plan != Wall.HUG:
		return false
	if want.length() < 0.1:
		return true
	if _plan == Wall.HUG and LemurHand.squeeze(body.hands[0], body.hands[1]) > 0.5:
		return false
	return not _sees_ledge()


func _sees_ledge() -> bool:
	return _ledge_hold(LemurBody.LEFT) != null or _ledge_hold(LemurBody.RIGHT) != null


## Holds on with both hands, and keeps them still.
func _hang(delta: float) -> void:
	_pace = Vector3.ZERO
	# Coming in, he lets his arms fold first. Going up, he waits for the top of the jump.
	var ready := body.velocity.y < 0.6 and (_gap < 0.28 * _s or body.velocity.dot(_wall) > -0.3)
	var spots: Array[Hold] = [_hang_hold(0), _hang_hold(1)]
	var there: Array[bool] = [false, false]
	for i in 2:
		if _holds[i] and (not _holds[i].on_wall or _is_spent(i)):
			_let_go(i)
		there[i] = _holds[i] != null or spots[i] != null and _is_there(i, spots[i])
	for i in 2:
		# Arms around a trunk only hold when both do.
		if _holds[i] == null and ready and there[i] and (there[1 - i] or _plan != Wall.HUG):
			_plant(i, spots[i])
			_pace = Vector3.ZERO
		if _holds[i]:
			_pull(i, delta)
			# He can hang as long as he likes.
			_pulling_for = minf(_pulling_for, 0.5)
		else:
			_reach(i, spots[i], 0.05, delta)


## Rests on both hands, stepping them along when the body has turned or drifted.
## Steering against the way he runs, he has to stop first.
func _should_turn_back() -> bool:
	return _ground != -INF and _ground_normal.y > STEEP and want.length() > 0.1 \
			and body.velocity.slide(_ground_normal).dot(want.normalized()) < -1.0


func _stand(delta: float) -> void:
	_way = -_level().z
	var ahead := 0.1 * _s if _wall == Vector3.ZERO else minf(0.1 * _s, _gap - PAW - 0.04)
	_wall = Vector3.ZERO
	_plan = Wall.NONE
	_chest = _chest.slerp(_level(), 0.2).orthonormalized()
	var rise := clampf((_riding_height() - _head.y) * 8.0, -0.4, 0.8)
	_pace = _pace.move_toward(Vector3.UP * rise, SWIFTNESS[0] * delta)
	for i in 2:
		var spot := _standing_hold(i, ahead)
		if _holds[i] and _holds[1 - i] and spot and _holds[i].at.distance_to(spot.at) > 0.22 * _s:
			_let_go(i)
		if _holds[i] == null and spot and _is_there(i, spot):
			var pace := _pace
			_plant(i, spot)
			_pace = pace
		if _holds[i]:
			_pull(i, delta)
			_pulling_for = maxf(_pulling_for, delta)
		else:
			_reach(i, spot, 0.12, delta)


func _standing_hold(i: int, ahead: float) -> Hold:
	for squeeze: float in [1.0, 0.5, 0.1]:
		var place := _level() * Vector3(SPREAD * 1.1 * _side(i) * squeeze * _s, 0, -ahead)
		if _cast(_head, _head + place):
			continue
		var ground := _floor_below(_head + place, 0.95 * _s)
		if ground:
			return Hold.new(ground)
	return null


## Loose arms, while an ability has hold of the body.
func _dangle(delta: float) -> void:
	_shoved_for = -1.0
	_loosen(Vector3(0.25, -0.45, -0.22) , 9.0, delta, (body.motion_velocity * -0.04).limit_length(0.2))


func _loosen(place: Vector3, quickly: float, delta: float, swing := Vector3.ZERO) -> void:
	_wall = Vector3.ZERO
	_plan = Wall.NONE
	_chest = _level()
	for i in 2:
		_let_go(i)
		var loose := _level() * (place * Vector3(_side(i), 1, 1)) * _s + swing
		_hold(i, _held[i].lerp(loose, 1.0 - exp(-quickly * delta)))


# --- Shoving off -------------------------------------------------------------------------

func _start_shove(delta: float) -> void:
	var surface := _surface_to_shove()
	if surface.is_empty():
		return
	var normal: Vector3 = surface.normal
	# Coming in towards a wall, let the arms fold first. That makes for a longer push.
	var gap := (_head - (surface.position as Vector3)).dot(normal)
	if normal.y < STEEP and gap > 0.36 * _s and body.velocity.dot(normal) < -0.5 and (leaping or _shove_queued > delta):
		return
	_thrust = _aim_shove(normal)
	if normal.y < STEEP:
		# Both arms have to reach the wall, so he turns his chest to it.
		_chest = Basis.looking_at(-Vector3(normal.x, 0, normal.z).normalized())
	var across := normal.cross(_thrust)
	if across.length() < 0.1:
		across = _chest.x.slide(normal)
	across = across.normalized() * SPREAD * 0.8 * _s
	if across.dot(_chest.x) < 0.0:
		across = -across
	for i in 2:
		var over: Vector3 = surface.position + across * _side(i)
		var hit := _cast(over + normal * 0.3, over - normal * 0.3)
		_holds[i] = Hold.new(hit if hit else surface)
		body.hands[i].active = true
		# The palms are already there when the push starts, so a key press acts at once.
		body.hands[i].teleport(_holds[i].at + _holds[i].normal * 0.004)
	_shoved_for = 0.0
	_shove_queued = 0.0
	_left = Plane(normal, surface.position)
	_left_for = 0.4 if normal.y > STEEP or _thrust.dot(normal) > 0.3 else 0.2


func _swing_shove(delta: float) -> void:
	# The second half of a real slam: fastest where the hands hit, then easing off.
	var takes := 1.875 * 0.75 / SHOVE_SPEED[int(all_out)] * 0.5
	var before := _shoved_for / takes
	_shoved_for += delta
	var far := (_ease(0.5 + 0.5 * _shoved_for / takes) - _ease(0.5 + 0.5 * before)) * 0.75 * _s
	for i in 2:
		var paw := body.hands[i]
		if paw.touching:
			_holds[i].at = paw.position
		if before == 0.0:
			_held[i] = _holds[i].at - _holds[i].normal * 0.004 - _head
		_hold(i, _held[i] - _thrust * far)
	if _shoved_for >= takes:
		_shoved_for = -1.0
		for i in 2:
			_let_go(i)


## A shove goes where the player looks or steers, but always up and away from the surface.
func _aim_shove(normal: Vector3) -> Vector3:
	var going := look
	if want.length() > 0.1:
		going = want.normalized() + Vector3.UP * maxf(0.0, look.y)
	if normal.y > 0.5:
		going.y = maxf(going.y, 0.0)
		if want.length() < 0.1:
			going = Vector3(look.x, 0, look.z) * 0.15
		# With a wall right in front of him he goes up along it.
		var blocked := _cast(_head, _head + going.normalized() * 0.6 * _s)
		if blocked and blocked.normal.y < STEEP:
			going = going.slide(Vector3(blocked.normal.x, 0, blocked.normal.z).normalized())
		return (going + normal * 1.0).normalized()
	# Steering into a wall leaps up it, so stay close. Otherwise leap away.
	var away := 0.95
	if want.length() > 0.1 and want.normalized().dot(normal) < -0.5:
		away = 0.1
	return (going.slide(normal) * 0.6 + normal * away + Vector3.UP * 0.75).normalized()


## The ground when standing on it. In the air or on a wall, the nearest wall comes first.
func _surface_to_shove() -> Dictionary:
	var ground := _floor_below(_head, 0.95 * _s)
	if ground and _just_left(ground):
		ground = {}
	if ground and not (_holds[0] and _holds[0].on_wall and _ground == -INF):
		return ground
	var best := {}
	var nearest := INF
	var ahead := want.normalized() if want.length() > 0.1 else -_level().z
	for k in 8:
		var way := ahead.rotated(Vector3.UP, TAU * k / 8.0)
		var from := _head + Vector3.DOWN * 0.1
		var hit := _cast(from, from + way * 0.66 * _s)
		if hit and absf(hit.normal.y) < STEEP and not _just_left(hit) and from.distance_to(hit.position) < nearest:
			nearest = from.distance_to(hit.position)
			best = hit
	return best if best else ground


# --- Little helpers ----------------------------------------------------------------------

## Holds a paw at an offset from the head, no further than the arm can stretch.
func _hold(i: int, offset: Vector3) -> void:
	var shoulder := _chest * (SHOULDER * Vector3(_side(i), 1, 1)) * _s
	_held[i] = shoulder + (offset - shoulder).limit_length(ARM * _s)
	var at := body.to_local(_head + _held[i] / _s)
	var flat := body.global_basis.inverse() * _level()
	if _holds[i]:
		# Lay the palm on the surface, with the fingers pointing ahead, or up on a wall.
		var back := body.global_basis.inverse() * _holds[i].normal
		var ahead := (-flat.z + Vector3.UP * 0.3).slide(back)
		if ahead.length() > 0.1:
			flat = Basis.looking_at(ahead, back)
	var turned := body.hand_poses[i].basis.orthonormalized().slerp(flat, 0.3)
	body.hand_poses[i] = Transform3D(turned, at)


func _in_reach(i: int, offset: Vector3) -> bool:
	var shoulder := _chest * (SHOULDER * Vector3(_side(i), 1, 1)) * _s
	return offset.distance_to(shoulder) < ARM * _s


## How far up it is free above the head, up to `most`.
func _free_above(most: float) -> float:
	var up := _cast(_head, _head + Vector3.UP * (most + 0.05))
	return maxf(0.0, up.position.y - _head.y - 0.05) if up else most


func _floor_below(from: Vector3, reach: float) -> Dictionary:
	var hit := _cast(from, from + Vector3.DOWN * reach)
	return hit if hit and hit.normal.y > STEEP else {}


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return body.get_world_3d().direct_space_state.intersect_ray(_ray)


func _side(i: int) -> float:
	return -1.0 if i == LemurBody.LEFT else 1.0


## Facing where the eyes look, but level.
func _level() -> Basis:
	return Basis(Vector3.UP, atan2(-look.x, -look.z))


func _right() -> Vector3:
	return _level().x


## Starts and stops as smoothly as a real arm does (minimum jerk).
static func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * t * (10.0 + t * (6.0 * t - 15.0))
