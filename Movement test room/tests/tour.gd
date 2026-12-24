class_name Tour
extends RefCounted
## What the test player does at every station. Each returns what went wrong, or "" if all went well.

var room: TestRoom
var who: TestPlayer


func _init(in_room: TestRoom, player: TestPlayer) -> void:
	room = in_room
	who = player


func names() -> Array[String]:
	return ["run", "stop", "steps", "gap", "high_wall", "wall_run", "canyon", "trunks", "beams", "slopes", "crawl", "start", "escape"]


func visit(station: String) -> String:
	return await call("_do_" + station)


func _start_at(title: String) -> void:
	for i in room.get_node("Stations").get_child_count():
		if room.get_node("Stations").get_child(i).name == title:
			room.go_to(i)
	who.goal = Vector3.INF
	who.way = Vector3.ZERO
	await who.wait(0.7)


func _put(at: Vector3, facing: Vector3) -> void:
	who.goal = Vector3.INF
	who.way = Vector3.ZERO
	who.arms.leaping = false
	who.arms.all_out = false
	who.body.place_at(Transform3D(Basis.looking_at(facing), at))
	await who.wait(0.5)


func _do_run() -> String:
	await _start_at("Run")
	if not await who.run_to(Vector3(17.6, 0, 12.4), true, 12.0):
		return "never got to the end of the track"
	await who.rest()
	return ""


## Running all out, letting go of the keys or turning back has to stop him soon.
func _do_stop() -> String:
	for what: String in ["let go", "turn back", "leap and turn back"]:
		await _put(Vector3(-17.0, 0, 12.4), Vector3.RIGHT)
		who.arms.all_out = true
		who.way = Vector3.RIGHT
		await who.wait(1.6)
		if what.begins_with("leap"):
			who.jump()
			await who.wait(0.3)
			while not who.body.is_touching():
				await who.stepped
		var from := who.body.head_position().x
		var speed := who.body.motion_velocity.x
		who.way = Vector3.ZERO if what == "let go" else Vector3.LEFT
		var until := who.clock + 3.0
		var far := 0.0
		while who.clock < until:
			await who.stepped
			far = maxf(far, who.body.head_position().x - from)
		print("        %s at %.1f m/s: goes on for %.1f m" % [what, speed, far])
		if far > 3.5:
			return "%s, and he runs on for %.1f m" % [what, far]
	await who.rest()
	return ""


func _do_steps() -> String:
	await _start_at("Steps")
	if not await who.run_to(Vector3(-19.4, 2.3, 1.6), false, 9.0):
		return "never got up the steps"
	await who.rest()
	return ""


func _do_gap() -> String:
	for wide: float in [2.0, 2.5, 3.0]:
		var z := 6.5 - (wide - 0.8) / 3.2 * 9.0
		# Short gaps from standing at the edge, wide ones with a run-up.
		await _put(Vector3(-14.95 if wide < 1.4 else -15.75, 0.7, z), Vector3.RIGHT)
		if not await who.leap_to(Vector3(-14.6 + wide + 0.8, 0.7, z), wide > 3.2, 4.0):
			return "could not leap %.1f m" % wide
		await who.rest(0.4)
	return ""


func _do_high_wall() -> String:
	for high: float in [1.0, 1.5, 2.5, 3.3]:
		var x := -16.0 + (high - 0.8) / 2.7 * 9.0
		await _put(Vector3(x, 0, -5.4), Vector3.FORWARD)
		if not await who.climb(Vector3.FORWARD, high, high > 3.0):
			return "could not get up where it is %.1f m high" % high
		await who.rest(0.4)
	return ""


func _do_climb() -> String:
	for panel: Array in [["straight", -5.3], ["leaning back", -3.05], ["leaning over", -0.8]]:
		await _put(Vector3(panel[1], 0, -8.2), Vector3.FORWARD)
		if not await who.climb(Vector3.FORWARD, 5.0):
			return "could not climb the %s wall" % panel[0]
		await who.rest(0.5)
	return ""


## Runs at the blue wall at an angle, leaps and keeps steering along it.
func _do_wall_run() -> String:
	var stats: MoveStats = room.get_node("Stats")
	for hard: bool in [false, true]:
		await _put(Vector3(-14.0, 0, 12.4), Vector3.RIGHT)
		stats.clear()
		who.arms.all_out = hard
		who.way = Vector3(1, 0, 0.4).normalized()
		var until := who.clock + 4.0
		while who.clock < until and who.body.head_position().z < 13.9:
			await who.stepped
		who.jump()
		await who.wait(5.0)
		print("        %s: %.1f m along the wall" % ["all out" if hard else "normal", stats.best_wall_run])
		if stats.best_wall_run < 4.0:
			return "only got %.1f m along the wall" % stats.best_wall_run
	await who.rest()
	return ""


