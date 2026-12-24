extends "res://tests/measure_movement.gd"
## Measures what a headset player can do on walls. The rule: a hand sticks where it touches,
## moving it knocks the body off, so nobody climbs a flat wall however they move, but a quick
## run along one works. Two hands that squeeze a trunk can still climb it.
##   godot --headless --fixed-fps 90 --path . -s tests/measure_walls.gd

## The wall stands this far in front of where the player starts.
const AWAY := 0.38

var _best := {}


func _run() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	_block(Vector3(0, -1, 0), Vector3(200, 2, 200))
	_body = make_body(GorillaReference.new() if "body=gorilla" in OS.get_cmdline_user_args() else LemurBody.new())
	root.add_child(_body)
	for pair in OS.get_cmdline_user_args():
		var parts := pair.split("=")
		if parts[0] == "only":
			only = parts[1]
		elif parts[0] in _body:
			_body.set(parts[0], str_to_var(parts[1]))
	await physics_frame
	await process_frame
	delta = root.get_process_delta_time()
	print("%d frames a second" % roundi(1.0 / delta))

	for lean: float in _if("flat", [0.0]):
		await _with_wall(lean, func() -> void:
			for shake: float in [0.0, 0.002]:
				print("hangs still for 10 s, hands trembling %.0f mm: %s" % [shake * 1000, _measure_hang(shake)])
			for speed: float in [0.3, 1.0, 2.5, 4.0]:
				print("then pulls down at %.1f m/s: %s" % [speed, _measure_knock(speed, Vector3.DOWN)])
			for speed: float in [1.0, 2.5, 4.0]:
				print("or pushes in at %.1f m/s: %s" % [speed, _measure_knock(speed, Vector3.FORWARD)]))
	for lean: float in _if("climb", [-8.0, 0.0, 10.0, 15.0, 20.0, 25.0, 30.0]):
		await _with_wall(lean, func() -> void: print("wall leaning back %3.0f degrees: %s" % [lean, _measure_climb(lean)]))
	for effort: Array in _if("run", [["easy", 0.75, 3.0], ["normal", 0.55, 4.0], ["hard", 0.42, 5.5]]):
		await _with_wall(0.0, func() -> void: print("%-6s run along a wall: %s" % [effort[0], _measure_wall_run(effort[1], effort[2])]))
	for thick: float in _if("trunk", [0.2, 0.3, 0.5, 0.8, 1.0, 1.3, 1.6, 2.5]):
		print("trunk %.1f m thick: %s" % [thick, await _measure_hug(thick)])
	for gap: float in _if("canyon", [0.8, 1.2, 1.6, 2.0, 2.4, 2.8, 3.2]):
		print("canyon %.1f m wide: %s" % [gap, await _measure_canyon(gap)])
	quit()


func _with_wall(lean: float, then: Callable) -> void:
	var wall := _block(Vector3.ZERO, Vector3(60, 200, 1))
	wall.basis = Basis(Vector3.RIGHT, -deg_to_rad(lean))
	wall.position = Vector3(0, 0, -AWAY) - wall.basis.z * 0.5
	await physics_frame
	then.call()
	wall.free()
	await physics_frame


## Puts the player in the air in front of the wall with both hands on it.
func _cling_at(height: float) -> void:
	_start_at(Vector3.ZERO)
	_body.global_position.y += height
	_body.settle()
	for i in 2:
		_place(i, Vector3(-0.2 if i == 0 else 0.2, -0.1, -AWAY + 0.12))
	_body.settle()
	for step in 8:
		for i in 2:
			_place(i, Vector3(-0.2 if i == 0 else 0.2, -0.1, -AWAY + 0.12 - 0.01 * step))
		_body.tick(delta)


func _measure_hang(shake: float) -> String:
	_cling_at(3.0)
	var at := _body.head_position()
	tremble = shake
	for step in roundi(10.0 / delta):
		for i in 2:
			_place(i, Vector3(-0.2 if i == 0 else 0.2, -0.1, -AWAY + 0.05))
		_body.tick(delta)
	tremble = 0.0
	return "moved %.3f m, %s" % [_body.head_position().distance_to(at), "still on" if _body.is_touching() else "fell off"]


