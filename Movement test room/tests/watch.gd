extends Node3D
## Shows the test player going round the room, over and over, seen from behind.
##
##     godot --path . --resolution 1190x1240 --position 5,80 res://tests/watch.tscn -- [station ...] [shots=folder]

var _room: TestRoom
var _who: TestPlayer
var _camera: Camera3D
var _shots := ""
var _angle := 0.0


func _ready() -> void:
	var wanted: Array[String] = []
	var once := false
	for word in OS.get_cmdline_user_args():
		if word.begins_with("shots="):
			_shots = word.get_slice("=", 1)
		elif word == "once":
			once = true
		else:
			wanted.append(word)
	_room = load("res://room/test_room.tscn").instantiate()
	add_child(_room)
	var player := _room.player
	player.get_node("PcControls").free()
	player.get_node("Look").first_person = false
	_who = TestPlayer.new(player)
	add_child(_who)
	_camera = Camera3D.new()
	_camera.fov = 60
	_camera.near = 0.05
	_camera.far = 200
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _shots:
		_take_shots()
	var tour := Tour.new(_room, _who)
	while true:
		for station in (wanted if wanted else tour.names()):
			DisplayServer.window_set_title("Testing: " + station.replace("_", " "))
			var problem := await tour.visit(station)
			print("%s: %s" % [station, problem if problem else "fine"])
		if once:
			break
	get_tree().quit()


func _process(delta: float) -> void:
	var look: LemurLook = _who.body.get_node("Look")
	var head := look.head_now().origin
	var going := _who.body.motion_velocity
	if Vector2(going.x, going.z).length() > 0.8:
		_angle = lerp_angle(_angle, atan2(-going.x, -going.z), 1.0 - exp(-2.0 * delta))
	var back := Basis(Vector3.UP, _angle + 0.55) * Vector3(0, 0.9, 3.0)
	var ray := PhysicsRayQueryParameters3D.create(head, head + back * 1.08, LemurBody.WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var far := 1.0
	if hit:
		far = clampf(head.distance_to(hit.position) / (back.length() * 1.08) - 0.06, 0.25, 1.0)
	var spot := head + back * far
	_camera.global_position = spot if _camera.global_position.distance_to(spot) > 5.0 else _camera.global_position.lerp(spot, 1.0 - exp(-7.0 * delta))
	_camera.look_at(head + Vector3.DOWN * 0.1)


func _take_shots() -> void:
	DirAccess.make_dir_recursive_absolute(_shots)
	var count := 0
	while true:
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%03d.jpg" % [_shots, count], 0.85)
		count += 1
