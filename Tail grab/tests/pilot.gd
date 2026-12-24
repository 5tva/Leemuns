extends Node
## Plays the try room by itself with pretend keys: runs, jumps, catches the first bar of the row and
## swings along it. Used to show the tail off, and to check that the gaps can really be crossed.

signal finished(bars: int)

const TailSwingScript := preload("res://tail_grab/tail_swing.gd")

var player: CharacterBody3D
var tail: Node
## Lets go when the swing is this far up in front, in degrees...
var let_go_at := 32.0
## ...and was at least this fast at the bottom, in m/s. The last entry counts for all further bars.
var fast_enough := [2.7]
## The bars he has held since the start, by their place along the row.
var held_bars: Array[float] = []
var falls := 0
var last_try: Array[float] = []

var _keys := {}
var _since := 0.0
var _bottom := 0.0
var _time := 0.0
var _rest := 0.0


func _ready() -> void:
	process_physics_priority = -100
	begin()


func begin() -> void:
	for code: Key in [KEY_W, KEY_E, KEY_SPACE]:
		press(code, false)
	held_bars.clear()
	player.back_to_start()
	player.global_position = Vector3(0, 0.02, -3.1)
	player.facing = PI
	player.look = Vector2(0.0, -0.12)
	_time = 0.0
	_since = 0.0
	_rest = 0.6


func press(code: Key, down: bool) -> void:
	_keys[code] = down
	if Input.is_physical_key_pressed(code) == down:
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _physics_process(delta: float) -> void:
	_time += delta
	_since += delta
	if _rest > 0.0:
		_rest -= delta
		return
	press(KEY_W, true)
	if tail.is_holding():
		press(KEY_SPACE, false)
		var place: Vector3 = tail._hung - tail._spot_in_world()
		var along: float = tail.bar.global_position.z
		if held_bars.is_empty() or absf(held_bars[-1] - along) > 0.1:
			held_bars.append(along)
			_bottom = 0.0
		var speed: Vector3 = tail.swing.speed
		if absf(place.z) < 0.15:
			_bottom = -speed.z
		var enough: float = fast_enough[mini(held_bars.size() - 1, fast_enough.size() - 1)]
		if place.z < 0.0 and speed.z < 0.0 and speed.y > 0.0 and _bottom >= enough and TailSwingScript.height_of(place) > let_go_at:
			press(KEY_E, false)
			_since = 0.0
		return
	if player.is_on_floor():
		if held_bars.size() > 0 and _since > 0.3:
			falls += 1
			last_try = held_bars.duplicate()
			finished.emit(held_bars.size())
			begin()
			return
		press(KEY_SPACE, player.global_position.z < -3.75)
	else:
		press(KEY_SPACE, false)
		press(KEY_E, _since > 0.14)
