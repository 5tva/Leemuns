extends SceneTree
## Is the working tail the same as his own tail at the moment they swap? Compares pictures.
const Studio := preload("res://tests/studio.gd")

func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run()

func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var studio := Studio.new(self)
	var lemur: Node3D = load("res://lemur.tscn").instantiate()
	studio.view.add_child(lemur)
	var life := lemur.get_node("Life")
	life.set_process(false)
	life.seed_for_testing(3)
	await process_frame
	for i in 200:
		lemur.position.x = 0.4 * sin(i * 0.1)
		life.step(1.0 / 60.0)
	lemur.position = Vector3.ZERO
	var before := Time.get_ticks_usec()
	var fur := TailFur.new(lemur.skeleton)
	print("cutting out took ms ", (Time.get_ticks_usec() - before) / 1000.0, "  tail length ", fur.cut.length, " piece ", fur.cut.step, " verts ", fur.cut.mesh.surface_get_array_len(0), " others ", fur.cut.others.size())
	print("thick ", fur.cut.thick)
	var shots := []
	for from: Vector3 in [Vector3(-3.4, 1.0, -0.3), Vector3(1.6, 1.4, -3.0)]:
		fur.show(false)
		var a: Image = await studio.shoot(from, Vector3(0.1, 0.8, -0.3))
		fur.show(true)
		fur.lay(fur.own_shape())
		var b: Image = await studio.shoot(from, Vector3(0.1, 0.8, -0.3))
		var diff := Image.create(a.get_width(), a.get_height(), false, Image.FORMAT_RGB8)
		var worst := 0.0
		var many := 0
		for y in a.get_height():
			for x in a.get_width():
				var p := a.get_pixel(x, y)
				var q := b.get_pixel(x, y)
				var d := maxf(absf(p.r - q.r), maxf(absf(p.g - q.g), absf(p.b - q.b)))
				worst = maxf(worst, d)
				if d > 0.12: many += 1
				diff.set_pixel(x, y, Color(d, d, d))
		print("pixels that differ clearly: ", many, " of ", a.get_width() * a.get_height(), " worst ", worst)
		shots.append_array([a, b, diff])
	Studio.sheet(shots, 3).save_png(out)
	quit()
