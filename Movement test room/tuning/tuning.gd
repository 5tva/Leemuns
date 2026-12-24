class_name Tuning
extends Node
## Everything about the movement that can be changed while playing: the dials, the ready-made
## sets, the abilities' on/off switches, and keeping it all for next time.
##
## The board in the room and the panel on a PC both work through this, so they always agree.

## Something was changed, here or by a load.
signal changed

## Property on LemurBody, name, step, lowest, highest, what it does.
const DIALS := [
	[&"launch_multiplier", "Push power", 0.05, 0.5, 2.0, "How much faster than your hands a push throws you."],
	[&"max_launch_speed", "Top push speed", 0.5, 3.0, 15.0, "The fastest one push can throw you, in m/s."],
	[&"launch_threshold", "Push needed", 0.1, 0.1, 2.0, "Slower pushes than this move you but don't throw you."],
	[&"gravity", "Gravity", 0.2, 2.0, 20.0, "How hard you fall. Earth is 9.8."],
	[&"arm_length", "Arm length", 0.05, 0.8, 1.6, "1 is your own arms. The lemur's are 1.15."],
	[&"ground_friction", "Ground grip", 0.5, 0.0, 20.0, "How quickly you stop when you slide on your belly."],
	[&"push_memory", "Swing memory", 0.01, 0.03, 0.2, "Longer smooths your swings out, shorter is snappier."],
	[&"steepest_climb", "Steepest climb", 5.0, 30.0, 90.0, "Degrees. Anything steeper is a wall that knocks you off."],
	[&"wall_stick", "Wall stick", 0.01, 0.0, 0.15, "How far a hand can move on a wall before it comes unstuck."],
	[&"wall_kick", "Wall knock-off", 0.1, 0.0, 1.0, "How far off a wall you are pushed for every metre you go up."],
	[&"wall_run", "Wall run", 1.0, 0.0, 30.0, "About how many metres you can run along a wall."],
]
## Settings that only the ready-made sets change.
const HIDDEN: Array[StringName] = [&"shortest_push"]
## Ready-made sets. What a set doesn't name goes back to usual.
const SETS := {
	"Leemuns": {},
	"Gorilla Tag": {
		&"arm_length": 1.0, &"launch_multiplier": 1.1, &"max_launch_speed": 6.5, &"launch_threshold": 0.4,
		&"push_memory": 0.09, &"wall_stick": 0.0, &"wall_kick": 0.0, &"shortest_push": 9.0,
	},
}
const FAVORITE := "My favorite"

@export var body: LemurBody

var dials: Array[Dial] = []
## Every ability on the player, and the dials of those that have any.
var abilities: Array[Node] = []
var ability_dials := {}

## Inside the project folder while playing from Godot, so the numbers are easy to find.
var save_path := "res://my_movement.cfg" if OS.has_feature("editor") else "user://my_movement.cfg"
var _file := ConfigFile.new()
var _hidden := {}
var _save_in := 0.0


func _ready() -> void:
	for row: Array in DIALS:
		dials.append(Dial.new(body, row))
	for property in HIDDEN:
		_hidden[property] = body.get(property)
	for child in body.get_children():
		if &"enabled" in child and child.get(&"enabled") is bool:
			abilities.append(child)
			var own: Array[Dial] = []
			var script: Script = child.get_script()
			for row: Array in script.get_script_constant_map().get(&"DIALS", []) if script else []:
				own.append(Dial.new(child, row))
			ability_dials[child] = own
	# Tests always start from the usual numbers and never save theirs.
	if get_tree().get_script():
		save_path = ""
	elif _file.load(save_path) == OK:
		_use_file()
	changed.emit.call_deferred()


func _process(delta: float) -> void:
	if _save_in > 0.0:
		_save_in -= delta / Engine.time_scale
		if _save_in <= 0.0:
			save()


func _exit_tree() -> void:
	if _save_in > 0.0:
		save()


func set_dial(dial: Dial, to: float) -> void:
	dial.set_value(to)
	_touched()


## One step up or down.
func nudge(dial: Dial, direction: int) -> void:
	set_dial(dial, dial.value() + dial.step * direction)


func use_set(title: String) -> void:
	var values: Dictionary = SETS[title]
	for dial in dials:
		body.set(dial.property, values.get(dial.property, dial.usual))
	for property in HIDDEN:
		body.set(property, values.get(property, _hidden[property]))
	if values.is_empty():
		# The original numbers, of the abilities too.
		for ability in abilities:
			for dial: Dial in ability_dials[ability]:
				dial.set_value(dial.usual)
	_touched()


## The name of the ready-made set in use, or "" after changing something.
func current_set() -> String:
	for title: String in SETS:
		var values: Dictionary = SETS[title]
		var same := true
		for dial in dials:
			same = same and absf(dial.value() - values.get(dial.property, dial.usual)) < dial.step * 0.01
		for property in HIDDEN:
			same = same and is_equal_approx(body.get(property), values.get(property, _hidden[property]))
		if values.is_empty():
			for ability in abilities:
				for dial: Dial in ability_dials[ability]:
					same = same and not dial.is_changed()
		if same:
			return title
	return ""


func has_favorite() -> bool:
	return _file.has_section(&"favorite")


## Remembers the settings of this moment, to come back to after trying others.
func keep_favorite() -> void:
	_write(&"favorite")
	save()
	changed.emit()


func use_favorite() -> void:
	if has_favorite():
		_read(&"favorite")
		_touched()


func set_ability(ability: Node, on: bool) -> void:
	ability.set(&"enabled", on)
	_touched()


static func ability_title(ability: Node) -> String:
	return ability.get(&"display_name") if &"display_name" in ability else String(ability.name).capitalize()


## Everything as it is now, the favorite too, to go back to with restore().
func snapshot() -> String:
	_write_now()
	return _file.encode_to_text()


func restore(from: String) -> void:
	_file.clear()
	_file.parse(from)
	_use_file()
	_touched()


func all_dials() -> Array[Dial]:
	var all := dials.duplicate()
	for ability in abilities:
		all.append_array(ability_dials[ability])
	return all


func save() -> void:
	_save_in = 0.0
	_write_now()
	if save_path:
		_file.save(save_path)


func _touched() -> void:
	_save_in = 0.5
	changed.emit()


func _write_now() -> void:
	_write(&"now")
	for ability in abilities:
		_file.set_value("abilities", ability.name, ability.get(&"enabled"))


func _use_file() -> void:
	_read(&"now")
	for ability in abilities:
		ability.set(&"enabled", _file.get_value("abilities", ability.name, ability.get(&"enabled")))


func _write(section: StringName) -> void:
	for dial in dials:
		_file.set_value(section, dial.property, dial.value())
	for property in HIDDEN:
		_file.set_value(section, property, body.get(property))
	for ability in abilities:
		for dial: Dial in ability_dials[ability]:
			_file.set_value(section, "%s.%s" % [ability.name, dial.property], dial.value())


func _read(section: StringName) -> void:
	for dial in dials:
		body.set(dial.property, clampf(_file.get_value(section, dial.property, dial.usual), dial.lowest, dial.highest))
	for property in HIDDEN:
		body.set(property, _file.get_value(section, property, _hidden[property]))
	for ability in abilities:
		for dial: Dial in ability_dials[ability]:
			dial.set_value(_file.get_value(section, "%s.%s" % [ability.name, dial.property], dial.usual))
