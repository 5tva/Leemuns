extends SceneTree
## Plays the try room by itself, over and over, to watch while the tail is being worked on.
## Run: Godot --path . --resolution 1190x1240 --position 1210,80 --script res://tests/show.gd

func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run()


func run() -> void:
	var room: Node3D = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	await process_frame
	var player: CharacterBody3D = room.get_node("Player")
	room.get_node("Help").text = "Tail grab, being tested. The lemur is playing by himself."
	var pilot: Node = load("res://tests/pilot.gd").new()
	pilot.player = player
	pilot.tail = room.get_node("Player/TailGrab")
	pilot.fast_enough = [2.7, 2.7, 2.7, 2.7, 3.45]
	room.add_child(pilot)
	# Watch from the side, a little behind.
	var camera := Camera3D.new()
	camera.fov = 45
	room.add_child(camera)
	camera.current = true
	var middle := player.global_position + Vector3(0, 1.0, -0.6)
	var args := OS.get_cmdline_user_args()  # out.png and seconds: only take a picture then
	var frames := 0
	while true:
		await process_frame
		frames += 1
		if args.size() > 1 and frames > float(args[1]) * 90.0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(args[0])
			quit()
			return
		var to := player.global_position + Vector3(0, 1.0, -0.6)
		middle = middle.lerp(to, 1.0 - exp(-4.0 * root.get_process_delta_time())) if middle.distance_to(to) < 5.0 else to
		camera.look_at_from_position(middle + Vector3(-3.6, 0.7, 2.6), middle)
