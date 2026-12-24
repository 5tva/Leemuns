class_name MoveStats
extends Node
## Measures how the lemur is moving: his speed, and his last and best leap, jump, climb and
## run along a wall.

## Little hops between strides don't count as leaps.
const REAL_JUMP := 0.35
## Nor does leaning along a wall count as running along it.
const REAL_RUN := 1.0

@export var body: LemurBody

## In metres and seconds.
var speed := 0.0
var top_speed := 0.0
var leap := 0.0
var best_leap := 0.0
var jump := 0.0
var best_jump := 0.0
var climb := 0.0
var best_climb := 0.0
var wall_run := 0.0
var best_wall_run := 0.0

var _in_air := false
var _left_at := Vector3.ZERO
var _peak := 0.0
var _heights: Array[float] = []
var _off_wall_for := 1.0
## Where he first touched the wall he is running along.
var _wall_from := Vector3.INF


func _ready() -> void:
	add_to_group("stats")
	body.ticked.connect(_measure)
	body.placed.connect(_start_over)


## Forgets the records.
func clear() -> void:
	top_speed = 0.0
	leap = 0.0
	best_leap = 0.0
	jump = 0.0
	best_jump = 0.0
	climb = 0.0
	best_climb = 0.0
	wall_run = 0.0
	best_wall_run = 0.0


## Before a teleport, so that it doesn't count as a leap.
func _start_over() -> void:
	_in_air = false
	_heights.clear()
	_wall_from = Vector3.INF
	_left_at = Vector3.INF


func _measure(delta: float) -> void:
	speed = body.motion_velocity.length()
	top_speed = maxf(top_speed, speed)
	var here := body.head_position()
	if _left_at == Vector3.INF:
		_left_at = here
		_peak = here.y
	var held := body.on_ground or body.is_touching() or not body.movement_enabled
	if held and _in_air and _peak - _left_at.y > REAL_JUMP:
		leap = Vector2(here.x - _left_at.x, here.z - _left_at.z).length()
		jump = _peak - _left_at.y
		best_leap = maxf(best_leap, leap)
		best_jump = maxf(best_jump, jump)
	if held:
		_left_at = here
		_peak = here.y
	_peak = maxf(_peak, here.y)
	_in_air = not held
	_measure_climb(here.y, delta)
	_measure_wall_run(here)


## How many metres he climbed in the last second, while his paws were on something steep.
func _measure_climb(height: float, delta: float) -> void:
	_off_wall_for += delta
	for hand in body.hands:
		if hand.touching and absf(hand.normal.y) < LemurBody.GROUND_STEEPNESS:
			_off_wall_for = 0.0
	if _off_wall_for > 0.4 or not body.movement_enabled:
		_heights.clear()
		return
	_heights.append(height)
	var second := roundi(1.0 / delta)
	if _heights.size() <= second:
		return
	climb = maxf(0.0, height - _heights[-1 - second])
	best_climb = maxf(best_climb, climb)
	if _heights.size() > second * 2:
		_heights = _heights.slice(-second - 1)


## From his first touch of a wall to his last, until he is back on the ground.
func _measure_wall_run(here: Vector3) -> void:
	var on_wall := false
	var on_ground := body.on_ground or not body.movement_enabled
	for hand in body.hands:
		if hand.touching:
			on_wall = on_wall or absf(hand.normal.y) < LemurBody.GROUND_STEEPNESS
			on_ground = on_ground or hand.normal.y >= LemurBody.GROUND_STEEPNESS
	if on_ground:
		_wall_from = Vector3.INF
	elif on_wall:
		if _wall_from == Vector3.INF:
			_wall_from = here
		var far := Vector2(here.x - _wall_from.x, here.z - _wall_from.z).length()
		if far > REAL_RUN:
			wall_run = far
			best_wall_run = maxf(best_wall_run, far)
