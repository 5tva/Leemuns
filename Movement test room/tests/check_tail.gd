extends SceneTree
## Plays the tail bars of the finished room with the real keys and says what works.
## Copy to the room's tests folder and run without a window:
##   Godot --headless --path . --fixed-fps 90 --script res://tests/check_tail.gd

var room: TestRoom
var player: LemurBody
var tail: TailGrab
var failed := 0


func _initialize() -> void:
	run()


func run() -> void:
	room = load("res://room/test_room.tscn").instantiate()
	root.add_child(room)
	await wait(5)
	player = room.player
	tail = player.get_node_or_null("TailGrab")
	if tail == null:
		ok(false, "a TailGrab node sits right under the player")
		quit(1)
		return
	tail.enabled = true
	await check_switch()
	await check_practice_bar()
	await check_start_pad()
	await check_row()
	print("all good" if failed == 0 else "%d failed" % failed)
	quit(failed)


func ok(good: bool, what: String) -> void:
	print("  ok    " if good else "  FAIL  ", what)
	failed += 0 if good else 1


func wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame
		await process_frame


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func put(at: Vector3) -> void:
	for code: Key in [KEY_E, KEY_W, KEY_SPACE]:
		key(code, false)
	player.get_node("PcControls").face(0.0, 0.0)
	player.place_at(Transform3D(Basis.IDENTITY, at))


func bar(title: String) -> Node3D:
	return room.get_node("Tail bars/" + title)


func check_switch() -> void:
	var boards := room.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is Tuning)
	if boards.is_empty():
		ok(false, "there is no Tuning node in the room yet, so no switch either")
	for board: Tuning in boards:
		ok(tail in board.abilities and board.ability_dials[tail].size() == TailGrab.DIALS.size(), "the board has a switch and dials for it")
	for on: bool in [false, true]:
		tail.enabled = on
		put(bar("Bar 1").global_position + Vector3(0, -0.95, 0.05))
		await wait(1)
		key(KEY_E, true)
		await wait(40)
		ok(tail.is_holding() == on, "switched %s, E %s" % ["on" if on else "off", "grabs" if on else "does nothing"])


func check_practice_bar() -> void:
	var practice := bar("Practice bar")
	var under := Vector3(practice.global_position.x, 0, practice.global_position.z + 0.1)
	put(under)
	await wait(60)
	key(KEY_E, true)
	await wait(200)
	var standing := tail.is_holding()
	print("        practice bar at %.2f m: %s" % [practice.global_position.y, "he can grab it standing on the ground" if standing else "too high to grab standing, he has to hop"])
	if not standing:
		put(under)
		await wait(60)
		key(KEY_SPACE, true)
		await wait(8)
		key(KEY_E, true)
		await wait(60)
		key(KEY_SPACE, false)
		await wait(900)  # a swing takes about ten seconds to die out by itself
	ok(tail.is_holding() and player.velocity.length() < 0.3, "he hangs from the practice bar, his eyes %.2f m under it, moving %.2f m/s" % [practice.global_position.y - player.head_position().y, player.velocity.length()])


func check_start_pad() -> void:
	put(Vector3(bar("Start pad").global_position.x, 0.9, bar("Start pad").global_position.z + 0.3))
	await wait(60)
	key(KEY_W, true)
	await wait(20)
	key(KEY_SPACE, true)
	await wait(4)
	key(KEY_E, true)
	await wait(100)
	ok(tail.is_holding() and tail.bar.name == "Bar 1", "running and jumping off the start pad gets him to the first bar")


## Swings along the whole row, letting go 25 degrees up once he is fast enough for the gap ahead.
func check_row() -> void:
	put(bar("Bar 1").global_position + Vector3(0, -0.95, 0.05))
	await wait(1)
	key(KEY_E, true)
	key(KEY_W, true)
	var enough := {"Bar 4": 3.0, "Bar 5": 3.2}
	var bars: Array[String] = []
	var bottom := 0.0
	var since := 0.0
	var time := 0.0
	while time < 40.0 and bars.size() < 7:
		await wait(1)
		time += 1.0 / 90.0
		since += 1.0 / 90.0
		if tail.is_holding():
			if bars.is_empty() or bars[-1] != tail.bar.name:
				bars.append(tail.bar.name)
				bottom = 0.0
			var place := tail._hung - tail._spot_in_world()
			var speed := tail.swing.speed
			if absf(place.z) < 0.15:
				bottom = -speed.z
			if place.z < 0.0 and speed.z < 0.0 and speed.y > 0.0 and TailSwing.height_of(place) > 25.0 \
					and bottom >= enough.get(String(tail.bar.name), 2.7):
				key(KEY_E, false)
				since = 0.0
				if bars.size() == 6:
					break
		elif since > 0.14:
			key(KEY_E, true)
			if player.on_ground and not bars.is_empty():
				break
	ok(bars.size() == 6, "from bar to bar: %s in %.1f s" % [", ".join(bars), time])
	key(KEY_E, false)
	key(KEY_W, false)
	for i in 180:
		await wait(1)
		if player.on_ground or player.is_touching():
			break
	var past := bar("Landing pad").global_position.z - player.head_position().z
	print("        then he comes down %.1f m %s the middle of the landing pad" % [absf(past), "past" if past > 0.0 else "before"])