func _measure_knock(speed: float, way: Vector3) -> String:
	_cling_at(3.0)
	var at := _body.head_position()
	var peak := 0.0
	var time := 0.0
	var gap := 0.0
	var thrown := Vector3.ZERO
	var takes := 1.875 * 0.5 / speed
	while time < takes + 3.0 and _body.head_position().y > at.y - 1.0:
		var far := 0.5 * _ease(time / takes)
		for i in 2:
			var held := Vector3(-0.2 if i == 0 else 0.2, -0.1, -AWAY + 0.05) + way * far * _body.arm_length
			if time > takes:
				held = held.lerp(Vector3(-0.2 if i == 0 else 0.2, -0.2, -0.1), _ease((time - takes) / 0.15))
			_place(i, held)
		_body.tick(delta)
		time += delta
		if thrown == Vector3.ZERO and not _body.hands[0].on_wall:
			thrown = _body.velocity
		peak = maxf(peak, _body.head_position().y - at.y)
	return "thrown %.1f m/s up and %.1f away, %.2f m higher, %.2f m from the wall once 1 m lower" % [thrown.y, thrown.z, peak, _body.head_position().z + AWAY]


## Tries many ways of climbing and reports the best. `up` is how much higher the head gets than
## it was when the first hand landed.
func _measure_climb(lean: float) -> String:
	var out := Vector3.BACK.rotated(Vector3.RIGHT, -deg_to_rad(lean))
	var up := Vector3.UP.slide(out).normalized()
	var best := 0.0
	var how := ""
	for both: bool in [false, true]:
		for cycle: float in [0.3, 0.45, 0.6, 0.9, 1.5]:
			for stroke: float in [0.06, 0.15, 0.35, 0.75]:
				for press: float in [0.0, 0.05, 0.15]:
					for duty: float in [1.0, 1.3]:
						var high := _climb_with(out, up, both, cycle, stroke, press, duty)
						if high > best:
							best = high
							how = "%s, %.2f s a stroke of %.2f m, pressing in %.2f m, %s" % ["both hands" if both else "hand over hand",
									cycle * 0.5 * duty, stroke, press, "overlapping" if duty > 1.0 else "in turn"]
	return "best of 240 ways gets %.2f m up in 5 s (%s)" % [best, how]


func _climb_with(out: Vector3, up: Vector3, both: bool, cycle: float, stroke: float, press: float, duty: float) -> float:
	_cling_at(2.0)
	var from := _body.head_position().y
	var held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var was := [false, false]
	var peak := 0.0
	var time := 0.0
	while time < 5.0:
		var head := _body.head_position()
		var gap := (head - Vector3(0, 0, -AWAY)).dot(out) - LemurHand.RADIUS
		for i in 2:
			var t := fmod(time / cycle * 2.0 + (0 if both else i), 2.0)
			var place := Vector3(-0.2 if i == 0 else 0.2, 0, 0) - out * gap
			var pulling := t < duty
			if pulling:
				if not was[i]:
					held[i] = place - out * 0.02
				var pull := _pull(t / duty)
				_place(i, held[i] + up * lerpf(0.35, -0.65, 0.5 + stroke * (pull - 0.5)) * _body.arm_length - out * press * pull)
			else:
				var back := (t - duty) / (2.0 - duty)
				_place(i, place + out * (0.1 + 0.08 * sin(back * PI)) * (1.0 if back < 0.85 else 0.4)
						+ up * lerpf(0.35, -0.65, 0.5 + stroke * (0.5 - _ease(back * 1.1))) * _body.arm_length)
			was[i] = pulling
		_body.tick(delta)
		time += delta
		peak = maxf(peak, _body.head_position().y - from)
	return peak


## Runs at the wall at an angle, leaps, and keeps pushing along it with both hands in turn.
## The wall is on the far side (towards -Z) and the run goes to the right (towards +X).
func _measure_wall_run(cycle: float, slam: float) -> String:
	var best := 0.0
	var how := ""
	# People find out what works, so try some angles, slants and heights and keep the best.
	for angle: float in [15.0, 25.0, 35.0]:
		for slant: float in [0.1, 0.25, 0.4]:
			for press: float in [0.02, 0.06]:
				var result := _wall_run_with(cycle, slam, deg_to_rad(angle), slant, press)
				if result[0] > best:
					best = result[0]
					how = "%.1f s, %d pushes, comes in at %.0f degrees, pushes slant down %.0f degrees" % [result[1], result[2], angle, rad_to_deg(atan(slant))]
	return "best %.1f m without touching the floor (%s)" % [best, how]


