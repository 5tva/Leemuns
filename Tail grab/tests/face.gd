extends SceneTree
## Does the tail ever get in his face? Flies him past many bars and along rows of them, and measures in
## every frame how much of the middle of his view the tail covers and how deep it goes into his head.
## Run: Godot --headless --path . --fixed-fps 90 --script res://tests/face.gd
## Add `-- fly`, `-- row`, `-- swing` or `-- look` for just that part, and `why` for where the worst frame was.

const EYES := Vector3(0, 0.967, 0.174)  # in the lemur's resting pose
const HEAD := [["Head", Vector3(0.0, 0.03, 0.03), Vector3(0.0, 0.13, 0.03), 0.13], ["Head", Vector3(0.0, 0.08, 0.10), Vector3(0.0, 0.08, 0.17), 0.09]]

var room: Node3D
var player: CharacterBody3D
var tail: TailGrab
var rays := PackedVector3Array()
var held: Array[StaticBody3D] = []
var frames := 0
var most := {}  # for each situation: [worst cover, frames over a third, frames over two thirds, deepest in the head, biggest jump]
var last := PackedVector3Array()
var before := [0, 0.0, 0.0, 0.0]


func _initialize() -> void:
	run()


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func bar(at: Vector3, radius := 0.05, slope := 0.0, turned := 0.0) -> void:
	var made := StaticBody3D.new()
	made.add_to_group("tail_grabbable")
	var shape := CollisionShape3D.new()
	var tube := CylinderShape3D.new()
	tube.radius = radius
	tube.height = 2.4
	shape.shape = tube
	made.add_child(shape)
	made.transform = Transform3D(Basis(Vector3.UP, turned) * Basis(Vector3.BACK, PI / 2.0 + deg_to_rad(slope)), at)
	room.add_child(made)
	held.append(made)


func fresh() -> void:
	for code: Key in [KEY_E, KEY_W]: key(code, false)
	for one in held: one.free()
	held.clear()
	player.movement_enabled = true
	for i in 50:
		player.global_position = Vector3(0, 40, 0)
		player.velocity = Vector3.ZERO
		await physics_frame
		await process_frame
	last.clear()
	tail._lines_age = 100.0
	tail._last_bar = null


func look(what: String) -> void:
	if not most.has(what): most[what] = [0.0, 0, 0, 0.0, 0.0, 0, "", ""]
	var log: Array = most[what]
	log[5] += 1
	if not tail._fur or not tail._fur.shown:
		last.clear()
		return
	var skeleton := tail._skeleton
	var head := skeleton.find_bone("Head")
	var frame := skeleton.get_bone_global_pose(head)
	var eyes := frame * skeleton.get_bone_global_rest(head).affine_inverse() * EYES
	var ahead := (frame.basis * skeleton.get_bone_global_rest(head).basis.inverse()).orthonormalized()
	var points := tail._laid
	var hit := 0
	for ray in rays:
		var to := eyes + ahead * ray * 2.0
		for k in range(4, points.size() - 1):
			var near := Geometry3D.get_closest_points_between_segments(eyes, to, points[k], points[k + 1])
			if near[0].distance_to(near[1]) < tail._fur.cut.thick[k]:
				hit += 1
				break
	var cover := float(hit) / rays.size()
	if cover > log[0]:
		log[0] = cover
		log[6] = "state %d shown %.2f curl %.2f" % [tail.state, tail._shown, tail._curl]
	if cover > 0.33: log[1] += 1
	if cover > 0.66: log[2] += 1
	for part: Array in HEAD:
		for k in range(4, points.size()):
			var near := Geometry3D.get_closest_point_to_segment(points[k], frame * (part[1] as Vector3), frame * (part[2] as Vector3))
			log[3] = maxf(log[3], part[3] + tail._fur.cut.thick[k] * 0.5 - near.distance_to(points[k]))
	if last.size() == points.size():
		var jump := 0.0
		for k in points.size(): jump = maxf(jump, points[k].distance_to(last[k]))
		if jump > log[4]:
			log[4] = jump
			log[7] = "state %d after %d, shown %.2f after %.2f, curl %.2f after %.2f, side %.2f after %.2f, his tail root %s after %s" % [tail.state, before[0], tail._shown, before[1], tail._curl, before[2], tail._path.side, before[3], points[0].snapped(Vector3.ONE * 0.01), last[0].snapped(Vector3.ONE * 0.01)]
	before = [tail.state, tail._shown, tail._curl, tail._path.side]
	last = points.duplicate()


