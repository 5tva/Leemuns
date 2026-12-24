extends SceneTree
## Close-ups of the tail closing round a bar, and what he sees himself.
## -- out.png [bar radius] [hang length] [tilt] [angle]
const Studio := preload("res://tests/studio.gd")
const SIZE := 0.93

func _initialize() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	run()

func number(i: int, normal: float) -> float:
	var args := OS.get_cmdline_user_args()
	return float(args[i]) if args.size() > i else normal

func run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var radius := number(1, 0.05)
	var hang := number(2, 0.9)
	var tilt := deg_to_rad(number(3, 0.0))
	var angle := deg_to_rad(number(4, 0.0))
	var studio := Studio.new(self, Vector2i(520, 520))
	var lemur: Node3D = load("res://lemur.tscn").instantiate()
	studio.view.add_child(lemur)
	lemur.scale = Vector3.ONE * SIZE
	lemur.get_node("Life").set_process(false)
	await process_frame
	var bar := Studio.bar(radius, 2.4)
	studio.view.add_child(bar)
	bar.basis = Basis(Vector3.BACK, PI / 2.0 + tilt)
	var fur := TailFur.new(lemur.skeleton)
	var path := TailPath.new(fur)
	fur.show(true)
	var into: Transform3D = lemur.skeleton.global_transform.affine_inverse()
	var shots := []
	var at: Vector3 = lemur.skeleton.global_transform * fur.root().origin + Vector3(0.18, hang * cos(angle), -hang * sin(angle))
	bar.position = at
	path.start((into.basis * bar.global_basis.y).normalized())
	for curl: float in [0.0, 0.3, 0.6, 1.0]:
		fur.lay(path.hold(into * at, (into.basis * bar.global_basis.y).normalized(), radius / SIZE, curl))
		shots.append(await studio.shoot(at + Vector3(-1.5, 0.35, 0.35), at))
	for from: Vector3 in [Vector3(0.9, 0.8, 1.1), Vector3(0.6, -0.5, 1.2), Vector3(-0.5, 0.6, -1.3), Vector3(1.5, 0.1, 0.1)]:
		shots.append(await studio.shoot(at + from, at))
	# What he sees: level, looking ahead, and looking up at the bar.
	studio.camera.fov = 95
	studio.camera.near = 0.03
	for swing: float in [0.0, -30.0, -45.0, -65.0]:
		var a := deg_to_rad(swing)
		at = lemur.skeleton.global_transform * fur.root().origin + Vector3(0.18, hang * cos(a), -hang * sin(a))
		bar.position = at
		fur.lay(path.hold(into * at, (into.basis * bar.global_basis.y).normalized(), radius / SIZE, 1.0))
		var eyes: Vector3 = lemur.skeleton.global_transform * (lemur.rest("LeftEye").origin * Vector3(0, 1, 1) + Vector3(0, 0.0, 0.05))
		shots.append(await studio.shoot(eyes, eyes + Vector3(0, 0.25, 1)))
	Studio.sheet(shots, 4).save_png(out)
	quit()
