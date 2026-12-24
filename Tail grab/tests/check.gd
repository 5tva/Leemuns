extends SceneTree
## Plays the tail through everything that could go wrong and says what failed.
## Run: Godot --headless --path . --fixed-fps 90 --script res://tests/check.gd

const FPS := 90.0

var room: Node3D
var player: CharacterBody3D
var tail: TailGrab
var failed := 0
var passed := 0
var bars: Array[StaticBody3D] = []
var hardest := 0.0


func _initialize() -> void:
	run()


func run() -> void:
	room = load("res://try_room.tscn").instantiate()
	root.add_child(room)
	player = room.get_node("Player")
	tail = room.get_node("Player/TailGrab")
	for node in room.get_children():
		if node is StaticBody3D:
			node.queue_free()
	await wait(3)
	await test_nothing_near()
	await test_low_bar()
	await test_tail_shape()
	await test_let_go()
	await test_switch()
	await test_put_elsewhere()
	await test_bar_vanishes()
	await test_button_first()
	await test_wall_between()
	await test_not_holdable()
	await test_next_bar_wins()
	await test_swing_into_wall()
	await test_flybys()
	await test_slopes()
	await test_turning_while_hanging()
	await test_moving_bar()
	await test_long_swing()
	await test_mirrored_bar()
	await test_grabbing_again()
	await test_headset()
	await test_removed_while_holding()
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func ok(good: bool, what: String) -> void:
	if good:
		passed += 1
		print("  ok    ", what)
	else:
		failed += 1
		print("  FAIL  ", what)


func wait(frames: int) -> void:
	for i in frames:
		await physics_frame
		await process_frame


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## Everything back to the start: no bars, no keys, him in the air where the test wants him.
func fresh(at: Vector3, speed := Vector3.ZERO, facing := PI) -> void:
	for code: Key in [KEY_E, KEY_W, KEY_S, KEY_A, KEY_D, KEY_SPACE]:
		key(code, false)
	tail.enabled = true
	await wait(2)
	for bar in bars:
		if is_instance_valid(bar):
			bar.free()
	bars.clear()
	player.gravity = 9.8
	player.movement_enabled = true
	player.global_position = at
	player.velocity = speed
	player.facing = facing
	player.look.x = facing - PI
	await wait(45)
	player.global_position = at
	player.velocity = speed
	player._before = at
	tail._last_bar = null
	tail._lines_age = 100.0


func bar(at: Vector3, length := 2.4, radius := 0.05, slope := 0.0, turned := 0.0) -> StaticBody3D:
	var made := StaticBody3D.new()
	made.add_to_group("tail_grabbable")
	var shape := CollisionShape3D.new()
	var tube := CylinderShape3D.new()
	tube.radius = radius
	tube.height = length
	shape.shape = tube
	made.add_child(shape)
	made.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(turned)) * Basis(Vector3.BACK, PI / 2.0 + deg_to_rad(slope)), at)
	room.add_child(made)
	bars.append(made)
	return made


func wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var made := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	made.add_child(shape)
	made.position = at
	room.add_child(made)
	bars.append(made)
	return made


## Where the tail pieces are in the world, from what was last laid out.
func pieces() -> PackedVector3Array:
	var out := PackedVector3Array()
	var frame := tail._drawn()
	for p in tail._shape:
		out.append(frame * p)
	return out


# ----------------------------------------------------------------

func test_nothing_near() -> void:
	print("nothing near")
	await fresh(Vector3(0, 0, 0))
	key(KEY_E, true)
	await wait(30)
	ok(tail.state == TailGrab.IDLE and player.movement_enabled, "holding E with no bar does nothing")
	ok(not tail._fur.shown, "he keeps his own tail")


func test_low_bar() -> void:
	print("hanging from the low bar")
	await fresh(Vector3(0, 5, 0))
	wall(Vector3(0, 3.5, 0), Vector3(10, 1, 10))
	bar(Vector3(0, 5.5, 0))
	player.global_position = Vector3(0, 4.0, 0)
	await wait(20)
	key(KEY_E, true)
	await wait(5)
	ok(tail.state == TailGrab.REACHING, "the tail starts out right away")
	await wait(12)
	ok(tail.state == TailGrab.HOLDING, "and holds after a moment")
	ok(player.movement_enabled == false, "normal movement is off")
	await wait(180)
	var under := tail._root().distance_to(tail._spot_in_world())
	ok(absf(under - 0.92) < 0.04, "he settles about 0.9 m under the bar (%.2f)" % under)
	ok(player.velocity.length() < 0.15, "and hangs still")
	ok(5.5 - player.head_position().y > 0.3, "his eyes are %.2f m under the bar" % (5.5 - player.head_position().y))