func run() -> void:
	for x: float in [-0.7, -0.5, -0.3, -0.1, 0.1, 0.3, 0.5, 0.7]:
		for y: float in [-0.6, -0.4, -0.2, 0.0, 0.2, 0.4, 0.6]:
			rays.append(Vector3(x, y, 1.0).normalized())
	room = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	player = room.get_node("Player")
	tail = room.get_node("Player/TailGrab")
	for node in room.get_children():
		if node is StaticBody3D: node.queue_free()
	for i in 3: await process_frame
	var parts := {"fly": fly, "row": along_row, "swing": swing_high, "look": look_round}
	var asked := OS.get_cmdline_user_args()
	for part: String in parts:
		if parts.keys().all(func(it: String) -> bool: return not it in asked) or part in asked:
			await (parts[part] as Callable).call()
	for what: String in most:
		var log: Array = most[what]
		print("%-40s %4d frames: covers at most %3.0f%% of his view, over a third in %d, over two thirds in %d; %4.1f cm into his head; moves %2.0f cm in one frame" % [what, log[5], log[0] * 100.0, log[1], log[2], maxf(log[3], 0.0) * 100.0, log[4] * 100.0])
		if "why" in OS.get_cmdline_user_args(): print("      cover: %s\n      move: %s" % [log[6], log[7]])
	quit()


func fly() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for n in 40:
		await fresh()
		var speed := rng.randf_range(1.5, 6.5)
		var facing := rng.randf_range(-PI, PI)
		var way := Vector3(sin(facing), 0, cos(facing))
		var at := Vector3(0, 60, 0)
		bar(at, rng.randf_range(0.03, 0.09), rng.randf_range(-25, 25), facing + rng.randf_range(-0.5, 0.5))
		player.global_position = at + way.cross(Vector3.UP) * rng.randf_range(-0.3, 0.3) - way * speed * 0.35 + Vector3(0, -rng.randf_range(1.0, 1.6), 0)
		player.velocity = way * speed + Vector3(0, rng.randf_range(0.0, 3.0), 0)
		player._before = player.global_position
		player.facing = facing
		player.look.x = facing - PI
		key(KEY_E, true)
		for i in 150:
			await physics_frame
			await process_frame
			look("flying at a bar")


func along_row() -> void:
	# Along a row, letting go and grabbing again.
	for angle: float in [15.0, 20.0, 25.0, 30.0, 40.0]:
		await fresh()
		for i in 7: bar(Vector3(0, 60, -2.2 * i))
		player.global_position = Vector3(0, 58.7, 0.1)
		player._before = player.global_position
		player.facing = PI
		player.look.x = 0.0
		key(KEY_E, true)
		key(KEY_W, true)
		var bottom := 0.0
		var since := 0.0
		for i in 90 * 9:
			await physics_frame
			await process_frame
			since += 1.0 / 90.0
			look("along a row")
			if tail.is_holding():
				var place := tail._hung - tail._spot_in_world()
				var fast := tail.swing.speed
				if absf(place.z) < 0.15: bottom = -fast.z
				if place.z < 0.0 and fast.z < 0.0 and fast.y > 0.0 and bottom > 2.7 and TailSwing.height_of(place) > angle:
					key(KEY_E, false)
					since = 0.0
					bottom = 0.0
			elif since > 0.12: key(KEY_E, true)
			if player.global_position.y < 50.0: break


func swing_high() -> void:
	# Swinging high while looking up, down and to the sides.
	for turned: float in [0.0, 15.0, 30.0, 45.0, 60.0, -15.0, -30.0, -45.0, -60.0]:
		for pitch: float in ([0.0, 0.5, -0.5] if turned == 0.0 else [0.0]):
			await fresh()
			bar(Vector3(0, 60, 0), 0.05, 0.0, deg_to_rad(turned))
			player.global_position = Vector3(0, 58.6, 0.1)
			player._before = player.global_position
			player.facing = PI
			player.look = Vector2(0.0, pitch)
			key(KEY_E, true)
			for i in 90 * 6:
				if i == 60: key(KEY_W, true)
				await physics_frame
				await process_frame
				if i > 30: look("swinging, bar turned %.0f" % turned)


func look_round() -> void:
	for quick: float in [0.8, 1.3, 1.7, 2.4, 3.5]:
		for wide: float in [0.6, 1.2]:
			await fresh()
			bar(Vector3(0, 60, 0))
			player.global_position = Vector3(0, 58.6, 0.1)
			player._before = player.global_position
			player.facing = PI
			player.look = Vector2.ZERO
			key(KEY_E, true)
			for i in 90 * 9:
				# Swing up looking ahead, then keep the swing going while his head goes left and right.
				var turn := sin(maxf(i / 90.0 - 3.0, 0.0) * quick) * wide
				player.look.x = turn
				if i == 30: key(KEY_W, true)
				await physics_frame
				await process_frame
				if i > 30: look("looking %.0f degrees aside, %.0f a second" % [rad_to_deg(wide), rad_to_deg(wide * quick)])


