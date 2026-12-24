extends Node
## Changes settings the way the panel does, closes the room, opens it again and sees whether
## they were kept. Uses its own file, so nobody's real settings are touched.
##     godot --headless --path . res://tests/check_settings.tscn

const FILE := "user://check_settings.cfg"

var _failed := 0


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	var tuning := await _open()
	var gravity := tuning.dials.filter(func(dial: Dial) -> bool: return dial.property == &"gravity")[0] as Dial
	_ok(tuning.current_set() == "Leemuns", "starts with the usual settings")
	tuning.set_dial(gravity, 7.0)
	tuning.set_ability(tuning.abilities[0], false)
	tuning.keep_favorite()
	await get_tree().create_timer(0.8).timeout
	tuning = await _open(tuning)
	_ok(is_equal_approx(tuning.body.gravity, 7.0) and not tuning.abilities[0].enabled, "a changed number and a switched off tail are kept")
	tuning.use_set("Gorilla Tag")
	_ok(tuning.current_set() == "Gorilla Tag" and tuning.body.wall_kick == 0.0, "the Gorilla Tag set")
	tuning.use_favorite()
	_ok(is_equal_approx(tuning.body.gravity, 7.0), "back to the favorite")
	var reach := tuning.ability_dials[tuning.abilities[0]][0] as Dial
	tuning.set_dial(reach, 0.9)
	tuning.use_set("Leemuns")
	_ok(is_equal_approx(tuning.body.gravity, 9.8) and not reach.is_changed() and tuning.current_set() == "Leemuns", "back to the original numbers")
	var panel := tuning.get_parent().get_node("TuningPanel") as TuningPanel
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	Input.parse_input_event(tab)
	for i in 3:
		await get_tree().process_frame
	_ok(panel._panel.visible, "Tab opens the panel")
	var before: bool = tuning.abilities[0].enabled
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text.begins_with(Tuning.ability_title(tuning.abilities[0])):
			await _click(button.get_global_rect().get_center())
	_ok(tuning.abilities[0].enabled != before, "clicking the tail switch turns the tail %s" % ("off" if before else "on"))
	var slider := panel.find_children("*", "HSlider", true, false)[0] as HSlider
	slider.value = 1.5
	_ok(is_equal_approx(tuning.dials[0].value(), 1.5), "dragging a slider changes the movement")
	await _check_board(tuning)
	print("all good" if _failed == 0 else "%d failed" % _failed)
	get_tree().quit(_failed)


## The board in the headset, worked by a pretend hand that points at it.
func _check_board(tuning: Tuning) -> void:
	tuning.use_set("Leemuns")
	tuning.set_ability(tuning.abilities[0], true)
	var board := tuning.get_parent().get_node("TuningBoard") as TuningBoard
	board.bring()
	await get_tree().process_frame
	var eyes := tuning.body.head_position()
	_ok(board.visible and board._screen.global_position.distance_to(eyes) < 1.0, "the board comes to the player")
	await _press(board, _find(board, "+"))
	_ok(is_equal_approx(tuning.dials[0].value(), tuning.dials[0].usual + tuning.dials[0].step), "+ goes one step up")
	var slider := board.pages.find_children("*", "HSlider", true, false)[0] as HSlider
	var box := slider.get_global_rect()
	await _drag(board, box.get_center(), box.end - Vector2(2, box.size.y / 2))
	_ok(is_equal_approx(tuning.dials[0].value(), tuning.dials[0].highest), "dragging a slider with the trigger")
	_ok(board.pages._hint.text == tuning.dials[0].note, "it explains what the hand points at")
	await _press(board, _find(board, "Undo"))
	_ok(is_equal_approx(tuning.dials[0].value(), tuning.dials[0].usual + tuning.dials[0].step), "undo takes the whole drag back")
	await _press(board, _find(board, "Save favorite"))
	await _press(board, _find(board, "Gorilla Tag"))
	_ok(tuning.current_set() == "Gorilla Tag", "the Gorilla Tag button")
	await _press(board, _find(board, "Tail grab"))
	await _press(board, _find(board, "Tail grab is ON"))
	_ok(not tuning.abilities[0].enabled, "the tail switch")
	await _press(board, _find(board, "Leemuns"))
	_ok(tuning.current_set() == "Leemuns", "back to the original numbers")
	await _press(board, _find(board, "My favorite"))
	_ok(is_equal_approx(tuning.dials[0].value(), tuning.dials[0].usual + tuning.dials[0].step), "back to the favorite")
	await _press(board, _find(board, "Close"))
	_ok(not board.visible, "the close button")


func _find(board: TuningBoard, text: String) -> Vector2:
	for button: Button in board.pages.find_children("*", "Button", true, false):
		if button.text == text and button.is_visible_in_tree():
			return button.get_global_rect().get_center()
	_ok(false, "there is a button " + text)
	return Vector2.ZERO


func _press(board: TuningBoard, at: Vector2) -> void:
	await _drag(board, at, at)


func _drag(board: TuningBoard, from: Vector2, to: Vector2) -> void:
	for step: Array in [[from, 0.0], [from, 1.0], [to, 1.0], [to, 0.0], [to, 0.0]]:
		var flat: Vector2 = (step[0] - Vector2(BoardPages.SIZE) / 2.0) * TuningBoard.METRES_PER_PIXEL
		var spot := board._screen.to_global(Vector3(flat.x, -flat.y, 0))
		var hand := board._screen.to_global(Vector3(0.2, -0.2, 0.5))
		var aim := Transform3D(Basis.looking_at(spot - hand), hand)
		var away := Transform3D(Basis.looking_at(hand - spot), hand)
		for i in 3:
			board.point([away, aim], [0.0, step[1]], 0.5)
		await get_tree().process_frame


func _open(last: Tuning = null) -> Tuning:
	if last:
		last.get_parent().free()
	var room: Node = load("res://room/test_room.tscn").instantiate()
	room.get_node("Tuning").save_path = FILE
	add_child(room)
	await get_tree().process_frame
	return room.get_node("Tuning")


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = at
		click.global_position = at
		click.pressed = down
		get_viewport().push_input(click, true)
		await get_tree().process_frame


func _ok(good: bool, what: String) -> void:
	print("  ok    " if good else "  FAIL  ", what)
	_failed += 0 if good else 1
