extends SceneTree
## Sends the test player round every obstacle in the real room and says which ones he managed.
##
##     godot --headless --fixed-fps 90 --path . -s tests/check_room.gd -- [station ...] [v]

func _initialize() -> void:
	var wanted: Array[String] = []
	var verbose := false
	for word in OS.get_cmdline_user_args():
		if word == "v":
			verbose = true
		else:
			wanted.append(word)
	var room: TestRoom = load("res://room/test_room.tscn").instantiate()
	root.add_child(room)
	await process_frame
	var player := room.player
	player.get_node("PcControls").free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var who := TestPlayer.new(player)
	root.add_child(who)
	if verbose:
		var count := [0]
		who.stepped.connect(func() -> void:
			count[0] += 1
			if count[0] % 6 == 0:
				var h := player.head_position()
				var plan := ""
				for i in 2:
					var hold := who.arms._holds[i]
					plan += "." if hold == null else ("w" if hold.on_wall else "g")
				print("  %.2f head %.2v vel %.1v touch %s%s plan %s wall %.1v gap %.2f shove %s" % [who.clock, h, player.velocity,
						"L" if player.hands[0].touching else "-", "R" if player.hands[1].touching else "-", plan, who.arms._wall, who.arms._gap, who.arms.is_shoving()]))
	var tour := Tour.new(room, who)
	var problems := 0
	for station in (wanted if wanted else tour.names()):
		var started := who.clock
		var problem := await tour.visit(station)
		problems += int(problem != "")
		print("%s %s (%.0f s)%s" % ["FAIL" if problem else "ok  ", station, who.clock - started, ": " + problem if problem else ""])
	print("%d problems" % problems)
	quit(mini(problems, 1))