func _wall_run_with(cycle: float, slam: float, angle: float, slant: float, press: float) -> Array:
	var way := Vector3(cos(angle), 0, -sin(angle))
	_start_at(-way * 6.0 + Vector3(0, 0, 0.75))
	var turned := Basis.looking_at(way)
	var time := 0.0
	# The run-up, ending in a leap with both hands when the wall is a bit more than an arm away.
	while _body.head_position().z + AWAY > 1.05 and time < 6.0:
		for i in 2:
			_hold(i, turned * (_run_hand(fmod(time / cycle * 2.0 + i, 2.0)) + Vector3(-0.2 if i == 0 else 0.2, 0, 0)))
		_body.tick(delta)
		time += delta
	var aim := turned * Vector3(0, -0.85, 0.5).normalized()
	time = 0.0
	while time < 1.875 * 0.75 / slam * 0.75:
		var t := time / (1.875 * 0.75 / slam)
		for i in 2:
			_hold(i, turned * Vector3(-0.2 if i == 0 else 0.2, -0.15, -0.3) + aim * 0.75 * _ease(t))
		_body.tick(delta)
		time += delta
	# Along the wall. Each hand pushes back and a little down, then swings forward again.
	time = 0.0
	var from := Vector3.INF
	var pushes := 0
	var was := [false, false]
	var held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var touched := 0.0
	while time < 8.0:
		var head := _body.head_position()
		if head.y < LemurBody.BODY_LENGTH + 0.12 and time > 0.3:
			break
		var gap := head.z + AWAY - LemurHand.RADIUS
		for i in 2:
			var t := fmod(time / cycle * 2.0 + i, 2.0)
			var pushing := t < 1.0
			var reach := minf(0.35, sqrt(maxf(0.0, pow(arm * _body.arm_length - 0.04, 2.0) - gap * gap)))
			var spot := Vector3(0.0 if i == 0 else 0.1, -0.12, -gap)
			if pushing:
				if not was[i]:
					held[i] = spot + Vector3(reach, 0.0, -press)
				var pull := _pull(t)
				_place(i, held[i] + Vector3(-1.0, -slant, 0) * 2.0 * reach * pull)
			else:
				_place(i, spot + Vector3(lerpf(-reach, reach, _ease((t - 1.0) * 1.1)), 0.05, 0.12 + 0.1 * sin((t - 1.0) * PI) if t < 1.9 else 0.05))
			was[i] = pushing
		var before := _body.hands[0].on_wall or _body.hands[1].on_wall
		_body.tick(delta)
		time += delta
		if _body.hands[0].on_wall or _body.hands[1].on_wall:
			if from == Vector3.INF:
				from = _body.head_position()
				touched = time
			if not before:
				pushes += 1
	if from == Vector3.INF:
		return [0.0, 0.0, 0]
	return [_body.head_position().x - from.x, time - touched, pushes]


## Hugs a round trunk and climbs it, hand over hand or with both hands at once.
func _measure_hug(thick: float) -> String:
	var trunk := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	shape.shape.radius = thick * 0.5
	shape.shape.height = 200.0
	trunk.add_child(shape)
	trunk.position = Vector3(0, 0, -thick * 0.5 - 0.3)
	_world.add_child(trunk)
	await physics_frame
	var results := ""
	for both: bool in [false, true]:
		var best := 0.0
		for squeeze: float in [0.03, 0.08, 0.15]:
			best = maxf(best, _hug_with(trunk.position, thick * 0.5, both, squeeze))
		results += "%s %.1f m up in 4 s   " % ["both hands at once" if both else "hand over hand", best]
	trunk.free()
	await physics_frame
	return results


