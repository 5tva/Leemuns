class_name Dial
extends RefCounted
## One setting that can be changed while playing: a number on the player or on an ability.

var owner: Object
var property: StringName
var title: String
var step: float
var lowest: float
var highest: float
## One short line about what it does.
var note: String
## What it was before anyone touched it.
var usual: float


## `row` is [property, title, step, lowest, highest, note].
func _init(of: Object, row: Array) -> void:
	owner = of
	property = row[0]
	title = row[1]
	step = row[2]
	lowest = row[3]
	highest = row[4]
	note = row[5]
	usual = owner.get(property)


func value() -> float:
	return owner.get(property)


func set_value(to: float) -> void:
	owner.set(property, clampf(snappedf(to, step), lowest, highest))


func text() -> String:
	return String.num(value(), 2)


func is_changed() -> bool:
	return absf(value() - usual) > step * 0.01
