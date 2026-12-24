class_name TestRoom
extends Node3D
## The movement testing room: takes the player from station to station, and back in if they
## ever get out.

## Anyone whose head leaves this box is put back.
const INSIDE := AABB(Vector3(-21.2, -1.0, -15.2), Vector3(42.4, 15.5, 30.4))
## How strong the sun is where it throws no shadows, to look the same as with them.
const SUN_WITHOUT_SHADOWS := 1.0

var station := 0

@onready var player: LemurBody = $Player
@onready var _stations: Array[Node] = $Stations.get_children()


func _ready() -> void:
	if OS.has_feature("mobile"):
		# Moving shadows cost a lot on Quest 2. The soft ones are painted on.
		$Sun.shadow_enabled = false
		$Sun.light_energy = SUN_WITHOUT_SHADOWS
	player.ticked.connect(func(_delta: float) -> void:
		if not INSIDE.has_point(player.head_position()):
			go_to(station))
	# Start last in the list is where everyone begins.
	go_to(_stations.size() - 1)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("back_to_start"):
		go_to(_stations.size() - 1)
	elif event.is_action_pressed("next_station"):
		go_to(station + 1)
	elif event.is_action_pressed("previous_station"):
		go_to(station - 1)
	else:
		for i in _stations.size() - 1:
			if event.is_action_pressed("station_%d" % (i + 1)):
				go_to(i)


func go_to(index: int) -> void:
	station = posmod(index, _stations.size())
	var spot: Marker3D = _stations[station]
	var pc: PcControls = player.get_node_or_null("PcControls")
	if pc and not pc.is_queued_for_deletion():
		pc.face(0.0, -0.06)
	player.place_at(spot.global_transform)
