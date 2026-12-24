extends SceneTree
## Can he swing along the whole row by himself? Says which bars he reached on each try.

func _initialize() -> void:
	run()


func run() -> void:
	var room: Node3D = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	await process_frame
	var tail: TailGrab = room.get_node("Player/TailGrab")
	for angle: float in [12.0, 16.0, 20.0, 24.0, 28.0, 32.0, 36.0, 40.0, 44.0]:
		var pilot: Node = load("res://tests/pilot.gd").new()
		pilot.player = room.get_node("Player")
		pilot.tail = tail
		pilot.let_go_at = angle
		pilot.fast_enough = [2.7, 2.7, 2.7, 2.7, 3.45]
		room.add_child(pilot)
		for i in 90 * 40:
			await physics_frame
			await process_frame
			if pilot.falls > 0: break
			if pilot.held_bars.size() >= 7: break
		print("let go at %.0f degrees: bars %s in %.1f s, fell %d" % [angle, (pilot.last_try if pilot.falls else pilot.held_bars).map(func(z: float) -> String: return "%.1f" % z), pilot._time, pilot.falls])
		pilot.free()
	quit()
