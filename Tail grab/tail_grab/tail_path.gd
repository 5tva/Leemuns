class_name TailPath
extends RefCounted
## The line the tail follows when it holds a bar: out of his back, round his body if the bar is in
## front of him, up to the bar and round it. Every piece keeps its length, so nothing stretches.
##
## Everything is in the skeleton's own space.

## How far the middle of the tail sits from the bar's surface, along most of it and at the thin tip. A
## little less than the fur is thick, so the bar presses into it instead of floating.
const GRIP := 0.062
const GRIP_TIP := 0.040
## How far the tail moves sideways along the bar for each piece of the way round (keeps coils apart).
const LEAN := 0.21
## The tail should go this far round the bar, in radians. When the way to the bar takes too much of it,
## he hangs a little shorter; and it never gets less than the second number, even if that means
## cutting a corner past his shoulder.
const GOOD_ROUND := 2.7
const LEAST_ROUND := 2.1
## The body the tail has to go around: [from joint, spot, to joint, spot, radius].
const BODY := [
	["Hips", Vector3(0.0, 0.0, 0.015), "Chest", Vector3(0.0, 0.09, 0.0), 0.150],
	["Chest", Vector3(0.0, 0.13, 0.01), "Head", Vector3(0.0, 0.0, 0.0), 0.095],
	["Head", Vector3(0.0, 0.03, 0.03), "Head", Vector3(0.0, 0.13, 0.03), 0.150],
	["Head", Vector3(0.0, 0.08, 0.10), "Head", Vector3(0.0, 0.08, 0.24), 0.200],
	["Head", Vector3(0.150, 0.17, -0.04), "Head", Vector3(0.190, 0.22, -0.04), 0.030],
	["Head", Vector3(-0.150, 0.17, -0.04), "Head", Vector3(-0.190, 0.22, -0.04), 0.030],
	["LeftUpperArm", Vector3(0.0, 0.02, 0.0), "LeftLowerArm", Vector3(0.0, 0.0, 0.0), 0.058],
	["LeftLowerArm", Vector3(0.0, 0.0, 0.0), "LeftHand", Vector3(0.0, 0.0, 0.0), 0.050],
	["RightUpperArm", Vector3(0.0, 0.02, 0.0), "RightLowerArm", Vector3(0.0, 0.0, 0.0), 0.058],
	["RightLowerArm", Vector3(0.0, 0.0, 0.0), "RightHand", Vector3(0.0, 0.0, 0.0), 0.050],
]
const HEAD := 1
const LEFT_ARM := 6
const RIGHT_ARM := 8

var fur: TailFur
## 1 when the tail goes round his left side, -1 for the right, and in between while it changes sides.
var side := 1.0
## How much of the tail was needed to get to the bar the last time.
var used := 0.0
## How far he can hang from the bar with enough tail left to go round it.
var room := 10.0
## How deep the way to the bar cuts into his head, when the tail is too short to go past it.
var through := 0.0

## Seconds the tail takes to open and go round the bar the other way.
const REGRIP_TIME := 0.5

## Which way round the bar: x is the way it moves along the bar, y the side it comes up on. This is
## chosen when he reaches for a bar and stays like that, unless he turns his back on it.
var _way_round := Vector2.ONE
var _old_way := Vector2.ONE
var _regrip := 1.0

var _under := 0.0  # 1 while the tail passes under his chin to get to his other side

var _bones: Array[PackedInt32Array] = []
var _from := PackedVector3Array()
var _to := PackedVector3Array()
var _wide := PackedFloat32Array()


func _init(tail: TailFur) -> void:
	fur = tail
	for part: Array in BODY:
		_bones.append(PackedInt32Array([fur.skeleton.find_bone(part[0]), fur.skeleton.find_bone(part[2])]))
		_wide.append(part[4])
	_from.resize(BODY.size())
	_to.resize(BODY.size())


## Reaching for a new bar: decide which way round it the tail goes.
func start(axis: Vector3) -> void:
	_way_round = _best_way(axis)
	_regrip = 1.0


## The coils move outward along the bar, and the tail comes up on the side where his back is.
func _best_way(axis: Vector3) -> Vector2:
	var facing := fur.skeleton.get_bone_global_pose(_bones[0][0]).basis.orthonormalized()
	var outward := facing.x * (1.0 if side >= 0.0 else -1.0)
	var over := axis.dot(outward)
	var way := Vector2.ONE
	way.x = signf(over) if absf(over) > 0.2 else (1.0 if axis.dot(facing.z) < 0.0 else -1.0)
	way.y = -1.0 if _back(axis, way.x).dot(outward * 0.5 - facing.z) < 0.0 else 1.0
	return way


