extends Node3D
## Plays a pat wherever a hand lands. Harder landings are louder.

## A paw that skips along a surface lands again and again. Only the first of those counts.
const SKIP := 0.12

@export var body: LemurBody

var _last := [-1.0, -1.0]
var _clock := 0.0

@onready var _players: Array[AudioStreamPlayer3D] = [$Left, $Right]


func _ready() -> void:
	body.hand_landed.connect(_on_hand_landed)
	body.ticked.connect(func(delta: float) -> void: _clock += delta)


func _on_hand_landed(hand_index: int, at: Vector3, speed: float) -> void:
	var quiet_for: float = _clock - _last[hand_index]
	_last[hand_index] = _clock
	if speed < 0.5 or quiet_for < SKIP:
		return
	var player := _players[hand_index]
	player.global_position = at
	player.volume_linear = clampf(speed / 7.0, 0.1, 1.0)
	player.pitch_scale = randf_range(0.9, 1.15)
	player.play()
