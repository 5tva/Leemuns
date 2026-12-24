extends Node3D
## Takes pictures of the room from fixed spots, to check how it looks.
##
##     godot --path . res://tests/pictures.tscn -- shots=folder [name ...]

## Name: where the camera is and what it looks at.
const SPOTS := {
	"start": [Vector3(0, 0.75, 6.4), Vector3(0, 0.6, -10)],
	"above": [Vector3(0, 12.5, 14.0), Vector3(0, 0, -2)],
	"wall_run": [Vector3(-15.6, 1.1, 12.2), Vector3(-6, 1.2, 14.0)],
	"wall_run_side": [Vector3(-3, 1.3, 9.9), Vector3(-1.5, 1.2, 15)],
	"signs_south": [Vector3(-12.3, 0.8, 12.9), Vector3(-12.2, 0.75, 10.7)],
	"steep": [Vector3(-3.4, 0.9, -4.4), Vector3(-3.2, 1.9, -11)],
	"high_wall": [Vector3(-13.6, 0.9, -4.4), Vector3(-11.6, 1.4, -9)],
	"canyon": [Vector3(4.3, 0.8, -2.4), Vector3(5.2, 1.4, -9)],
	"trunks": [Vector3(9.2, 0.8, -3.7), Vector3(11.6, 1.7, -9)],
	"beams": [Vector3(7.2, 1.0, -3.6), Vector3(11.8, 0.4, -1.2)],
	"slopes": [Vector3(9.6, 1.0, 1.4), Vector3(11.4, 0.9, 9)],
	"tail": [Vector3(18.2, 1.0, 11.6), Vector3(19.0, 1.5, 0)],
	"steps": [Vector3(-16.9, 1.0, 10.9), Vector3(-19.4, 0.9, 4)],
	"gap": [Vector3(-13.6, 1.3, 8.6), Vector3(-13.0, 0.4, 0)],
	"crawl": [Vector3(-11.2, 0.8, 7.0), Vector3(-6, 0.5, 8.6)],
	"board": [Vector3(0, 0.75, 4.6), Vector3(0, 0.75, 2.4)],
}


func _ready() -> void:
	var folder := ""
	var wanted: Array[String] = []
	for word in OS.get_cmdline_user_args():
		if word.begins_with("shots="):
			folder = word.get_slice("=", 1)
		else:
			wanted.append(word)
	var room: Node3D = load("res://room/test_room.tscn").instantiate()
	add_child(room)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var camera := Camera3D.new()
	camera.fov = 72
	camera.near = 0.05
	camera.far = 200
	add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(folder)
	for i in 8:
		await get_tree().process_frame
	for title: String in SPOTS:
		if wanted and title not in wanted:
			continue
		camera.look_at_from_position(SPOTS[title][0], SPOTS[title][1])
		camera.make_current()
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [folder, title], 0.9)
	if wanted.is_empty() or "panel" in wanted:
		room.get_node("TuningPanel").open(true)
		room.player.get_node("PcControls/Eyes").make_current()
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/panel.jpg" % folder, 0.9)
	if wanted.is_empty() or "settings_board" in wanted:
		room.get_node("TuningPanel").open(false)
		var board: TuningBoard = room.get_node("TuningBoard")
		for i in 60:
			await get_tree().process_frame
		board.bring()
		camera.fov = 58
		camera.global_position = room.player.head_position()
		camera.look_at(board.global_position)
		camera.make_current()
		for page: String in board.pages._pages:
			board.pages.show_page(page)
			board._draw_again()
			board.tuning.set_dial(board.tuning.dials[3], 8.4)
			var aim := Transform3D(Basis.IDENTITY, camera.global_position + camera.global_basis * Vector3(0.2, -0.25, -0.2))
			aim = aim.looking_at(board._screen.to_global(Vector3(0.05, 0.1, 0)))
			for i in 9:
				board.point([Transform3D(Basis(Vector3.UP, PI), aim.origin), aim], [0.0, 0.0], 0.5)
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/settings_board_%s.jpg" % [folder, page.to_lower().replace(" ", "_")], 0.92)
	get_tree().quit()
