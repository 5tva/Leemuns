class_name TuningBoard
extends Node3D
## The settings inside the headset: a wooden board on a striped post. Y on the left hand puts it
## in front of the player or takes it away. Point at it with either hand and pull the trigger.
## Nothing bumps into it, so it is never in the way of the movement being tried.

## How far from the eyes it stands and how far below them its middle is, in metres.
const AWAY := 0.85
const BELOW := 0.08
const NEAREST := 0.5
## Lower than this above the ground it would sink into it.
const LOWEST := 0.4
const METRES_PER_PIXEL := 0.00084
const POST := 2.5
## Further away than this, Y brings it here instead of closing it.
const NEARBY := 1.6
## How far the trigger has to be pulled to press, and let go to release.
const PULLED := 0.6
const RELEASED := 0.35
## How quickly the dot follows the hand. It smooths out trembling.
const STEADY := 22.0
## A change takes a few frames to be laid out and drawn.
const SETTLE_FRAMES := 5

@export var tuning: Tuning
@export var body: LemurBody

var pages: BoardPages
## Which hand points, the pixel it points at, and whether its trigger is pulled.
var hand := LemurBody.RIGHT
var pointing_at := Vector2.INF
var pressing := false

var _screen: Node3D
var _view: SubViewport
var _beam: MeshInstance3D
var _dot: MeshInstance3D
var _click: AudioStreamPlayer3D
var _aims: Array[XRController3D] = []
var _was_pulled: Array[bool] = [false, false]
var _hovered: Control
var _frames_to_draw := 0


func _ready() -> void:
	visible = false
	set_process(false)
	if VrControls.is_headset_on():
		for tracker: StringName in [&"left_hand", &"right_hand"]:
			var aim := XRController3D.new()
			aim.tracker = tracker
			aim.pose = &"aim"
			body.get_node("VrControls").add_child(aim)
			_aims.append(aim)
		build.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("bring_board") and VrControls.is_headset_on():
		var to_board := global_position - body.head_position()
		var ahead := -(body.global_basis * body.head_pose.basis).z
		if visible and to_board.length() < NEARBY and to_board.dot(ahead) > 0.0:
			close()
		else:
			bring()


func _process(delta: float) -> void:
	var from: Array[Transform3D] = []
	var pulls: Array[float] = []
	for aim in _aims:
		from.append(aim.global_transform)
		pulls.append(aim.get_float("trigger") if aim.get_has_tracking_data() else 0.0)
	if from:
		point(from, pulls, delta)
	if _frames_to_draw > 0:
		_frames_to_draw -= 1
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Puts the board in front of the player's eyes, whichever way they look.
func bring() -> void:
	build()
	var eyes := body.head_position()
	var ahead := -(body.global_basis * body.head_pose.basis).z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized() if Vector2(ahead.x, ahead.z).length() > 0.05 else -body.global_basis.z
	var space := get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(eyes, eyes + ahead * (AWAY + 0.1), LemurBody.WORLD))
	var away := maxf(NEAREST, eyes.distance_to(wall.position) - 0.1) if wall else AWAY
	var at := eyes + ahead * away + Vector3.DOWN * BELOW
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(eyes + ahead * away, at + Vector3.DOWN * LOWEST, LemurBody.WORLD))
	if ground:
		at.y = maxf(at.y, ground.position.y + LOWEST)
	global_transform = Transform3D(Basis.looking_at(-ahead, Vector3.UP, true), at)
	_screen.look_at(eyes, Vector3.UP, true)
	visible = true
	set_process(true)
	_draw_again()


func close() -> void:
	_let_go()
	visible = false
	set_process(false)


## Works the board with two hands: where each points from (along -Z) and how far its trigger is
## pulled. The hand that pulled last does the pointing.
func point(from: Array[Transform3D], pulls: Array[float], delta: float) -> void:
	var spots: Array[Vector2] = [_spot(from[0]), _spot(from[1])]
	var pulled: Array[bool] = [false, false]
	for i in 2:
		pulled[i] = pulls[i] > (RELEASED if _was_pulled[i] else PULLED)
	if not pressing:
		var other := 1 - hand
		if _is_on(spots[other]) and (not _is_on(spots[hand]) or (pulled[other] and not _was_pulled[other])):
			hand = other
			pointing_at = Vector2.INF
	var spot := spots[hand]
	if pressing and spot == Vector2.INF:
		spot = pointing_at
	if pressing or _is_on(spot):
		var fresh := pointing_at == Vector2.INF
		var was := pointing_at
		pointing_at = spot if fresh else was.lerp(spot, 1.0 - exp(-STEADY * delta))
		pointing_at = pointing_at.clamp(Vector2.ZERO, Vector2(BoardPages.SIZE) - Vector2.ONE)
		if fresh or not was.is_equal_approx(pointing_at):
			_send_move(Vector2.ZERO if fresh else pointing_at - was)
		if pulled[hand] and not _was_pulled[hand]:
			pressing = true
			pages.pull(true)
			_send_button(true)
			_click.play()
			_buzz(0.5, 0.03)
		elif pressing and not pulled[hand]:
			_let_go()
	elif pointing_at != Vector2.INF:
		pointing_at = Vector2.INF
		_send_move(Vector2.ZERO)
	_was_pulled = pulled
	_show_beam()