func test_tail_shape() -> void:
	print("the tail itself")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.4, -0.5))
	key(KEY_E, true)
	key(KEY_W, true)
	var longest := 0.0
	var shortest := INF
	var on_bar := 0.0
	var least_round := INF
	var jump := 0.0
	var last := PackedVector3Array()
	var stretch := 0.0
	var stretch_at := ""
	var on_bar_at := ""
	var least_at := ""
	var least_first := INF
	var held_for := 0
	for i in 90 * 8:
		await wait(1)
		if tail.state != TailGrab.HOLDING: continue
		held_for += 1
		var p := tail._shape
		var length := 0.0
		for k in TailFur.PIECES:
			var piece := p[k].distance_to(p[k + 1])
			length += piece
			if piece / tail._fur.cut.step > stretch:
				stretch = piece / tail._fur.cut.step
				stretch_at = "piece %d, held for %d, curl %.2f, used %.2f, first round it is %d, side %.1f, regrip %.2f" % [k, held_for, tail._curl, tail._path.used, ceili(tail._path.used / tail._fur.cut.step), tail._path.side, tail._path._regrip]
		longest = maxf(longest, length)
		shortest = minf(shortest, length)
		if tail._curl < 1.0: continue
		var spot := tail._into() * tail._spot_in_world()
		var way := tail._bar_way_in_skeleton()
		var free := tail._path.used
		var ring: float = tail._line.radius / 0.93
		for k in range(ceili(free / tail._fur.cut.step) + 1, TailFur.PIECES + 1):
			var off := p[k] - spot
			off -= way * off.dot(way)
			var miss := absf(off.length() - ring - 0.052)
			if miss > on_bar:
				on_bar = miss
				on_bar_at = "piece %d, %.3f from the bar, held for %d, used %.2f, height %.0f, regrip %.2f" % [k, off.length() - ring, held_for, free, TailSwing.height_of(tail._hung - tail._spot_in_world()), tail._path._regrip]
		var round_it := rad_to_deg((tail._fur.cut.length - free) / (ring + TailPath.GRIP))
		if held_for < 40:
			least_first = minf(least_first, round_it)
		else:
			if round_it < least_round:
				least_round = round_it
				var place := tail._hung - tail._spot_in_world()
				least_at = "held for %d, height %.0f, going up %.1f, z %.2f, hung %.2f of %.2f, tail to bar %.2f, room %.2f" % [held_for, TailSwing.height_of(place), tail.swing.speed.y, place.z, place.length(), tail.swing.hang, tail._root().distance_to(tail._spot_in_world()), tail._path.room * 0.93]
		var now := pieces()
		if last.size() == now.size():
			for k in range(24, TailFur.PIECES + 1):
				jump = maxf(jump, now[k].distance_to(last[k]))
		last = now
	var whole := tail._fur.cut.length
	ok(longest < whole * 1.005 and shortest > whole * 0.985, "it keeps its length: %.3f to %.3f of %.3f" % [shortest, longest, whole])
	ok(stretch < 1.01, "no piece is ever longer than it should be (%.3f: %s)" % [stretch, stretch_at])
	ok(on_bar < 0.016, "the wrapped part lies on the bar (worst %.3f m off: %s)" % [on_bar, on_bar_at])
	ok(least_first > 70.0, "while he is caught at full stretch it is %.0f degrees round the bar" % least_first)
	ok(least_round > 110.0, "after that always at least %.0f degrees (%s)" % [least_round, least_at])
	ok(jump < 0.045, "the end of the tail never jumps (%.3f m in one frame at most)" % jump)


func test_let_go() -> void:
	print("letting go")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.35, 0))
	key(KEY_E, true)
	key(KEY_W, true)
	await wait(90 * 5)
	# Wait for the front of a swing, on the way up.
	var going := Vector3.ZERO
	for i in 400:
		await wait(1)
		going = tail.swing.speed
		if going.z < -1.0 and going.y > 1.0 and tail._hung.z < -0.4: break
	key(KEY_E, false)
	await wait(1)
	ok(tail.state == TailGrab.IDLE and player.movement_enabled, "he is free again at once")
	ok(player.velocity.length() > going.length() * 1.5, "thrown at %.1f m/s from a swing of %.1f m/s" % [player.velocity.length(), going.length()])
	ok(player.velocity.normalized().dot(going.normalized()) > 0.99, "in the way he was swinging")
	ok(player.get_collision_exceptions().size() == 1, "he can't bump into the bar he just left")
	await wait(60)
	ok(player.get_collision_exceptions().is_empty(), "a moment later he can")
	ok(not tail._fur.shown and tail._life.move_tail, "his own tail is back")