## The side of the bar the tail comes up on when he hangs still.
func _back(axis: Vector3, along_flip: float) -> Vector3:
	return (axis * along_flip).cross(Vector3.DOWN).normalized()


## While he holds on: when he has turned his back to the bar, the tail opens and takes it the other way.
func mind_way(axis: Vector3, delta: float) -> void:
	_regrip = minf(_regrip + delta / REGRIP_TIME, 1.0)
	if _regrip < 1.0:
		return
	var facing := fur.skeleton.get_bone_global_pose(_bones[0][0]).basis.orthonormalized()
	if (_back(axis, _way_round.x) * _way_round.y).dot(facing.z) > 0.5:
		_old_way = _way_round
		_way_round = _best_way(axis)
		_regrip = 0.0


## Where his body is right now, for the tail to go around.
func see_body() -> void:
	for i in BODY.size():
		_from[i] = fur.skeleton.get_bone_global_pose(_bones[i][0]) * (BODY[i][1] as Vector3)
		_to[i] = fur.skeleton.get_bone_global_pose(_bones[i][1]) * (BODY[i][3] as Vector3)


## Is this place, seen from where his tail begins, in front of him and not above his eyes? (0 to 1)
static func low_in_front(to: Vector3) -> float:
	return (1.0 - smoothstep(0.55, 0.72, to.y)) * smoothstep(0.3, 0.45, to.z)


## How far a point of the tail has to move to stay off his head and out of his face.
func off_head(p: Vector3, wide: float) -> Vector3:
	var facing := fur.skeleton.get_bone_global_pose(_bones[0][0]).basis.orthonormalized()
	return _clear(p, facing.x, facing.y, wide, HEAD, LEFT_ARM)


## The tail holding a bar. `spot` is the held point on the bar's middle line, `axis` the way the bar
## runs, `radius` how thick it is, and `curl` how far it has closed round the bar (0 open, 1 closed).
func hold(spot: Vector3, axis: Vector3, radius: float, curl: float) -> PackedVector3Array:
	see_body()
	if _regrip >= 1.0:
		return _trace(spot, axis, radius, curl, _way_round)
	# Going round the other way: open, change over, close.
	var old := _trace(spot, axis, radius, curl * (1.0 - smoothstep(0.0, 0.45, _regrip)), _old_way)
	var new := _trace(spot, axis, radius, curl * smoothstep(0.55, 1.0, _regrip), _way_round)
	return blend(old, new, smoothstep(0.2, 0.8, _regrip))


## A tail part of the way between two others. Each piece turns, and none changes length.
static func blend(from: PackedVector3Array, to: PackedVector3Array, amount: float) -> PackedVector3Array:
	var points := from.duplicate()
	for k in from.size() - 1:
		points[k + 1] = points[k] + (from[k + 1] - from[k]).slerp(to[k + 1] - to[k], amount)
	return points


