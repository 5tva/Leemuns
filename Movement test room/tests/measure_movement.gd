extends SceneTree
## Measures what a headset player can do: how fast they run, how high and far they jump, and
## how they get along monkey bars (measure_walls.gd does walls). A pretend player with life-size arms makes smooth, human-like
## swings, in a bare world of simple blocks. Use it after changing any movement number.
##   godot --headless --fixed-fps 90 --path . -s tests/measure_movement.gd
## Try 72 and 120 as well: the results should hardly change. Movement numbers can be tried
## without editing anything by adding, for example:  -- max_launch_speed=6.5 gravity=9.8

const SHOULDER := Vector3(0.18, -0.2, 0.0)
## Shoulder to palm. About 0.5 for a child and 0.65 for an adult.
var arm := 0.6
var delta := 1.0 / 90.0
var tremble := 0.0
## Measures just one thing, such as ground or bars.
var only := ""

var _body: LemurBody
var _world: Node3D
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	_block(Vector3(0, -1, 0), Vector3(200, 2, 200))
	_body = make_body(GorillaReference.new() if "body=gorilla" in OS.get_cmdline_user_args() else LemurBody.new())
	root.add_child(_body)
	for pair in OS.get_cmdline_user_args():
		var parts := pair.split("=")
		if parts[0] == "arm":
			arm = parts[1].to_float()
		elif parts[0] == "tremble":
			tremble = parts[1].to_float()
		elif parts[0] == "only":
			only = parts[1]
		elif parts[0] == "body":
			print("Gorilla Tag's published code" if parts[1] == "gorilla" else "The lemur")
		else:
			_body.set(parts[0], str_to_var(parts[1]))
	await physics_frame
	await process_frame
	delta = root.get_process_delta_time()
	print("%d frames a second, arms %.2f m" % [roundi(1.0 / delta), arm])

	for effort: Array in _if("ground", [["easy", 0.75, 3.0], ["normal", 0.55, 4.5], ["hard", 0.4, 7.0]]):
		print("%-7s run %s" % [effort[0], _measure_run(effort[1])])
		print("%-7s jump up %s" % [effort[0], _measure_jump(effort[2])])
		print("%-7s running leap %s" % [effort[0], _measure_leap(effort[1], effort[2])])
	for thick: float in _if("bars", [0.08, 0.1, 0.12, 0.14]):
		var line := "monkey bars %.2f m thick:" % thick
		for spacing: float in [0.3, 0.35, 0.4, 0.45, 0.5, 0.6]:
			line += "  %.2f apart %s" % [spacing, await _measure_bars(thick, spacing)]
		print(line)
	print("resting hands: %s" % _measure_rest())
	quit()


func _if(what: String, cases: Array) -> Array:
	return cases if only.is_empty() or only == what else []


## A bare player: the movement rules and their two shapes, with nothing to look at.
static func make_body(body: LemurBody) -> LemurBody:
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.wall_min_slide_angle = 0.0
	body.collision_layer = LemurBody.PLAYERS
	body.collision_mask = LemurBody.WORLD
	for part: Array in [["HeadShape", SphereShape3D.new()], ["BodyShape", CapsuleShape3D.new()]]:
		var shape := CollisionShape3D.new()
		shape.name = part[0]
		shape.shape = part[1]
		body.add_child(shape)
	(body.get_node("HeadShape").shape as SphereShape3D).radius = LemurBody.HEAD_RADIUS
	(body.get_node("BodyShape").shape as CapsuleShape3D).radius = LemurBody.BODY_RADIUS
	(body.get_node("BodyShape").shape as CapsuleShape3D).height = LemurBody.BODY_LENGTH
	return body


func _block(at: Vector3, size: Vector3) -> StaticBody3D:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	block.add_child(shape)
	block.position = at
	_world.add_child(block)
	return block