func test_switch() -> void:
	print("the switch")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	key(KEY_E, true)
	await wait(40)
	ok(tail.is_holding(), "holding")
	tail.enabled = false
	await wait(1)
	ok(not tail.is_holding() and player.movement_enabled, "switching it off lets go")
	player.global_position = Vector3(0, 8, 0)
	player.velocity = Vector3.ZERO
	await wait(20)
	ok(tail.state == TailGrab.IDLE, "and it stays off")
	tail.enabled = true
	player.global_position = Vector3(0, 8, 0)
	player.velocity = Vector3.ZERO
	key(KEY_E, false)
	await wait(1)
	key(KEY_E, true)
	await wait(25)
	ok(tail.is_holding(), "switching it on makes it work again")


func test_put_elsewhere() -> void:
	print("put somewhere else")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	key(KEY_E, true)
	await wait(40)
	player.back_to_start()
	await wait(3)
	ok(tail.state == TailGrab.IDLE and player.movement_enabled and player.velocity.length() < 0.5, "being put back lets go without a throw")
	ok(not tail._fur.shown, "the tail is his own again")


func test_bar_vanishes() -> void:
	print("the bar disappears")
	await fresh(Vector3(0, 8, 0))
	var it := bar(Vector3(0, 9.3, 0))
	key(KEY_E, true)
	await wait(40)
	ok(tail.is_holding(), "holding")
	it.free()
	await wait(60)
	ok(not tail.is_holding() and player.movement_enabled, "he falls when his bar is taken away")


func test_button_first() -> void:
	print("button held early")
	await fresh(Vector3(0, 8, 3.0))
	bar(Vector3(0, 9.0, 0))
	key(KEY_E, true)
	player.velocity = Vector3(0, 3.0, -4.5)
	var caught := false
	for i in 90:
		await wait(1)
		caught = caught or tail.is_holding()
	ok(caught, "holding E before he is near still catches the bar")


func test_wall_between() -> void:
	print("something in between")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	wall(Vector3(0, 8.9 + 0.3, 0), Vector3(3, 0.04, 3))
	player.global_position = Vector3(0, 8.0, 0)
	key(KEY_E, true)
	await wait(14)
	ok(tail.state == TailGrab.IDLE, "the tail doesn't go through a roof")


func test_not_holdable() -> void:
	print("bars it can't hold")
	for c: Array in [[0.16, 0.0, "one that is too thick"], [0.05, 70.0, "one that is too steep"]]:
		await fresh(Vector3(0, 8, 0))
		bar(Vector3(0, 9.3, 0), 2.4, c[0], c[1])
		key(KEY_E, true)
		await wait(14)
		ok(tail.state == TailGrab.IDLE, "it leaves %s alone" % c[2])


func test_next_bar_wins() -> void:
	print("two bars")
	await fresh(Vector3(0, 8, 0.0))
	bar(Vector3(0, 9.2, 0.9))
	var next := bar(Vector3(0, 9.2, -0.9))
	player.velocity = Vector3(0, 1.0, -3.0)
	key(KEY_E, true)
	await wait(30)
	ok(tail.bar == next, "flying ahead, he takes the bar ahead")


func test_swing_into_wall() -> void:
	print("a wall in the way")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	wall(Vector3(0, 8.5, -0.85), Vector3(6, 6, 0.4))
	key(KEY_E, true)
	key(KEY_W, true)
	var nearest := INF
	for i in 90 * 5:
		await wait(1)
		nearest = minf(nearest, player.global_position.z + 0.65)
	ok(nearest > 0.17, "he stops at it (%.2f m)" % nearest)
	ok(tail.is_holding(), "and keeps hold of the bar")