func _hug_with(trunk: Vector3, radius: float, both: bool, squeeze: float) -> float:
	_start_at(Vector3.ZERO)
	for i in 2:
		_place(i, Vector3(-0.5 if i == 0 else 0.5, 0, 0.1))
	_body.settle()
	var held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var was := [false, false]
	var peak := 0.0
	var time := 0.0
	const CYCLE := 0.7
	while time < 4.0:
		var middle := trunk - _body.head_position()
		for i in 2:
			# First take hold with both hands, then climb.
			var climbing := time - 0.3
			var t := fmod(climbing / CYCLE * 2.0 + (0 if both else i), 2.0) if climbing > 0.0 else 0.0
			# Reach as far round as the arms allow.
			var out := Vector3.BACK
			var place := Vector3(0, 0, -0.3)
			for degrees: int in range(110, 0, -5):
				out = Vector3.BACK.rotated(Vector3.UP, deg_to_rad(degrees) * (-1.0 if i == 0 else 1.0))
				place = Vector3(middle.x, 0, middle.z) + out * (radius + LemurHand.RADIUS)
				if place.distance_to(Vector3(-SHOULDER.x if i == 0 else SHOULDER.x, 0, 0)) < arm * _body.arm_length - 0.15:
					break
			var pulling := t < 1.15
			if climbing < 0.0:
				_place(i, _above_ground(place + Vector3.UP * 0.25 * _body.arm_length + out * lerpf(0.3, -0.03, minf(1.0, time / 0.2))))
				held[i] = place - out * 0.02
			elif pulling:
				if not was[i]:
					held[i] = place - out * 0.02
				_place(i, _above_ground(held[i] + Vector3.UP * lerpf(0.25, -0.5, _pull(t / 1.15)) * _body.arm_length - out * squeeze * minf(1.0, t * 3.0)))
			else:
				var back := (t - 1.15) / 0.85
				_place(i, _above_ground(place + out * 0.12 * sin(back * PI) + Vector3.UP * lerpf(-0.5, 0.25, _ease(back * 1.1)) * _body.arm_length))
			was[i] = pulling
		_body.tick(delta)
		time += delta
		peak = maxf(peak, _body.head_position().y - LemurBody.BODY_LENGTH)
	return peak


## Leaps from side to side between two walls, shoving off each one with both hands.
func _measure_canyon(gap: float) -> String:
	var walls: Array[StaticBody3D] = []
	for side: int in [-1, 1]:
		walls.append(_block(Vector3(side * (gap * 0.5 + 0.5), 100, 0), Vector3(1, 200, 100)))
	await physics_frame
	var best := 0.0
	var best_angle := 0
	var shoves := 0
	# People learn which angle works, so try several and keep the best.
	for angle: int in range(20, 85, 5):
		var result := _bounce_between(gap, deg_to_rad(angle))
		if result[0] > best:
			best = result[0]
			shoves = result[1]
			best_angle = angle
	for wall in walls:
		wall.free()
	await physics_frame
	return "%.1f m up in 6 s, %d shoves aimed %d degrees up" % [best, shoves, best_angle]


func _bounce_between(gap: float, angle: float) -> Array:
	_start_at(Vector3(-maxf(0.0, 0.5 * gap - 0.6), 0, 0))
	var side := -1.0
	var shove := -1.0
	var from := Vector3.ZERO
	var shoves := 0
	var peak := 0.0
	var time := 0.0
	while time < 0.32:
		_slam(time, 4.0, Vector3(0.5, -1, 0).normalized())
		_body.tick(delta)
		time += delta
	time = 0.0
	while time < 6.0:
		var head := _body.head_position()
		if shove < 0.0:
			from = Vector3(side * 0.5, 0.12, 0)
			if gap * 0.5 - side * head.x < 0.62:
				shove = 0.0
				from.x = side * (gap * 0.5 - side * head.x - 0.04)
				shoves += 1
		else:
			shove += delta / 0.2
		var aim := Vector3(-side * cos(angle), sin(angle), 0)
		for i in 2:
			_place(i, from - aim * 0.5 * _body.arm_length * _ease(shove) + Vector3(0, 0, -0.35 + i * 0.3))
		if shove >= 1.0:
			shove = -1.0
			side = -side
		_body.tick(delta)
		time += delta
		peak = maxf(peak, head.y - LemurBody.BODY_LENGTH)
	return [peak, shoves]


## Keeps a climbing hand from slapping the floor on its first strokes.
func _above_ground(offset: Vector3) -> Vector3:
	offset.y = maxf(offset.y, 0.1 - _body.head_position().y)
	return offset