## Sets a hand's place relative to the head, no further than the arm can stretch.
func _hold(index: int, offset: Vector3) -> void:
	var shoulder := SHOULDER * Vector3(-1 if index == 0 else 1, 1, 1)
	var held := shoulder + (offset - shoulder).limit_length(arm)
	if tremble > 0.0:
		held += Vector3(_random.randfn(), _random.randfn(), _random.randfn()) * tremble
	_body.hands[index].active = true
	_body.hand_poses[index].origin = _body.head_pose.origin + held


## Puts a paw at an offset from the head. People steer by where they see their paws, which reach
## further than their own hands do.
func _place(index: int, offset: Vector3) -> void:
	_hold(index, offset / _body.arm_length)


func _start_at(spot: Vector3) -> void:
	_body.head_pose = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	for i in 2:
		_hold(i, Vector3(-0.2 if i == 0 else 0.2, -0.1, -0.35))
	_body.place_at(Transform3D(Basis.IDENTITY, spot))
	for i in roundi(0.5 / delta):
		_body.tick(delta)


## Starts and stops as smoothly as a real arm does (minimum jerk).
func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * t * (10.0 + t * (6.0 * t - 15.0))


## One arm's running circle: `t` from 0 to 1 pulls back along the ground, 1 to 2 returns.
func _run_hand(t: float, reach := 0.42) -> Vector3:
	if t < 1.0:
		return Vector3(0, -0.6, lerpf(-reach, reach, _pull(t)))
	return Vector3(0, -0.6 + 0.3 * sin((t - 1.0) * PI), lerpf(reach, -reach, _ease(t - 1.0)))


## Speeds up through the pull, as arms do, instead of stopping at the end.
func _pull(t: float) -> float:
	return lerpf(t, _ease(t), 0.5)


func _run_step(time: float, cycle: float) -> void:
	for i in 2:
		var side := Vector3(-0.2 if i == 0 else 0.2, 0, 0)
		_hold(i, _run_hand(fmod(time / cycle * 2.0 + i, 2.0)) + side)


func _measure_run(cycle: float) -> String:
	_start_at(Vector3.ZERO)
	var time := 0.0
	var top := 0.0
	var bob := 0.0
	var from := 0.0
	while time < 6.0:
		if time < 3.0:
			from = _body.head_position().z
		_run_step(time, cycle)
		_body.tick(delta)
		time += delta
		if time > 3.0:
			top = maxf(top, _body.motion_velocity.length())
			bob = maxf(bob, _body.head_position().y - LemurBody.BODY_LENGTH)
	return "%.1f m/s, top %.1f, bobbing %.2f m" % [(from - _body.head_position().z) / 3.0, top, bob]


## Slams both hands down. `speed` is the fastest the hands go, in m/s.
func _slam(time: float, speed: float, aim := Vector3.DOWN) -> bool:
	var length := 0.75
	var takes := 1.875 * length / speed
	var t := time / takes
	var from := Vector3(0, -0.15, -0.3)
	var offset := from + aim * length * _ease(t)
	if t > 1.0:
		offset = offset.lerp(Vector3(0, -0.2, -0.3), _ease((t - 1.0) * takes / 0.25))
	for i in 2:
		_hold(i, offset + Vector3(-0.22 if i == 0 else 0.22, 0, 0))
	return t < 1.0


func _measure_jump(speed: float) -> String:
	_start_at(Vector3.ZERO)
	var rest := _body.head_position().y
	var peak := rest
	var time := 0.0
	while time < 2.5:
		_slam(time, speed)
		_body.tick(delta)
		time += delta
		peak = maxf(peak, _body.head_position().y)
	return "%.2f m, hands at %.1f m/s" % [peak - rest, speed]


## Runs, then throws both hands down and back.
func _measure_leap(cycle: float, speed: float) -> String:
	_start_at(Vector3.ZERO)
	var time := 0.0
	while time < 3.0:
		_run_step(time, cycle)
		_body.tick(delta)
		time += delta
	var aim := Vector3(0, -0.8, 0.6).normalized()
	time = 0.0
	var left_at := Vector3.INF
	var peak := 0.0
	while time < 4.0:
		_slam(time, speed, aim)
		_body.tick(delta)
		time += delta
		if _body.is_touching():
			left_at = _body.head_position()
		peak = maxf(peak, _body.head_position().y - LemurBody.BODY_LENGTH)
		if time > 0.5 and _body.on_ground:
			break
	return "%.1f m far, %.1f m high" % [left_at.z - _body.head_position().z, peak]