func _trace(spot: Vector3, axis: Vector3, radius: float, curl: float, way_round: Vector2) -> PackedVector3Array:
	var start := fur.root()
	var root := start.origin
	var facing := fur.skeleton.get_bone_global_pose(_bones[0][0]).basis.orthonormalized()
	_under = (1.0 - absf(side)) * low_in_front(facing.inverse() * (spot - root))

	# Look along the bar: he hangs in direction `down` from it, and the tail comes up on one side.
	var hang := root - spot
	var along := axis * way_round.x
	hang -= along * hang.dot(along)
	var far := maxf(hang.length(), 0.001)
	var down := hang / far
	var back := along.cross(down) * way_round.y
	var ring := radius + _grip(fur.cut.length - used)
	var angle := acos(clampf(ring / far, 0.0, 0.95))
	var touch := spot + ring * (down * cos(angle) + back * sin(angle))
	var arrive := (back * cos(angle) - down * sin(angle) + along * LEAN).normalized()

	# A smooth curve from his back to where the tail meets the bar.
	var straight := touch - root
	var gap := straight.length()
	var leave := (start.basis.y.normalized() * 0.8 + straight / gap * 0.6).normalized()
	var a := root + leave * gap * 0.33
	var b := touch - arrive * gap * 0.40
	var short_a := a
	var short_b := b
	for again in 2:
		for u: float in [0.22, 0.36, 0.50, 0.64, 0.78, 0.92]:
			var v := 1.0 - u
			var wa := 3.0 * v * v * u
			var wb := 3.0 * v * u * u
			var p := root * (v * v * v) + a * wa + b * wb + touch * (u * u * u)
			var push := _clear(p, facing.x, facing.y, smoothstep(0.0, 0.30, u) * fur.cut.thick[roundi(u * 18.0)])
			if push != Vector3.ZERO:
				var share := wa * wa + wb * wb
				a += push * (wa / share)
				b += push * (wb / share)

	# The tail is only so long. If the way round takes too much of it, cut the corner.
	var most := fur.cut.length - LEAST_ROUND * ring
	var long := _length(root, a, b, touch)
	room = fur.cut.length - GOOD_ROUND * ring - (long - root.distance_to(spot))
	if long > most:
		var short := _length(root, short_a, short_b, touch)
		var keep := clampf((most - short) / maxf(long - short, 0.001), 0.0, 1.0)
		a = short_a.lerp(a, keep)
		b = short_b.lerp(b, keep)
	through = 0.0
	if long > most:
		for u: float in [0.3, 0.45, 0.6, 0.75, 0.9]:
			through = maxf(through, _clear(root.bezier_interpolate(a, b, touch, u), facing.x, facing.y, 0.0, HEAD, LEFT_ARM).length())

	# Walk along it one piece at a time, then carry on round the bar.
	var points := PackedVector3Array()
	points.resize(TailFur.PIECES + 1)
	points[0] = root
	var step := fur.cut.step
	var k := 1
	var walked := 0.0
	var last := root
	var want := step
	for i in range(1, 25):
		var u := i / 24.0
		var v := 1.0 - u
		var p := root * (v * v * v) + a * (3.0 * v * v * u) + b * (3.0 * v * u * u) + touch * (u * u * u)
		var bit := last.distance_to(p)
		while walked + bit >= want and k <= TailFur.PIECES:
			points[k] = last.lerp(p, (want - walked) / bit)
			k += 1
			want += step
		walked += bit
		last = p
	used = walked
	var left := fur.cut.length - used
	var turn := angle
	var slide := 0.0
	var before := ring
	var closed := left * curl
	var way := arrive
	var forward := 1.0 / sqrt(1.0 + LEAN * LEAN)
	var over := want - walked  # how far past the touching point this piece ends
	while k <= TailFur.PIECES:
		var past := want - used
		if past <= closed + 0.001 or k <= 1:
			var grip := radius + _grip(left - past)
			turn += over * forward / (0.5 * (grip + before))
			before = grip
			slide += over * forward * LEAN
			points[k] = spot + grip * (down * cos(turn) + back * sin(turn)) + along * slide
			way = (back * cos(turn) - down * sin(turn) + along * LEAN).normalized()
		else:
			# Not closed yet: this part still reaches past the bar, bending gently.
			var loose := (1.0 - smoothstep(0.0, 0.16, past - closed)) * 0.8 + 0.12
			turn += over * forward / ring * loose
			way = (back * cos(turn) - down * sin(turn) + along * LEAN).normalized()
			points[k] = (points[k - 1] if over >= step * 0.999 else touch) + way * over
		over = step
		want += step
		k += 1
	return points


static func _grip(from_tip: float) -> float:
	return lerpf(GRIP_TIP, GRIP, smoothstep(0.05, 0.32, from_tip))


func _length(from: Vector3, a: Vector3, b: Vector3, to: Vector3) -> float:
	var sum := 0.0
	var last := from
	for i in range(1, 13):
		var p := from.bezier_interpolate(a, b, to, i / 12.0)
		sum += last.distance_to(p)
		last = p
	return sum


## How far this point has to move to stay clear of his body, going round the outside.
func _clear(p: Vector3, left: Vector3, up: Vector3, room: float, first := 0, end := BODY.size()) -> Vector3:
	var moved := Vector3.ZERO
	for i in range(first, end):
		var near := Geometry3D.get_closest_point_to_segment(p + moved, _from[i], _to[i])
		var need := _wide[i] + room
		var d := p + moved - near
		if d.length_squared() >= need * need:
			continue
		# Head for the outside from a centre that is shifted to his other side, so it never dithers
		# about which way round to go. It passes over an arm, and beside everything else.
		var way := left * side * 0.7
		if i >= LEFT_ARM:
			way = up * 0.6 + left * (0.3 if i < RIGHT_ARM else -0.3)
		elif i > HEAD:
			way -= up * _under * 1.5
		way = d + way * need
		if way.length_squared() < 0.0001:
			way = up
		way = way.normalized()
		var half := d.dot(way)
		moved += way * (-half + sqrt(maxf(half * half - d.length_squared() + need * need, 0.0)))
	return moved
