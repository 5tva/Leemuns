extends AnimatableBody3D
## A solid ball around one hand, so hands can slap buttons and knock props about.

@export var body: LemurBody
@export_enum("Left", "Right") var hand_index := 0


func _ready() -> void:
	top_level = true
	body.ticked.connect(func(_delta: float) -> void: global_position = body.hands[hand_index].position)
