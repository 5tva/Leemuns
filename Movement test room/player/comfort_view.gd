class_name ComfortView
extends MeshInstance3D
## A shade in front of the headset's eyes. It darkens the edges of the view during fast
## movement, if the player wants that, and blinks to black around sudden teleports.

const BLINK_TIME := 0.25
## The edges start to darken at the first speed and are darkest at the second, in m/s.
const CALM_SPEED := 2.0
const FAST_SPEED := 7.0

@export var body: LemurBody
## How much of the view closes in at full speed, from 0 (off) to 1.
@export var strength := 0.0

var _blink := 0.0
var _closed := 0.0

@onready var _shade_material: ShaderMaterial = material_override


func _ready() -> void:
	set_process(VrControls.is_headset_on())
	visible = false


## Goes black at once, then fades back in.
func blink() -> void:
	_blink = 1.0


func _process(delta: float) -> void:
	# A teleport can cause a long frame, and the blink must outlast it.
	delta = minf(delta, 1.0 / 30.0)
	_blink = move_toward(_blink, 0.0, delta / BLINK_TIME)
	var speed := body.motion_velocity.length()
	var wanted := strength * clampf(inverse_lerp(CALM_SPEED, FAST_SPEED, speed), 0.0, 1.0)
	_closed = lerpf(_closed, wanted, 1.0 - exp(-delta * 8.0))
	# Covering the view costs time on a headset, so skip it when it would show nothing.
	visible = _blink > 0.0 or _closed > 0.01
	_shade_material.set_shader_parameter(&"closed", _closed)
	_shade_material.set_shader_parameter(&"blink", _blink)