## Fast passes from everywhere: does the tail catch, stay sane, and stay soft?
func test_flybys() -> void:
	print("fast passes")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var caught := 0
	var tries := 60
	var wild := 0
	var highest := 0.0
	var turned := 0.0
	var worst := 0.0
	var worst_at := ""
	var quickest := 0.0
	for n in tries:
		var from_angle := rng.randf_range(-PI, PI)
		var speed := rng.randf_range(2.0, 7.5)
		var way := Vector3(sin(from_angle), 0, cos(from_angle))
		var miss := rng.randf_range(-0.25, 0.25)
		var height := rng.randf_range(0.75, 1.0)
		await fresh(Vector3(0, 30, 0), Vector3.ZERO, atan2(way.x, way.z))
		var it := bar(Vector3(0, 40, 0), 3.0, rng.randf_range(0.03, 0.1), rng.randf_range(-30, 30), rng.randf_range(0, 360))
		# He would pass this far under it if nothing happened.
		var time := 0.35
		var pass_spot := it.position + Vector3(0, -height - 0.41, 0) + way.cross(Vector3.UP) * miss
		player.global_position = pass_spot - way * speed * time - Vector3(0, 1.5 * time - 0.5 * 9.8 * time * time, 0)
		player.velocity = way * speed + Vector3(0, 1.5, 0)
		player._before = player.global_position
		var facing_before := player.global_basis
		key(KEY_E, true)
		var held := false
		var before := player.velocity
		for i in 90 * 3:
			await wait(1)
			if not player.global_position.is_finite() or not tail.swing.speed.is_finite():
				wild += 1
				break
			if tail.is_holding():
				if not held:
					quickest = maxf(quickest, player.velocity.length())
				if held:
					var felt := (tail.swing.speed - before).length() * FPS
					if felt > worst:
						worst = felt
						worst_at = "arriving at %.1f m/s, step %d" % [speed, i]
					if i > 40: highest = maxf(highest, TailSwing.height_of(tail._hung - tail._spot_in_world()))
				held = true
				before = tail.swing.speed
		if held: caught += 1
		turned = maxf(turned, facing_before.get_rotation_quaternion().angle_to(player.global_basis.get_rotation_quaternion()))
	ok(caught >= tries * 0.95, "caught %d of %d" % [caught, tries])
	ok(wild == 0, "nothing ever went wild")
	ok(highest < 90.0, "never higher than %.0f degrees, so he never loops" % highest)
	ok(turned < 0.001, "the player is never turned, only carried")
	ok(worst < 95.0, "hardest pull %.0f m/s² (%s)" % [worst, worst_at])


func test_slopes() -> void:
	print("bars at angles")
	for slope: float in [-45.0, -30.0, -15.0, 15.0, 30.0, 45.0]:
		for turned: float in [0.0, 45.0, 90.0]:
			await fresh(Vector3(0, 8, 0))
			bar(Vector3(0, 9.3, 0), 3.0, 0.05, slope, turned)
			key(KEY_E, true)
			key(KEY_W, true)
			await wait(200)
			var good := tail.is_holding()
			if not good or tail._root().distance_to(tail._spot_in_world()) > 1.25:
				ok(false, "slope %.0f turned %.0f" % [slope, turned])
	ok(true, "holds on slopes up to 45 degrees, whichever way he faces")


func test_turning_while_hanging() -> void:
	print("looking around while hanging")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	key(KEY_E, true)
	await wait(120)
	var was := player.global_position
	var moved := 0.0
	var jump := 0.0
	var last := PackedVector3Array()
	for i in 90 * 6:
		player.look.x = wrapf(player.look.x + TAU / (90.0 * 3.0), -PI, PI)
		await wait(1)
		moved = maxf(moved, player.global_position.distance_to(was))
		var now := pieces()
		if last.size() == now.size():
			for k in TailFur.PIECES + 1:
				jump = maxf(jump, now[k].distance_to(last[k]))
		last = now
	ok(moved < 0.35, "turning round twice moves him %.2f m at most" % moved)
	ok(jump < 0.10, "and the tail follows smoothly (%.3f m in one frame at most)" % jump)


func test_moving_bar() -> void:
	print("a bar that moves")
	await fresh(Vector3(0, 8, 0))
	var it := bar(Vector3(0, 9.3, 0))
	key(KEY_E, true)
	await wait(60)
	for i in 180:
		it.position.x += 0.8 / FPS
		await wait(1)
	ok(tail.is_holding() and absf(player.global_position.x - it.position.x) < 0.6, "he is carried along with it")


## High swings, kept up for a while. The tail has to stay tight, or he drops and gets jerked.
func test_long_swing() -> void:
	print("swinging as high as he can, on a bar and on a thick branch")
	for radius: float in [0.05, 0.12]:
		await fresh(Vector3(0, 8, 0))
		bar(Vector3(0, 9.3, 0), radius)
		key(KEY_E, true)
		await wait(60)
		key(KEY_W, true)
		var hardest := 0.0
		var highest := 0.0
		var loose := 0
		var before := tail.swing.speed
		for i in 90 * 10:
			await wait(1)
			hardest = maxf(hardest, (tail.swing.speed - before).length() * 90.0)
			before = tail.swing.speed
			highest = maxf(highest, TailSwing.height_of(tail._hung - tail._spot_in_world()))
			if tail.swing.pull <= 0.0: loose += 1
		ok(hardest < 30.0 and loose < 10, "%.0f cm thick: no jerks (%.0f m/s² at most, tail loose in %d steps of 900)" % [radius * 200, hardest, loose])
		ok(highest > 60.0 and highest < 85.0, "and he gets up to %.0f degrees, never over the bar" % highest)


