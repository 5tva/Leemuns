extends SceneTree
## Plays the try room with pretend key presses and makes a picture strip of it, seen from the side.
## -- out.png [which] [first second] [seconds between pictures] [pictures]
const Studio := preload("res://tests/studio.gd")

var room: Node3D
var player: CharacterBody3D
var tail: Node
var time := 0.0
var actions: Array = []
var turn_at := INF
var held := {}


func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run()


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var which := args[1] if args.size() > 1 else "low"
	var first := float(args[2]) if args.size() > 2 else 0.0
	var apart := float(args[3]) if args.size() > 3 else 0.1
	var many := int(args[4]) if args.size() > 4 else 24
	var wide := args.size() > 5 and args[5] == "back"
	room = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	player = room.get_node("Player")
	tail = room.get_node("Player/TailGrab")
	await process_frame
	match which:
		"low":  # stand under the low bar, hang, build up, let go
			player.global_position = Vector3(0, 0, -2.35)
			actions = [[0.2, KEY_E, true], [0.9, KEY_W, true], [5.6, KEY_E, false], [5.6, KEY_W, false]]
		"jump":  # run and jump at the high row, catch, let go on the way up, catch the next
			player.global_position = Vector3(0, 0, -3.2)
			actions = [[0.0, KEY_W, true], [0.35, KEY_SPACE, true], [0.45, KEY_SPACE, false], [0.5, KEY_E, true],
				[1.55, KEY_E, false], [1.75, KEY_E, true], [2.75, KEY_E, false], [2.95, KEY_E, true]]
		"turn":  # hang from the low bar, swing, then look the other way and keep swinging
			player.global_position = Vector3(0, 0, -2.35)
			player.facing = PI
			actions = [[0.2, KEY_E, true], [0.9, KEY_W, true]]
			turn_at = 3.0
	for post in room.get_children():  # they only get in the way of the camera
		if post is StaticBody3D and not post.is_in_group("tail_grabbable") and post.position.y > 0.3:
			post.visible = false
	var view := SubViewport.new()
	view.size = Vector2i(420, 420)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	view.world_3d = room.get_world_3d()
	var camera := Camera3D.new()
	camera.fov = 38
	view.add_child(camera)
	camera.current = true
	var shots := []
	var next := first
	var tick := 0
	while shots.size() < many and time < 30.0:
		await physics_frame
		time += 1.0 / Engine.physics_ticks_per_second
		tick += 1
		while actions.size() > 0 and time >= actions[0][0]:
			var a: Array = actions.pop_front()
			held[a[1]] = a[2]
			key(a[1], a[2])
		for code: Key in held:  # macOS lets go of every key when another window comes to the front
			if held[code] and not Input.is_physical_key_pressed(code):
				key(code, true)
		if time > turn_at and time < turn_at + 0.8:
			player.look.x += PI / 0.8 / Engine.physics_ticks_per_second
		if time >= next:
			next += apart
			var middle := player.global_position + Vector3(0, 0.75, 0)
			var from := Vector3(-1, 0.08, 0.0)
			if wide: from = Vector3(-0.55, 0.12, 0.85)
			if args.size() > 5 and args[5] == "front": from = Vector3(0.45, 0.10, -0.9)
			camera.look_at_from_position(middle + from.normalized() * 4.2, middle)
			if args.size() > 5 and args[5] == "eyes":  # what he sees himself, about as wide as a headset
				camera.fov = 96
				camera.near = 0.03
				camera.global_transform = Transform3D(Basis(Vector3.UP, player.facing + PI), player.head_position())
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			var picture := view.get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			shots.append(picture)
			print("%.2f  state %d  at %s  speed %.2f  swing %.0f deg  tail to bar %.2f" % [time, tail.state, player.global_position.snapped(Vector3.ONE * 0.01), player.velocity.length(), TailSwing.height_of(tail._hung - tail._spot_in_world()) if tail.state == 2 else 0.0, tail._root().distance_to(tail._spot_in_world()) if tail.bar else 0.0])
	Studio.sheet(shots, 8).save_png(args[0])
	quit()