## Hangs under a row of bars, with a palm on top of one, and goes along them hand over hand.
func _measure_bars(thick: float, spacing: float) -> String:
	const HEIGHT := 1.5
	const COUNT := 14
	var bars: Array[Node] = []
	for i in COUNT + 3:
		var bar := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = CylinderShape3D.new()
		shape.shape.radius = thick * 0.5
		shape.shape.height = 1.3
		bar.add_child(shape)
		bar.basis = Basis(Vector3.BACK, PI / 2)
		bar.position = Vector3(0, HEIGHT, -i * spacing)
		_world.add_child(bar)
		bars.append(bar)
	await physics_frame
	# Palms rest this far above the middle of a bar, and the head has to fit under it.
	var on_top := thick * 0.5 + LemurHand.RADIUS
	var hang := on_top + thick * 0.5 + LemurBody.HEAD_RADIUS + 0.03
	_start_at(Vector3.ZERO)
	_body.global_position.y += HEIGHT + on_top - hang - _body.head_position().y
	_body.global_position.z -= spacing * 0.5
	_body.settle()
	for i in 2:
		_body.hands[i].teleport(Vector3(-0.2 if i == 0 else 0.2, HEIGHT + on_top + 0.02, -i * spacing))
	var from := _body.head_position().z
	var holding := 1
	var on_bar := [0, 1]
	var held := Vector3(0.2, hang, -spacing * 0.5)
	var step := 0.0
	var time := 0.0
	var fell := false
	while time < 12.0 and on_bar[holding] < COUNT and not fell:
		step += delta / 0.5
		var other := 1 - holding
		var head := _body.head_position()
		var pull := held
		pull.y = lerpf(held.y, hang, _ease(step))
		pull.z += spacing * _ease(step)
		_place(holding, pull)
		var way := _ease(step / 0.9)
		var goal := Vector3(-0.2 if other == 0 else 0.2, HEIGHT + on_top, -lerpf(on_bar[other], on_bar[holding] + 1, way) * spacing)
		goal.y += 0.1 * sin(way * PI) - (0.015 if way >= 1.0 else 0.0)
		_place(other, goal - head)
		_body.tick(delta)
		time += delta
		fell = _body.head_position().y < HEIGHT - 0.6
		if step >= 0.9 and _body.hands[other].touching:
			on_bar[other] = on_bar[holding] + 1
			holding = other
			held = _body.hands[holding].position - _body.head_position()
			step = 0.0
	var went := from - _body.head_position().z
	for bar in bars:
		bar.free()
	await physics_frame
	if fell:
		return "falls after %.1f m" % went
	return "%.1f m/s%s" % [went / time, "" if on_bar[holding] >= COUNT else " stuck"]


## Leans on both hands without moving. The view must stay still, even if the hands tremble.
func _measure_rest() -> String:
	_start_at(Vector3.ZERO)
	var before := tremble
	tremble = 0.001
	for i in roundi(1.0 / delta):
		for hand in 2:
			_hold(hand, Vector3(-0.2 if hand == 0 else 0.2, -0.7, -0.1))
		_body.tick(delta)
	var at := _body.head_position()
	var shake := 0.0
	var last := at
	for i in roundi(5.0 / delta):
		for hand in 2:
			_hold(hand, Vector3(-0.2 if hand == 0 else 0.2, -0.7, -0.1))
		_body.tick(delta)
		shake = maxf(shake, _body.head_position().distance_to(last))
		last = _body.head_position()
	tremble = before
	return "drift %.3f m in 5 s, largest step %.4f m" % [last.distance_to(at), shake]