func _do_canyon() -> String:
	await _start_at("Canyon")
	await _put(Vector3(4.75, 0, -11.5), Vector3.FORWARD)
	who._look = Vector3(0, 1, -1).normalized()
	who.arms.leaping = true
	var until := who.clock + 5.0
	var top := 0.0
	var low_since := who.clock - 1.0
	while who.clock < until and top < 5.6:
		await who.stepped
		if who.body.head_position().y > 1.1:
			low_since = who.clock
		elif who.clock - low_since > 0.4:
			who.jump()
			low_since = who.clock
		top = maxf(top, who.body.head_position().y)
	await who.rest()
	return "" if top > 5.5 else "only got %.1f m up the canyon" % top


func _do_trunks() -> String:
	for trunk: Array in [[0.3, 10.3, -7.0, 4.6], [0.5, 12.9, -7.4, 5.0], [0.8, 10.6, -11.0, 5.4], [1.2, 13.3, -11.8, 5.4]]:
		await _put(Vector3(trunk[1], 0, trunk[2] + trunk[0] / 2 + 0.7), Vector3.FORWARD)
		var top := 0.0
		who.way = Vector3.FORWARD
		who.tilt = 0.6
		var until := who.clock + 5.0
		while who.clock < until and top < trunk[3]:
			await who.stepped
			top = maxf(top, who.body.head_position().y)
		await who.rest(0.6)
		if top < trunk[3]:
			return "only got %.1f m up the trunk that is %.1f m thick" % [top, trunk[0]]
	return ""


func _do_beams() -> String:
	for i in 4:
		await _put(Vector3(9.1, 0.6, -2.9 + i), Vector3.RIGHT)
		if not await who.run_to(Vector3(14.6, 0.6, -2.9 + i), false, 4.0):
			return "fell off beam %d" % (i + 1)
		await who.rest(0.3)
	return ""


func _do_slopes() -> String:
	for ramp: Array in [[15, 8.25], [30, 10.15], [45, 12.05], [60, 13.95]]:
		await _put(Vector3(ramp[1], 0, 0.6 if ramp[0] == 15 else 3.0), Vector3.BACK)
		if not await who.run_to(Vector3(ramp[1], 1.9, 9.0), false, 5.0):
			return "could not get up the %d degree slope" % ramp[0]
		await who.rest(0.3)
	who.arms.lifted = true
	await _put(Vector3(8.2, 1.9, 9.0), Vector3.LEFT)
	who.arms.lifted = false
	await who.run_to(Vector3(7.0, 1.6, 9.0), false, 2.0)
	who.arms.lifted = true
	await who.rest(2.0)
	who.arms.lifted = false
	return "" if who.body.global_position.y < 0.3 else "did not slide down the slide"


func _do_crawl() -> String:
	await _start_at("Crawl")
	if not await who.run_to(Vector3(-0.8, 0, 9.0), false, 7.0):
		return "got stuck in the tunnels"
	await _put(Vector3(-7.4, 0, 7.0), Vector3.FORWARD)
	for i in 7:
		var side := 0.55 if i % 2 == 0 else -0.55
		if not await who.run_to(Vector3(-7.4 + side, 0, 5.8 - i * 1.5), false, 3.0):
			return "got stuck at weaving post %d" % (i + 1)
	await who.rest()
	return ""


func _do_start() -> String:
	await _start_at("Start")
	for i in 14:
		var turn := -TAU * i / 12.0 + PI / 2
		await who.run_to(Vector3(cos(turn) * 2.1, 0, 0.4 + sin(turn) * 2.1), false, 2.0)
	await who.rest()
	return ""


## Throws him at the outer walls from high up, all the way round. Nobody may get out.
func _do_escape() -> String:
	var put_back := [0]
	var count := func() -> void: put_back[0] += 1
	for i in 24:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0)
		for high: float in [5.0, 9.0]:
			await _put(Vector3(way.x * 17.0, high, way.z * 11.0), way)
			who.body.placed.connect(count)
			who.body.launch(way * 12.0 + Vector3.UP * 5.0)
			await who.wait(1.6)
			who.body.placed.disconnect(count)
			var at := who.body.head_position()
			if put_back[0] > 0 or absf(at.x) > 21.0 or absf(at.z) > 15.0:
				return "got out towards %.1v from %.0f m high" % [way, high]
	return ""
