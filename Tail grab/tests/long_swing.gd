extends "res://tests/face.gd"
## Swings as high as he can for a long time, in different ways. The tail should stay tight, so he never
## drops and gets jerked, and he should never come close to the bar.
## Run: Godot --headless --path . --fixed-fps 90 --script res://tests/long_swing.gd

func run() -> void:
	room = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	player = room.get_node("Player")
	tail = room.get_node("Player/TailGrab")
	for node in room.get_children():
		if node is StaticBody3D: node.queue_free()
	for i in 3: await process_frame
	for radius: float in [0.03, 0.05, 0.12]:
		for how: String in ["holding W", "W and S in turn", "W, then nothing", "W while looking round"]:
			await fresh()
			bar(Vector3(0, 60, 0), radius)
			player.global_position = Vector3(0, 58.6, 0.1)
			player._before = player.global_position
			player.facing = PI
			player.look = Vector2.ZERO
			key(KEY_E, true)
			var highest := 0.0
			var nearest := INF
			var furthest := 0.0
			var slack := 0
			var hardest := 0.0
			var fastest := 0.0
			var before_speed := Vector3.ZERO
			var tops := []
			var top := 0.0
			var side := 0.0
			for i in 90 * 16:
				var pushing := i > 60 and (how != "W, then nothing" or i < 60 + 90 * 6)
				var back := how == "W and S in turn" and tail.is_holding() and tail.swing.speed.z > 0.0
				key(KEY_W, pushing and not back)
				key(KEY_S, pushing and back)
				if how == "W while looking round": player.look.x = sin(maxf(i / 90.0 - 4.0, 0.0) * 1.3) * 0.8
				await physics_frame
				await process_frame
				if i < 60 or not tail.is_holding(): continue
				var place := tail._hung - tail._spot_in_world()
				var speed := tail.swing.speed
				highest = maxf(highest, TailSwing.height_of(place))
				nearest = minf(nearest, place.length())
				furthest = maxf(furthest, place.length())
				if tail.swing.pull <= 0.0: slack += 1
				if i > 62: hardest = maxf(hardest, (speed - before_speed).length() * 90.0)
				before_speed = speed
				fastest = maxf(fastest, speed.length())
				if signf(place.z) != side and side != 0.0:
					tops.append(int(top))
					top = 0.0
				side = signf(place.z)
				top = maxf(top, TailSwing.height_of(place))
			key(KEY_W, false)
			key(KEY_S, false)
			print("bar %2.0f cm, %-22s highest %3.0f deg, %.2f to %.2f m from the bar, tail loose in %3d of 1380, hardest %3.0f m/s2, fastest %.1f m/s, tops %s" % [radius * 200, how, highest, nearest, furthest, slack, hardest, fastest, tops.slice(4, 22)])
	quit()
