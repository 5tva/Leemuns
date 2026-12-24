extends SceneTree
## Hangs him from every kind of bar and makes a picture sheet: one row for each bar, seen from the side
## and from behind. -- out.png
const Studio := preload("res://tests/studio.gd")

## Radius, slope and turn of each bar, in metres and degrees.
const BARS := [[0.03, 0.0, 0.0], [0.10, 30.0, 0.0], [0.12, -45.0, 0.0], [0.05, 0.0, 90.0], [0.10, 30.0, 90.0], [0.07, -20.0, 45.0]]
## Seconds after pressing E. He starts pushing at 1.0.
const MOMENTS := [0.14, 1.0, 2.3, 2.8, 3.3]

var held := {}


func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run()


func key(code: Key, down: bool) -> void:
	held[code] = down
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func run() -> void:
	var room: Node3D = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	var player: CharacterBody3D = room.get_node("Player")
	var tail: TailGrab = room.get_node("Player/TailGrab")
	await process_frame
	for node in room.get_children():
		if node is StaticBody3D and node.position.y > 0.3:
			node.queue_free()
	var view := SubViewport.new()
	view.size = Vector2i(400, 400)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	view.world_3d = room.get_world_3d()
	var camera := Camera3D.new()
	camera.fov = 34
	view.add_child(camera)
	camera.current = true
	await process_frame
	var shots := []
	for kind: Array in BARS:
		var bar := Studio.bar(kind[0], 3.0)
		bar.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(kind[2])) * Basis(Vector3.BACK, PI / 2.0 + deg_to_rad(kind[1])), Vector3(0, 2.6, -3))
		room.add_child(bar)
		tail._lines_age = 100.0
		player.global_position = Vector3(0, 1.35, -3)
		player.velocity = Vector3.ZERO
		player.facing = PI
		player.look = Vector2(0.0, -0.18)
		key(KEY_E, true)
		var time := 0.0
		var next := 0
		while next < MOMENTS.size():
			await physics_frame
			time += 1.0 / Engine.physics_ticks_per_second
			if time > 1.0 and not held.get(KEY_W, false):
				key(KEY_W, true)
			for code: Key in held:
				if held[code] and not Input.is_physical_key_pressed(code):
					key(code, true)
			if time >= MOMENTS[next]:
				next += 1
				for from: Vector3 in [Vector3(-1, 0.1, 0.12), Vector3(-0.35, 0.3, 1.0)]:
					var middle := player.global_position + Vector3(0, 0.8, 0)
					camera.look_at_from_position(middle + from.normalized() * 4.0, middle)
					view.render_target_update_mode = SubViewport.UPDATE_ONCE
					await RenderingServer.frame_post_draw
					var picture := view.get_texture().get_image()
					picture.convert(Image.FORMAT_RGB8)
					shots.append(picture)
		print("bar %.2f slope %.0f turned %.0f: holding %s, swing %.0f deg, %.0f degrees round it, tail to bar %.2f" % [kind[0], kind[1], kind[2], tail.is_holding(), TailSwing.height_of(tail._hung - tail._spot_in_world()), rad_to_deg((tail._fur.cut.length - tail._path.used) / (kind[0] / 0.93 + TailPath.GRIP)), tail._root().distance_to(tail._spot_in_world())])
		key(KEY_E, false)
		key(KEY_W, false)
		await physics_frame
		await physics_frame
		bar.free()
	Studio.sheet(shots, MOMENTS.size() * 2).save_png(OS.get_cmdline_user_args()[0])
	quit()
