extends Label3D
## A line on a sign that shows a number about the player as it changes.

const LINES := {
	"speed": "%.1f m/s now    top %.1f",
	"leap": "last leap %.1f m    best %.1f",
	"jump": "last jump %.1f m    best %.1f",
	"climb": "climbing %.1f m/s    best %.1f",
	"wall_run": "last run %.1f m    best %.1f",
}
const OFTEN := 0.1

@export_enum("speed", "leap", "jump", "climb", "wall_run") var what := "speed"

var _wait := 0.0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = OFTEN
	var stats: MoveStats = get_tree().get_first_node_in_group("stats")
	if stats:
		var best: float = stats.top_speed if what == "speed" else stats.get("best_" + what)
		text = LINES[what] % [stats.get(what), best]