## Some tools make rooms with mirrored shapes. Their size then reads as negative.
func test_mirrored_bar() -> void:
	print("a bar with a mirrored shape")
	await fresh(Vector3(0, 8, 0))
	var it := bar(Vector3(0, 9.3, 0))
	(it.get_child(0) as Node3D).transform = Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.BACK), Vector3.ZERO)
	key(KEY_E, true)
	await wait(90)
	ok(tail.is_holding() and tail._line.half > 1.0 and tail._line.radius > 0.04, "is as long and thick as it looks")
	ok(absf(tail._spot_in_world().x - tail._root().x) > 0.1, "and he holds it a bit to his side, out of his face")


func test_grabbing_again() -> void:
	print("letting go and grabbing again, quicker than the tail can settle")
	await fresh(Vector3(0, 8, 0))
	for i in 3:
		bar(Vector3(0, 9.3, i * 1.2))
	key(KEY_E, true)
	key(KEY_W, true)
	var jump := 0.0
	var grabs := 0
	var last := PackedVector3Array()
	for i in 90 * 8:
		if i > 90 and i % 24 == 0:
			key(KEY_E, false)
		if i > 90 and i % 24 == 8:
			key(KEY_E, true)
			grabs += 1
		if i % 180 == 100:
			player.placed.emit()
			player.movement_enabled = true
			player.global_position = Vector3(0, 8.1, 0.2)
			player.velocity = Vector3.ZERO
			last.clear()
		await wait(1)
		var now := tail._laid if tail._fur.shown else PackedVector3Array()
		if last.size() == now.size():
			for k in now.size():
				jump = maxf(jump, now[k].distance_to(last[k]))
		last = now.duplicate()
	ok(jump < 0.8, "%d times: the tail never jumps (%.2f m in one frame at most)" % [grabs, jump])


func test_headset() -> void:
	print("a pretend headset: B on the right controller, and swinging the arms")
	var hands: Array[XRControllerTracker] = []
	for side: StringName in [&"left_hand", &"right_hand"]:
		var hand := XRControllerTracker.new()
		hand.name = side
		hand.hand = XRPositionalTracker.TRACKER_HAND_LEFT if side == &"left_hand" else XRPositionalTracker.TRACKER_HAND_RIGHT
		XRServer.add_tracker(hand)
		hands.append(hand)
	var hold := func(at: Vector3) -> void:
		for i in 2:
			hands[i].set_pose(&"grip", Transform3D(Basis.IDENTITY, at + Vector3(i * 0.4 - 0.2, 0.8, -0.3)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	hold.call(Vector3.ZERO)
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	hands[0].set_input(&"by_button", true)
	await wait(20)
	ok(not tail.is_holding(), "B's place on the left hand does nothing")
	hands[0].set_input(&"by_button", false)
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	hands[1].set_input(&"by_button", true)
	await wait(150)
	ok(tail.is_holding(), "B on the right hand grabs")
	# Both arms go 25 cm along with the swing and 25 cm back, never faster than 1.1 m/s.
	var reached := 0.0
	var at := 0.0
	for i in 90 * 8:
		var way := signf(tail.swing.speed.z) if absf(tail.swing.speed.z) > 0.02 else signf(sin(i * 0.04))
		at = move_toward(at, 0.25 * way, 1.1 / FPS)
		hold.call(Vector3(0, 0, at))
		await wait(1)
		reached = maxf(reached, TailSwing.height_of(tail._hung - tail._spot_in_world()))
	ok(reached > 45.0, "swinging the arms builds up the swing, to %.0f degrees in 8 s" % reached)
	hands[1].set_input(&"by_button", false)
	await wait(2)
	ok(not tail.is_holding() and player.movement_enabled, "letting B go lets go")
	for hand in hands:
		XRServer.remove_tracker(hand)
	await wait(2)
	ok(tail._wish() == Vector3.ZERO, "without the controllers nothing pushes")


func test_removed_while_holding() -> void:
	print("taking the ability away")
	await fresh(Vector3(0, 8, 0))
	bar(Vector3(0, 9.3, 0))
	key(KEY_E, true)
	await wait(60)
	var fur := tail._fur
	tail.free()
	await wait(2)
	ok(player.movement_enabled, "he can move again")
	ok(not fur.shown, "and has his own tail back")
	ok(player.lemur.find_children("WorkingTail*", "", true, false).is_empty(), "nothing is left behind")
