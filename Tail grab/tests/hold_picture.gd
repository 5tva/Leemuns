extends SceneTree
## Pictures of the tail holding a bar at different points of the swing, with how close it gets to his body.
## -- out.png [bar radius] [hang length in metres] [tilt of the bar in degrees] [sideways offset]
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
	var aside := number(4, 0.18)
	var studio := Studio.new(self, Vector2i(420, 520))
	var lemur: Node3D = load("res://lemur.tscn").instantiate()
	studio.view.add_child(lemur)
	lemur.scale = Vector3.ONE * SIZE
	lemur.get_node("Life").set_process(false)
	await process_frame
	for side: String in ["Left", "Right"]:
		var hand: Transform3D = lemur.rest(side + "Hand")
		hand.origin += Vector3(-0.06 if side == "Left" else 0.06, 0.02, 0.10)
		lemur.reach(side, hand)
	var bar := Studio.bar(radius, 2.4)
	studio.view.add_child(bar)
	bar.basis = Basis(Vector3.BACK, PI / 2.0 + tilt)
	var fur := TailFur.new(lemur.skeleton)
	var path := TailPath.new(fur)
	fur.show(true)
	var shots := []
	var angles := [70, 45, 20, 0, -15, -30, -45, -65]
	var rows := [Vector3(-1, 0.15, 0.0), Vector3(-0.45, 0.25, -1), Vector3(0.5, 0.2, 1)]
	var pictures := {}
	for angle: int in angles:
		var a := deg_to_rad(angle)
		var from_root := Vector3(aside, hang * cos(a), -hang * sin(a))  # plus: he is in front of the bar
		var at: Vector3 = lemur.skeleton.global_transform * fur.root().origin + from_root
		bar.position = at
		var into: Transform3D = lemur.skeleton.global_transform.affine_inverse()
		path.start((into.basis * bar.global_basis.y).normalized())
		var before := Time.get_ticks_usec()
		var points := path.hold(into * at, (into.basis * bar.global_basis.y).normalized(), radius / SIZE, 1.0)
		var middle := Time.get_ticks_usec()
		fur.lay(points)
		var after := Time.get_ticks_usec()
		var length := 0.0
		for k in TailFur.PIECES: length += points[k].distance_to(points[k + 1])
		print("angle %4d  to the bar %.2f of %.2f  round it %.0f degrees  laid length %.3f  path %d us, laying %d us  %s" % [angle, path.used, fur.cut.length, rad_to_deg((fur.cut.length - path.used) / (radius / SIZE + TailPath.GRIP)), length, middle - before, after - middle, closest(lemur, points, fur)])
		for r in rows.size():
			var look := Vector3(0.0, 0.72, 0.0)
			pictures[[r, angle]] = await studio.shoot(look + rows[r].normalized() * 4.3, look)
	for r in rows.size():
		for angle: int in angles:
			shots.append(pictures[[r, angle]])
	Studio.sheet(shots, angles.size()).save_png(out)
	quit()

## The smallest gap between the middle of the tail and his skin, and where.
func closest(lemur: Node3D, points: PackedVector3Array, fur: TailFur) -> String:
	var s: Skeleton3D = lemur.skeleton
	var mesh: MeshInstance3D = fur._body
	var arrays := mesh.mesh.surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var skin := fur._own_skin
	var carry := []
	var tail := []
	for i in skin.get_bind_count():
		var joint := String(skin.get_bind_name(i))
		tail.append(joint.begins_with("Tail"))
		carry.append(s.get_bone_global_pose(s.find_bone(joint)) * skin.get_bind_pose(i))
	var least := INF
	var piece := 0
	var who := ""
	for v in range(0, spots.size(), 3):
		var p := Vector3.ZERO
		var mine := 0.0
		for j in 4:
			var b := bones[v * 4 + j]
			if tail[b]: mine += weights[v * 4 + j]
			p += (carry[b] * spots[v]) * weights[v * 4 + j]
		if mine > 0.0: continue
		for k in range(5, 31):
			var gap := p.distance_to(points[k]) - fur.cut.thick[k]
			if gap < least:
				least = gap
				piece = k
				who = String(skin.get_bind_name(bones[v * 4]))
	return "gap to his skin %.3f at piece %d (%s)" % [least, piece, who]
