extends Node3D
## Press Play to watch him move. Drag to spin around him, scroll to zoom.

@onready var lemur: Lemur = $Lemur
@onready var pivot: Node3D = $Pivot
@onready var camera: Camera3D = $Pivot/Camera
var time := 0.0


func _process(delta: float) -> void:
	time += delta
	LemurMoves.pose(lemur, time)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pivot.rotation.y -= event.relative.x * 0.008
		pivot.rotation.x = clampf(pivot.rotation.x - event.relative.y * 0.006, -1.2, 0.05)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.position.z = maxf(camera.position.z * 0.92, 1.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.position.z = minf(camera.position.z * 1.08, 8.0)
	elif event is InputEventMagnifyGesture:
		camera.position.z = clampf(camera.position.z / event.factor, 1.2, 8.0)
	elif event is InputEventPanGesture:
		camera.position.z = clampf(camera.position.z * (1.0 + event.delta.y * 0.03), 1.2, 8.0)
