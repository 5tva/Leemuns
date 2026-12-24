extends SceneTree
## What does the tail cost? Times whole frames with his own tail and with the working one, in the same
## place, and the script part on its own. Run in a window with --disable-vsync.

func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run()


func frames(seconds: float) -> float:
	var from := Time.get_ticks_usec()
	var count := 0
	while Time.get_ticks_usec() - from < seconds * 1e6:
		await process_frame
		count += 1
	return (Time.get_ticks_usec() - from) / 1000.0 / count


func run() -> void:
	var room: Node3D = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	await process_frame
	var player: CharacterBody3D = room.get_node("Player")
	var tail: TailGrab = room.get_node("Player/TailGrab")
	var mesh: Mesh = tail._fur._body.mesh if tail._fur else null
	await frames(0.5)
	mesh = tail._fur._body.mesh
	print("lemur: %d corners, %d triangles; working tail: %d corners, %d triangles" % [
		mesh.surface_get_array_len(0), mesh.surface_get_array_index_len(0) / 3,
		tail._fur.cut.mesh.surface_get_array_len(0), tail._fur.cut.mesh.surface_get_array_index_len(0) / 3])
	player.global_position = Vector3(0, 0.2, -2.35)
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	for round_number in 3:
		event.pressed = false
		Input.parse_input_event(event.duplicate())
		await frames(1.0)
		var before := await frames(2.0)
		event.pressed = true
		Input.parse_input_event(event.duplicate())
		await frames(1.0)
		var during := await frames(2.0)
		print("whole frame: %.2f ms with his own tail, %.2f ms holding (%s)" % [before, during, tail.is_holding()])
	var t := Time.get_ticks_usec()
	for i in 500: tail._process(0.0)
	print("the tail script itself: %.0f us a frame" % ((Time.get_ticks_usec() - t) / 500.0))
	t = Time.get_ticks_usec()
	for i in 500: tail._step(0.0001)
	print("one step of the swing: %.0f us" % ((Time.get_ticks_usec() - t) / 500.0))
	t = Time.get_ticks_usec()
	TailFur._cut_out(tail._fur._body.mesh, tail._fur._own_skin)
	print("cutting the tail out, once: %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	quit()