## Where on the board a hand points, in pixels, or INF if it points away from it.
func _spot(from: Transform3D) -> Vector2:
	var here := _screen.global_transform.affine_inverse() * from
	var way := -here.basis.z
	if here.origin.z <= 0.0 or way.z >= -0.05:
		return Vector2.INF
	var hit := here.origin - way * here.origin.z / way.z
	return Vector2(hit.x, -hit.y) / METRES_PER_PIXEL + Vector2(BoardPages.SIZE) / 2.0


func _is_on(spot: Vector2) -> bool:
	return spot != Vector2.INF and Rect2(Vector2.ZERO, BoardPages.SIZE).has_point(spot)


func _let_go() -> void:
	if pressing:
		pressing = false
		_send_button(false)
		pages.pull(false)


func _send_move(by: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = pointing_at if pointing_at != Vector2.INF else Vector2(-100, -100)
	event.global_position = event.position
	event.relative = by
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressing else 0
	_view.push_input(event, true)
	var now := _view.gui_get_hovered_control()
	if now != _hovered:
		_hovered = now
		if now is Button and not pressing:
			_buzz(0.15, 0.01)
	_draw_again()


func _send_button(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pointing_at
	event.global_position = pointing_at
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	_view.push_input(event, true)
	_draw_again()


func _buzz(strength: float, seconds: float) -> void:
	if _aims:
		_aims[hand].trigger_haptic_pulse("haptic", 0.0, strength, seconds, 0.0)


## From his paw to a dot on the board.
func _show_beam() -> void:
	_dot.visible = pointing_at != Vector2.INF
	_beam.visible = _dot.visible
	if not _dot.visible:
		return
	var flat := (pointing_at - Vector2(BoardPages.SIZE) / 2.0) * METRES_PER_PIXEL
	_dot.position = Vector3(flat.x, -flat.y, 0.003)
	_dot.scale = Vector3.ONE * (0.7 if pressing else 1.0)
	var end := _dot.global_position
	var start := body.hands[hand].position
	var along := end - start
	if along.length() < 0.02:
		_beam.visible = false
		return
	var up := along.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	_beam.global_transform = Transform3D(Basis(side, along, side.cross(up)), (start + end) / 2.0)


## The board is only drawn when something on it changed, which saves time on a headset.
func _draw_again() -> void:
	_frames_to_draw = SETTLE_FRAMES


func build() -> void:
	if pages:
		return
	var across := Vector2(BoardPages.SIZE) * METRES_PER_PIXEL
	_view = SubViewport.new()
	_view.size = BoardPages.SIZE
	_view.disable_3d = true
	_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	pages = BoardPages.new(tuning)
	_view.add_child(pages)
	pages.close_wanted.connect(close)
	tuning.changed.connect(_draw_again)

	_screen = Node3D.new()
	add_child(_screen)
	var frame := SmoothShapes.new()
	frame.solid = false
	frame.material = &"wood"
	frame.color = Color("8a5a34")
	frame.plank(across + Vector2.ONE * 0.075, 0.045, 0.05, 0.016)
	_add_mesh(_screen, frame.mesh(_find_material))
	var face := QuadMesh.new()
	face.size = across
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.disable_fog = true
	paint.albedo_texture = _view.get_texture()
	face.material = paint
	_add_mesh(_screen, face).position.z = 0.0005

	# Longer than needed: the rest is in the ground.
	var post := SmoothShapes.new()
	post.solid = false
	post.material = &"wood"
	var rings := []
	for i in roundi(POST / 0.12):
		rings.append([i * 0.12, Color("2c2622") if i % 2 else Color("efe6d3")])
	post.pole(Vector3(0, -POST, -0.09), Vector3(0, 0.1, -0.09), 0.035, 0.035, rings)
	_add_mesh(self, post.mesh(_find_material))

	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = BoardPages.CHANGED
	var ball := SphereMesh.new()
	ball.radius = 0.008
	ball.height = 0.016
	ball.radial_segments = 16
	ball.rings = 8
	ball.material = glow
	_dot = _add_mesh(_screen, ball)
	var stick := CylinderMesh.new()
	stick.top_radius = 0.0015
	stick.bottom_radius = 0.003
	stick.height = 1.0
	stick.radial_segments = 8
	stick.rings = 0
	stick.material = glow
	_beam = _add_mesh(self, stick)
	_dot.visible = false
	_beam.visible = false

	_click = AudioStreamPlayer3D.new()
	_click.stream = preload("res://audio/click.wav")
	_click.volume_db = -8.0
	_screen.add_child(_click)


func _add_mesh(on: Node3D, mesh: Mesh) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(shown)
	return shown


func _find_material(title: StringName) -> Material:
	return load("res://shared/%s.tres" % title)
