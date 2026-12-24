class_name SlapButton
extends Area3D
## A button in the world. Slap it with a hand, or look at it and click on PC.

signal pressed

const LAYER := 1 << 4
const CLICK_RANGE := 3.5
const WAIT := 0.35
const HIGH := 0.17
const INK := Color("33241a")

@export var text := "":
	set(value):
		text = value
		if is_node_ready():
			_label.text = value
@export var width := 0.2
## Lit up, for a choice that is on.
@export var lit := false:
	set(value):
		lit = value
		if is_node_ready():
			_cap.material_override = LIT if lit else PLAIN

var _wait := 0.0

@onready var _label: Label3D = $Label
@onready var _cap: MeshInstance3D = $Cap

const PLAIN := preload("res://shared/button.tres")
const LIT := preload("res://shared/button_lit.tres")


func _ready() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(width, HIGH, 0.12)
	$Shape.shape = box
	_cap.mesh = RoundedBox.make(Vector3(width, HIGH, 0.06), 0.028)
	_label.text = text
	lit = lit
	body_entered.connect(func(_hand: Node3D) -> void: press())


func press() -> void:
	if _wait > 0.0:
		return
	_wait = WAIT
	$Click.play()
	pressed.emit()


func _process(delta: float) -> void:
	_wait = maxf(0.0, _wait - delta)
	_cap.position.z = 0.03 - 0.026 * _wait / WAIT
	_label.position.z = _cap.position.z + 0.032
